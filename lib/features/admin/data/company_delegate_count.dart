import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-557: «عدد المناديب» of a company, counted live instead of read from the
/// `organizations/{o}/companies/{c}.delegates` counter (that counter drifts:
/// app activations and autoLink copies never add to it, and deleting a
/// non-pending delegate always takes one away).
///
/// One definition everywhere (web profile pages, company dashboard, app):
/// documents of `organizations/{o}/companies/{c}/delegates` (the collection,
/// not a collection group) whose status is active or suspended. Old data has
/// capitalised statuses, so both spellings are listed. `whereIn` on a single
/// collection needs no composite index.
typedef CompanyDelegateCountFn =
    Future<int> Function(String organizationUID, String companyUID);

const companyDelegateCountStatuses = <String>[
  'active',
  'suspended',
  'Active',
  'Suspended',
];

/// Server-side count (one read per 1000 documents).
Future<int> countCompanyDelegates(
  FirebaseFirestore db,
  String organizationUID,
  String companyUID,
) async {
  final snap = await db
      .collection('organizations')
      .doc(organizationUID)
      .collection('companies')
      .doc(companyUID)
      .collection('delegates')
      .where('status', whereIn: companyDelegateCountStatuses)
      .count()
      .get();
  return snap.count ?? 0;
}

/// The default counter, on the app's Firestore instance.
Future<int> firestoreCompanyDelegateCount(
  String organizationUID,
  String companyUID,
) => countCompanyDelegates(
  FirebaseFirestore.instance,
  organizationUID,
  companyUID,
);
