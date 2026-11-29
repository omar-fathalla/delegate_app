import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/attendance/data/datasources/offline_branch_cache.dart';
import 'package:flutter/foundation.dart';

/// Reads one chain's branches (both places, merged).
typedef ChainBranchesLoad = Future<ChainBranches> Function(String orgId);

/// TAS-589: saves a chain's branch coordinates for a check-in without
/// network, in every attendance mode.
///
/// The attendance screen only loads the branch list in geofence mode, so in
/// a QR chain nothing was saved and an offline scan of a branch never used
/// online on this phone was refused. This only reads and saves: no screen
/// state. A failed or empty read keeps what is already saved.
///
/// Returns how many branches were saved.
Future<int> cacheChainBranchesForOffline(
  String orgId, {
  required ChainBranchesLoad load,
  required OfflineBranchCache? cache,
}) async {
  final org = orgId.trim();
  if (org.isEmpty || cache == null) return 0;
  try {
    final result = await load(org);
    if (result.failed || result.branches.isEmpty) return 0;
    await cache.saveAll(org, result.branches);
    return result.branches.length;
  } catch (e) {
    debugPrint('Attendance: offline branch prefetch for $org failed: $e');
    return 0;
  }
}
