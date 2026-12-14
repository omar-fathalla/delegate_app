import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-892: the delegate doc that `forceLogoutDelegatePerson` must find.
typedef ForceLogoutTarget = ({
  String organizationUID,
  String companyUID,
  String delegateUid,
});

final _delegatePath = RegExp(
  r'^organizations/([^/]+)/companies/([^/]+)/delegates/([^/]+)$',
);

/// TAS-892: builds the force-logout target for one delegate row of the super
/// admin session screen.
///
/// The server looks up exactly
/// `organizations/<org>/companies/<company>/delegates/<id>`, and the list comes
/// from `collectionGroup('delegates')` across every chain. So the ids come
/// from the row's own document path first. The row's fields are the fallback
/// when the path has another shape, and [fallbackOrgId] (the admin's chain or
/// the default one) is the last resort. Before, the screen always sent the
/// admin's chain, so a delegate in any other chain got a 404.
ForceLogoutTarget forceLogoutTargetOf(
  Map<String, dynamic> delegate, {
  required String fallbackOrgId,
}) {
  final ref = delegate['docRef'];
  final path = ref is DocumentReference ? ref.path : null;
  final match = path == null ? null : _delegatePath.firstMatch(path);
  if (match != null) {
    return (
      organizationUID: match.group(1)!,
      companyUID: match.group(2)!,
      delegateUid: match.group(3)!,
    );
  }
  String field(String key) {
    final v = delegate[key];
    return v is String ? v.trim() : '';
  }

  final org = field('organizationUID');
  // The server reads the delegate by document id, so the doc id comes first.
  final docId = field('docId');
  return (
    organizationUID: org.isNotEmpty ? org : fallbackOrgId,
    companyUID: field('companyUID'),
    delegateUid: docId.isNotEmpty ? docId : field('uid'),
  );
}
