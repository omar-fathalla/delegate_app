import 'package:cloud_firestore/cloud_firestore.dart';

/// Phone (and name) of a delegate's company supervisor, for marketing's
/// «اتصال بمشرف المندوب» (TAS-405, TAS-612).
class SupervisorContact {
  const SupervisorContact({this.phone, this.name});

  final String? phone;
  final String? name;

  bool get hasPhone => (phone ?? '').trim().isNotEmpty;
}

String? _text(Object? v) {
  final s = v is String ? v.trim() : '';
  return s.isEmpty ? null : s;
}

SupervisorContact _fromData(Map<String, dynamic>? data) {
  if (data == null) return const SupervisorContact();
  return SupervisorContact(
    phone: _text(data['phone']) ?? _text(data['phoneNumber']),
    name: _text(data['name']) ?? _text(data['displayName']),
  );
}

/// TAS-612: the supervisor's phone lives on
/// `organizations/{org}/companies/{co}/admins/{supervisorUid}` (written by
/// `approveDelegateDocuments` and `company_chain_registration`). Marketing of
/// the same chain may read it (`firestore.rules` `match /admins/{adminId}`:
/// `callerOrg() == orgId`), so no new field, callable or rule is needed, and
/// the company document's own `phone` (private since TAS-524) is not used.
///
/// Order, each step in its own try (TAS-405: one denied read must not end
/// the search):
/// 1. `admins/{supervisorUid}`, then `admins/{createdBy}` when different.
/// 2. Any admin of the company that has a phone (first 5).
/// 3. Legacy `users/{createdBy}` and the company's admin in `users` (staff
///    that may read `users`; marketing gets permission-denied and goes on).
/// Without an organization there is no lookup (no fixed fallback org).
Future<SupervisorContact> resolveSupervisorContact(
  FirebaseFirestore firestore, {
  required String organizationUID,
  required String companyUID,
  String? supervisorUid,
  String? createdBy,
}) async {
  final org = organizationUID.trim();
  final co = companyUID.trim();
  final ids = <String>{
    if (_text(supervisorUid) != null) _text(supervisorUid)!,
    if (_text(createdBy) != null) _text(createdBy)!,
  };
  String? name;

  if (org.isNotEmpty && co.isNotEmpty) {
    final admins = firestore
        .collection('organizations')
        .doc(org)
        .collection('companies')
        .doc(co)
        .collection('admins');
    for (final id in ids) {
      try {
        final c = _fromData((await admins.doc(id).get()).data());
        name ??= c.name;
        if (c.hasPhone) {
          return SupervisorContact(phone: c.phone, name: name);
        }
      } catch (_) {}
    }
    try {
      final snap = await admins.limit(5).get();
      for (final d in snap.docs) {
        final c = _fromData(d.data());
        if (c.hasPhone) {
          return SupervisorContact(phone: c.phone, name: name ?? c.name);
        }
      }
    } catch (_) {}
  }

  final created = _text(createdBy);
  if (created != null) {
    try {
      final c = _fromData(
        (await firestore.collection('users').doc(created).get()).data(),
      );
      if (c.hasPhone) {
        return SupervisorContact(phone: c.phone, name: name ?? c.name);
      }
    } catch (_) {}
  }
  if (co.isNotEmpty) {
    try {
      final snap = await firestore
          .collection('users')
          .where('companyUID', isEqualTo: co)
          .where('role', whereIn: ['company-admin', 'supervisor'])
          .limit(1)
          .get();
      if (snap.docs.isNotEmpty) {
        final c = _fromData(snap.docs.first.data());
        if (c.hasPhone) {
          return SupervisorContact(phone: c.phone, name: name ?? c.name);
        }
      }
    } catch (_) {}
  }
  return SupervisorContact(name: name);
}
