import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-681: the delegate's chain copies read again after sign-in, with where
/// they came from.
class DelegateProfilesRefresh {
  /// Active / pending copies (suspended and rejected are dropped).
  final List<Delegate> delegates;

  /// True only when every query snapshot behind [delegates] came from the
  /// server (`metadata.isFromCache == false`). A failed server read falls
  /// back to the phone's Firestore cache, which may hold one chain only.
  final bool fromServer;

  /// The delegate ids the last sign-in allowed (the `delegateIds` claim, or
  /// `delegate_memberships/{delegateId}` when the claim was dropped for
  /// size). Null when they could not be read.
  final Set<String>? allowedIds;

  const DelegateProfilesRefresh({
    required this.delegates,
    required this.fromServer,
    this.allowedIds,
  });
}

String _chainKey(Delegate d) => '${d.uid}_${d.organizationUID}_${d.companyUID}';

/// TAS-681: the «تبديل المنظمة» list after a refresh, without losing chains
/// to a partial read.
///
/// * Nothing read: [cached] stays.
/// * A copy already in [cached] is replaced by the fresh one (new names).
/// * A new copy is added only when sign-in allowed its id ([allowedIds]);
///   sign-in drops colliding / staff ids, so a phone match alone is not
///   enough. With an unknown allow list, nothing new is added.
/// * Only a full server answer ([fromServer]) removes chains: the ones it
///   did not return (removed, suspended or rejected).
/// * With no cached list (first refresh), the fresh list is taken, still
///   limited to [allowedIds] when known.
/// * The result is never empty when [cached] was not.
List<Delegate> mergeDelegateChains({
  required List<Delegate> cached,
  required List<Delegate> fresh,
  required bool fromServer,
  Set<String>? allowedIds,
}) {
  if (fresh.isEmpty) return cached;
  bool allowed(Delegate d) => allowedIds == null || allowedIds.contains(d.uid);
  if (cached.isEmpty) return fresh.where(allowed).toList();

  final freshByKey = {for (final d in fresh) _chainKey(d): d};
  final result = <Delegate>[];
  final seen = <String>{};
  for (final d in cached) {
    final key = _chainKey(d);
    seen.add(key);
    final update = freshByKey[key];
    if (update != null) {
      result.add(update);
    } else if (!fromServer) {
      result.add(d);
    }
  }
  for (final d in fresh) {
    final key = _chainKey(d);
    if (seen.contains(key)) continue;
    if (allowedIds != null && allowedIds.contains(d.uid)) {
      result.add(d);
      seen.add(key);
    }
  }
  // Never an empty list out of a non-empty answer: keep what we had.
  return result.isEmpty ? cached : result;
}
