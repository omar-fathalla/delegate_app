import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:geolocator/geolocator.dart';

/// Distance between two points in meters.
typedef DistanceFn =
    double Function(double lat1, double lng1, double lat2, double lng2);

/// Radius (meters) inside which the delegate counts as "at" [branch].
/// Same rule as the check-in screen: the branch radius plus 50 m of GPS
/// slack, or 150 m when the branch has no radius.
double allowedGeofenceRadius(Branch branch) =>
    branch.geofenceRadius > 0 ? branch.geofenceRadius + 50.0 : 150.0;

bool _hasCoordinates(Branch b) => !(b.latitude == 0.0 && b.longitude == 0.0);

/// A branch whose geofence contains the delegate, with the distance to it.
class BranchInFence {
  final Branch branch;
  final double distance;
  const BranchInFence(this.branch, this.distance);
}

/// Every branch in [branches] whose geofence contains (latitude, longitude),
/// nearest first. Branches without coordinates are skipped.
List<BranchInFence> branchesInFence({
  required double latitude,
  required double longitude,
  required Iterable<Branch> branches,
  DistanceFn distance = Geolocator.distanceBetween,
}) {
  final inside = <(int, BranchInFence)>[];
  var i = 0;
  for (final b in branches) {
    final index = i++;
    if (!_hasCoordinates(b)) continue;
    final d = distance(latitude, longitude, b.latitude, b.longitude);
    if (d <= allowedGeofenceRadius(b)) inside.add((index, BranchInFence(b, d)));
  }
  // List.sort is not stable: on a distance tie the earlier branch wins,
  // like the old loops.
  inside.sort((a, b) {
    final byDistance = a.$2.distance.compareTo(b.$2.distance);
    return byDistance != 0 ? byDistance : a.$1.compareTo(b.$1);
  });
  return [for (final e in inside) e.$2];
}

/// The smallest gap (meters) between the two nearest branches below which
/// the pick is "ambiguous" (TAS-734). The real gap is
/// `max(position accuracy, this)`.
const double kAmbiguousBranchGapMeters = 100.0;

enum BranchFenceOutcome {
  /// Outside every branch.
  none,

  /// One branch was picked: the open session's branch, or the nearest one
  /// with a clear lead.
  picked,

  /// Several branches contain the delegate and the nearest two are closer
  /// together than the GPS can tell apart: the delegate has to choose.
  ambiguous,
}

class BranchFenceResult {
  final BranchFenceOutcome outcome;

  /// The picked branch, or the nearest one when [outcome] is ambiguous.
  final BranchInFence? best;

  /// Every branch whose geofence contains the delegate, nearest first.
  final List<BranchInFence> candidates;

  const BranchFenceResult({
    required this.outcome,
    this.best,
    this.candidates = const [],
  });

  bool get isInside => outcome != BranchFenceOutcome.none;

  /// Distance the attendance card shows next to the branch name (TAS-982).
  ///
  /// When a branch was picked it is that branch's distance, so the name and
  /// the meters always belong to the same branch (the open session's branch
  /// can win over a nearer one). When ambiguous, [best] is the nearest
  /// branch, so it is the nearest distance as before. Outside every branch
  /// it falls back to [nearestDistance].
  double? displayDistance(double? nearestDistance) {
    final d = isInside ? best?.distance : null;
    if (d != null && d.isFinite) return d;
    return nearestDistance;
  }
}

/// Picks the branch the delegate is checking in or out at (TAS-734).
///
/// 1. When a session is open ([isActiveBranch]) and its branch is inside
///    the fence, it wins even when it is not the nearest, so GPS drift never
///    turns a check-out into "you forgot to check out".
/// 2. Otherwise the nearest branch inside the fence.
/// 3. When two or more branches contain the delegate and the nearest two
///    are less than `max(accuracy, 100 m)` apart, the result is ambiguous.
BranchFenceResult pickBranchInFence({
  required double latitude,
  required double longitude,
  required Iterable<Branch> branches,
  double accuracy = 0,
  bool Function(Branch branch)? isActiveBranch,
  DistanceFn distance = Geolocator.distanceBetween,
}) {
  final inside = branchesInFence(
    latitude: latitude,
    longitude: longitude,
    branches: branches,
    distance: distance,
  );
  if (inside.isEmpty) {
    return const BranchFenceResult(outcome: BranchFenceOutcome.none);
  }
  if (isActiveBranch != null) {
    for (final c in inside) {
      if (isActiveBranch(c.branch)) {
        return BranchFenceResult(
          outcome: BranchFenceOutcome.picked,
          best: c,
          candidates: inside,
        );
      }
    }
  }
  final gapLimit = accuracy.isFinite && accuracy > kAmbiguousBranchGapMeters
      ? accuracy
      : kAmbiguousBranchGapMeters;
  final ambiguous =
      inside.length > 1 && inside[1].distance - inside[0].distance < gapLimit;
  return BranchFenceResult(
    outcome: ambiguous
        ? BranchFenceOutcome.ambiguous
        : BranchFenceOutcome.picked,
    best: inside.first,
    candidates: inside,
  );
}

