import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-536: the copies of one delegate in every chain the company is in,
/// `organizations/{o}/companies/{companyUID}/delegates/{uid}`.
///
/// Same docs the old per-chain loops touched (built from the doc id, so a
/// copy without a `uid` field is found and other companies' copies are not),
/// but read in two round trips: the organizations list, then every copy in
/// parallel. The old loops awaited one `get()` per chain (40+ on prod).
/// An error from any read is thrown, as before.
Future<List<DocumentSnapshot<Map<String, dynamic>>>> findDelegateChainCopies(
  FirebaseFirestore firestore, {
  required String companyUID,
  required String uid,
}) async {
  final co = companyUID.trim();
  final id = uid.trim();
  if (co.isEmpty || id.isEmpty) return const [];
  final orgs = await firestore.collection('organizations').get();
  final snaps = await Future.wait(
    orgs.docs.map(
      (o) => o.reference
          .collection('companies')
          .doc(co)
          .collection('delegates')
          .doc(id)
          .get(),
    ),
  );
  return [
    for (final s in snaps)
      if (s.exists) s,
  ];
}
