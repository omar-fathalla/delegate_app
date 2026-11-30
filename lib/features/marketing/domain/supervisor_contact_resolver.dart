import 'package:cloud_firestore/cloud_firestore.dart';

/// Phone (and name) of a delegate's company supervisor, for marketing's
/// «اتصال بمشرف المندوب» (TAS-405, TAS-612).
class SupervisorContact {
  const SupervisorContact({this.phone, this.name, this.isSupervisor = false});

  final String? phone;

  /// The name of whoever owns [phone] (TAS-612 review: never the
  /// supervisor's name beside another admin's number).
  final String? name;

  /// True when [phone] is the delegate's own supervisor's; false when it is
  /// another admin of the company (then the caller must not show the
  /// supervisor's name with it).
  final bool isSupervisor;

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
  String? delegateUid,
}) async {
  final org = organizationUID.trim();
  final co = companyUID.trim();
  // TAS-612 review 3: the marketing list may come from the local profile
  // cache, which keeps no supervisorUid / createdBy. Then read them from the
  // delegate's own doc (marketing of the chain may read it,
  // nestedDelegateStaffReadOk), so the supervisor's admins doc is found by
  // id and not taken for «another admin».
  var supId = _text(supervisorUid);
  var createdId = _text(createdBy);
  final delegateId = _text(delegateUid);
  if (supId == null && delegateId != null && org.isNotEmpty && co.isNotEmpty) {
    try {
      final d =
          (await firestore
                  .collection('organizations')
                  .doc(org)
                  .collection('companies')
                  .doc(co)
                  .collection('delegates')
                  .doc(delegateId)
                  .get())
              .data();
      supId = _text(d?['supervisorUid']);
      createdId ??= _text(d?['createdBy']);
    } catch (_) {}
  }
  final ids = <String>{?supId, ?createdId};
  String? name;
  final sup = supId;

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
          return SupervisorContact(
            phone: c.phone,
            name: c.name,
            isSupervisor: sup == null || id == sup,
          );
        }
      } catch (_) {}
    }
    try {
      final snap = await admins.limit(5).get();
      for (final d in snap.docs) {
        final c = _fromData(d.data());
        if (c.hasPhone) {
          // Another admin's number: their own name (or none), not the
          // supervisor's.
          return SupervisorContact(phone: c.phone, name: c.name);
        }
      }
    } catch (_) {}
  }

  final created = createdId;
  if (created != null) {
    try {
      final c = _fromData(
        (await firestore.collection('users').doc(created).get()).data(),
      );
      if (c.hasPhone) {
        return SupervisorContact(
          phone: c.phone,
          name: c.name,
          isSupervisor: sup == null || created == sup,
        );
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
          return SupervisorContact(phone: c.phone, name: c.name);
        }
      }
    } catch (_) {}
  }
  return SupervisorContact(name: name, isSupervisor: true);
}

/// What the «اتصال بمشرف المندوب» sheet shows: a name and a phone that always
/// belong to the same person (TAS-612 review 3).
class SupervisorContactView {
  const SupervisorContactView({
    this.name,
    this.phone,
    this.isOwnSupervisor = true,
  });

  final String? name;
  final String? phone;

  /// False when [phone] is another admin's of the company, so the sheet must
  /// not call them the delegate's supervisor.
  final bool isOwnSupervisor;

  bool get hasPhone => (phone ?? '').trim().isNotEmpty;
}

/// Keys the screen caches the view under on the attendance record.
const kSupervisorNameKey = 'supervisorName';
const kSupervisorPhoneKey = 'supervisorPhone';
const kSupervisorIsOwnKey = 'supervisorIsOwn';

/// Pure merge of what the record already has (the delegate's own
/// `supervisorPhone`/`supervisorName`, or an earlier tap's cache) with what
/// [resolved] found. A phone on the record is the delegate's own supervisor's
/// unless an earlier tap cached `supervisorIsOwn: false` with it.
SupervisorContactView mergeSupervisorContact({
  String? recordName,
  String? recordPhone,
  bool? recordIsOwn,
  SupervisorContact? resolved,
}) {
  final name = _text(recordName);
  final phone = _text(recordPhone);
  if (phone != null) {
    return SupervisorContactView(
      name: name,
      phone: phone,
      isOwnSupervisor: recordIsOwn ?? true,
    );
  }
  if (resolved != null && resolved.hasPhone) {
    if (resolved.isSupervisor) {
      return SupervisorContactView(
        name: name ?? _text(resolved.name),
        phone: _text(resolved.phone),
      );
    }
    // Another admin: their own name or none, never the supervisor's.
    return SupervisorContactView(
      name: _text(resolved.name),
      phone: _text(resolved.phone),
      isOwnSupervisor: false,
    );
  }
  return SupervisorContactView(name: name ?? _text(resolved?.name));
}

/// Writes [view] onto [record] as one pair, so a second tap shows the same
/// name, phone and role (a missing name is removed, not left from before).
void cacheSupervisorContact(
  Map<String, dynamic> record,
  SupervisorContactView view,
) {
  if (!view.hasPhone) return;
  record[kSupervisorPhoneKey] = view.phone;
  record[kSupervisorIsOwnKey] = view.isOwnSupervisor;
  if (view.name != null) {
    record[kSupervisorNameKey] = view.name;
  } else {
    record.remove(kSupervisorNameKey);
  }
}

/// [mergeSupervisorContact] fed from an attendance [record] (and its
/// `delegateData`). Once a tap cached the pair (`supervisorIsOwn` present),
/// the record's own name wins, so a removed name is not taken back from
/// `delegateData`.
SupervisorContactView supervisorContactForRecord(
  Map<String, dynamic> record, {
  Map<String, dynamic>? delegateData,
  SupervisorContact? resolved,
}) {
  final cached = record.containsKey(kSupervisorIsOwnKey);
  final recordName = cached
      ? record[kSupervisorNameKey] as String?
      : (record[kSupervisorNameKey] as String? ??
            delegateData?['supervisorName'] as String?);
  return mergeSupervisorContact(
    recordName: recordName,
    recordPhone:
        record[kSupervisorPhoneKey] as String? ??
        delegateData?['supervisorPhone'] as String?,
    recordIsOwn: record[kSupervisorIsOwnKey] as bool?,
    resolved: resolved,
  );
}