/// What the attendance screen should do after looking for the branch the
/// delegate is standing in, across every chain they belong to (TAS-245).
enum AutoBranchOutcome {
  /// Inside a branch of the chain that is already open.
  currentChain,

  /// Inside a branch of another chain with exactly one membership:
  /// switch to [AutoBranchResult.memberships].first.
  switchChain,

  /// Inside a branch of another chain, but the delegate has several
  /// memberships (companies) in it. Branches carry no company, so the
  /// delegate has to pick.
  pickCompany,

  /// Not inside any branch of any of their chains.
  none,
}

class AutoBranchResult<T> {
  final AutoBranchOutcome outcome;
  final Branch? branch;
  final double? distance;

  /// Memberships in the matched branch's chain (empty for [currentChain]
  /// and [none]).
  final List<T> memberships;

  const AutoBranchResult({
    required this.outcome,
    this.branch,
    this.distance,
    this.memberships = const [],
  });

  const AutoBranchResult.none() : this(outcome: AutoBranchOutcome.none);
}

/// Finds the branch the delegate is standing in among [branches] of every
/// chain in [memberships].
///
/// - A match in [currentOrgId] wins, so overlapping geofences (a mall with
///   two chains) never cause a needless switch.
/// - Otherwise the nearest matching branch of another chain is chosen.
/// - Branches of chains not in [memberships], or not in [geofenceOrgIds]
///   when it is given, are ignored.
AutoBranchResult<T> locateBranchAcrossChains<T>({
  required double latitude,
  required double longitude,
  required Iterable<Branch> branches,
  required String currentOrgId,
  required List<T> memberships,
  required String Function(T membership) orgIdOf,
  Set<String>? geofenceOrgIds,
  DistanceFn distance = Geolocator.distanceBetween,
}) {
  final memberOrgs = memberships
      .map(orgIdOf)
      .where((o) => o.isNotEmpty)
      .toSet();
  memberOrgs.add(currentOrgId);

  final eligible = branches.where((b) {
    final org = (b.organizationUID ?? '').trim();
    if (org.isEmpty || !memberOrgs.contains(org)) return false;
    if (geofenceOrgIds != null &&
        org != currentOrgId &&
        !geofenceOrgIds.contains(org)) {
      return false;
    }
    return true;
  });
  // Same nearest-inside-the-fence rule as the attendance screen (TAS-734).
  final inside = branchesInFence(
    latitude: latitude,
    longitude: longitude,
    branches: eligible,
    distance: distance,
  );

  Branch? bestCurrent;
  double bestCurrentDist = double.infinity;
  Branch? bestOther;
  double bestOtherDist = double.infinity;
  for (final c in inside) {
    final org = c.branch.organizationUID!.trim();
    if (org == currentOrgId) {
      if (bestCurrent == null) {
        bestCurrent = c.branch;
        bestCurrentDist = c.distance;
      }
    } else if (bestOther == null) {
      bestOther = c.branch;
      bestOtherDist = c.distance;
    }
  }

  if (bestCurrent != null) {
    return AutoBranchResult(
      outcome: AutoBranchOutcome.currentChain,
      branch: bestCurrent,
      distance: bestCurrentDist,
    );
  }
  if (bestOther == null) return AutoBranchResult<T>.none();

  final org = bestOther.organizationUID!.trim();
  final inChain = memberships.where((m) => orgIdOf(m) == org).toList();
  return AutoBranchResult(
    outcome: inChain.length == 1
        ? AutoBranchOutcome.switchChain
        : AutoBranchOutcome.pickCompany,
    branch: bestOther,
    distance: bestOtherDist,
    memberships: inChain,
  );
}
