import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-536: the copies of one delegate in every chain the company is in,
/// `organizations/{o}/companies/{companyUID}/delegates/{uid}`.
///
/// Same docs the old per-chain loops touched (built from the doc id, so a
/// copy without a `uid` field is found and other companies' copies are not),
/// but read in two round trips: the organizations list, then every copy in
/// parallel. The old loops awaited one `get()` per chain (40+ on prod).
/// An error from any read is thrown, as before.
///
/// TAS-667: [organizationUIDs] limits the lookup to those chains (the chain
/// admin's own chain). The rules deny a chain admin's `get` on a copy in
/// another chain, even a missing one, so reading every chain failed the
/// whole lookup for him. Null reads every chain (super admin, the delegate).
Future<List<DocumentSnapshot<Map<String, dynamic>>>> findDelegateChainCopies(
  FirebaseFirestore firestore, {
  required String companyUID,
  required String uid,
  Iterable<String>? organizationUIDs,
}) async {
  final co = companyUID.trim();
  final id = uid.trim();
  if (co.isEmpty || id.isEmpty) return const [];
  final List<DocumentReference<Map<String, dynamic>>> orgRefs;
  if (organizationUIDs == null) {
    final orgs = await firestore.collection('organizations').get();
    orgRefs = [for (final o in orgs.docs) o.reference];
  } else {
    orgRefs = [
      for (final o in organizationUIDs.map((o) => o.trim()).toSet())
        if (o.isNotEmpty) firestore.doc('organizations/$o'),
    ];
  }
  final snaps = await Future.wait(
    orgRefs.map(
      (o) => o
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
