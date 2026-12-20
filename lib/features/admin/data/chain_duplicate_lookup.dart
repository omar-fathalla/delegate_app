import 'package:delegate_app/core/utils/request_type.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Per-chain duplicate check under one company (national ID or phone).
/// A chain is a duplicate if a delegate doc already exists there, or a
/// pending `delegate_requests` doc already lists that organization.
///
/// Fails closed: a query error is thrown so the caller can abort rather
/// than treat the chain as free. When a live delegate is found,
/// [existingDelegateUid] is set so remaining chains can be attached to
/// that identity.
class DuplicateChainLookup {
  const DuplicateChainLookup({
    required this.duplicateOrgUids,
    this.existingDelegateUid,
    this.existingDelegateOrganizationUID,
    this.delegateOrgUids = const {},
    this.pendingOrgUids = const {},
    this.hasPendingRequestInCompany = false,
  });

  final Set<String> duplicateOrgUids;

  /// Subset of [duplicateOrgUids] where a delegate doc already exists.
  final Set<String> delegateOrgUids;

  /// Subset of [duplicateOrgUids] listed on a pending `delegate_requests` doc.
  final Set<String> pendingOrgUids;

  /// TAS-717: true when any pending `delegate_requests` doc for this person
  /// exists in the company, whatever chain it lists (or none, for old docs).
  /// One request per delegate in the company, so this alone blocks «إضافة
  /// مندوب». [pendingOrgUids] keeps its per-chain meaning.
  final bool hasPendingRequestInCompany;
  final String? existingDelegateUid;
  final String? existingDelegateOrganizationUID;
}

/// TAS-700: «إضافة مندوب» for a person who already has a pending request in
/// the company. One request per delegate; the old one is reviewed first.
const String kDelegateRequestPendingMessage =
    'يوجد طلب سابق لهذا المندوب قيد المراجعة بالفعل، ولا يمكن إرسال طلب جديد قبل مراجعته.';

/// TAS-700: «إضافة مندوب» for a delegate already in the company. Chains are
/// added to the company and its delegates are linked automatically
/// (TAS-254), so there is no per-delegate chain request.
const String kDelegateAlreadyInCompanyMessage =
    'المندوب مسجّل في الشركة بالفعل، ويُربط تلقائياً بكل سلاسل الشركة. لإضافة سلسلة جديدة استخدم «إضافة سلاسل للشركة».';

/// TAS-963: why «إضافة مندوب» stops for a person already known to the
/// company. The text is made in the presentation layer
/// (`addDelegateBlockText`), so it follows the app language.
enum AddDelegateBlockReason { pendingRequest, alreadyInCompany }

/// TAS-700 / TAS-963: the reason that stops «إضافة مندوب» for [lookup], or
/// null when the person is new to the company. A pending request wins over
/// an existing delegate (the reviewer acts on the old request first).
AddDelegateBlockReason? addDelegateBlockReason(DuplicateChainLookup lookup) {
  if (lookup.pendingOrgUids.isNotEmpty || lookup.hasPendingRequestInCompany) {
    return AddDelegateBlockReason.pendingRequest;
  }
  if (lookup.delegateOrgUids.isNotEmpty ||
      (lookup.existingDelegateUid ?? '').trim().isNotEmpty) {
    return AddDelegateBlockReason.alreadyInCompany;
  }
  return null;
}

/// TAS-700: the Arabic message for [addDelegateBlockReason]. Screens use
/// `addDelegateBlockText` (app language); this stays for logs and tests.
String? addDelegateBlockMessage(DuplicateChainLookup lookup) {
  return switch (addDelegateBlockReason(lookup)) {
    AddDelegateBlockReason.pendingRequest => kDelegateRequestPendingMessage,
    AddDelegateBlockReason.alreadyInCompany => kDelegateAlreadyInCompanyMessage,
    null => null,
  };
}

/// TAS-963: why the duplicate check failed. Only [lookupFailed] is worth a
/// retry; the other three are identity conflicts the supervisor must review
/// (national ID and phone) or report to support.
enum DuplicateLookupFailure {
  lookupFailed,
  multipleIdentities,
  phoneWithoutNationalId,
  phoneNationalIdMismatch,
}

class DuplicateChainLookupException implements Exception {
  const DuplicateChainLookupException([
    this.reason = DuplicateLookupFailure.lookupFailed,
  ]);
  final DuplicateLookupFailure reason;

  /// The old Arabic text for [reason] (logs, `toString`, tests). Screens
  /// show `duplicateLookupFailureText` instead (app language).
  String get message => switch (reason) {
    DuplicateLookupFailure.lookupFailed =>
      'تعذر التحقق من المندوبين المسجلين. أعد المحاولة.',
    DuplicateLookupFailure.multipleIdentities =>
      'تم العثور على أكثر من هوية لنفس المندوب في هذه الشركة. تواصل مع الدعم الفني.',
    DuplicateLookupFailure.phoneWithoutNationalId =>
      'رقم الهاتف مسجّل لمندوب دون رقم قومي مؤكد. لا يمكن ربط هذا الطلب بتلك الهوية. راجع الرقم القومي ورقم الهاتف.',
    DuplicateLookupFailure.phoneNationalIdMismatch =>
      'رقم الهاتف مسجّل لمندوب برقم قومي مختلف. لا يمكن ربط هذا الطلب بتلك الهوية. راجع الرقم القومي ورقم الهاتف.',
  };

  @override
  String toString() => message;
}

Future<Set<String>> findDuplicateChainUids({
  required FirebaseFirestore firestore,
  required String companyUID,
  required String nationalId,
  required String phoneNumber,
  required Iterable<String> organizationUIDs,
}) async {
  final result = await lookupDuplicateChains(
    firestore: firestore,
    companyUID: companyUID,
    nationalId: nationalId,
    phoneNumber: phoneNumber,
    organizationUIDs: organizationUIDs,
  );
  return result.duplicateOrgUids;
}

Future<DuplicateChainLookup> lookupDuplicateChains({
  required FirebaseFirestore firestore,
  required String companyUID,
  required String nationalId,
  required String phoneNumber,
  required Iterable<String> organizationUIDs,
}) async {
  final orgs = {
    for (final id in organizationUIDs)
      if (id.trim().isNotEmpty) id.trim(),
  };
  if (orgs.isEmpty || companyUID.trim().isEmpty) {
    return const DuplicateChainLookup(duplicateOrgUids: {});
  }
  final nid = nationalId.trim();
  final phone = phoneNumber.trim();
  if (nid.isEmpty && phone.isEmpty) {
    return const DuplicateChainLookup(duplicateOrgUids: {});
  }

  final found = <String>{};
  final onDelegateDocs = <String>{};
  final onPendingRequests = <String>{};
  var pendingInCompany = false;
  String? existingUid;
  String? existingOrg;
  final seenUids = <String>{};

  void recordUid(String orgId, String uid) {
    final clean = uid.trim();
    if (clean.isEmpty) return;
    seenUids.add(clean);
    existingUid ??= clean;
    existingOrg ??= orgId;
    if (seenUids.length > 1) {
      throw const DuplicateChainLookupException(
        DuplicateLookupFailure.multipleIdentities,
      );
    }
  }

  String _nationalIdOf(Map<String, dynamic> data) {
    final raw = (data['nationalId'] ?? data['nationalityID'] ?? '').toString();
    return raw.trim();
  }

  /// Phone match with a different national ID is a conflict: never attach
  /// the typed person to that existing record.
  void _assertPhoneMatchesIdentity(Map<String, dynamic> data) {
    if (nid.isEmpty) return;
    final existingNid = _nationalIdOf(data);
    if (existingNid.isEmpty) {
      throw const DuplicateChainLookupException(
        DuplicateLookupFailure.phoneWithoutNationalId,
      );
    }
    if (existingNid != nid) {
      throw const DuplicateChainLookupException(
        DuplicateLookupFailure.phoneNationalIdMismatch,
      );
    }
  }

  for (final orgId in orgs) {
    final col = firestore
        .collection('organizations')
        .doc(orgId)
        .collection('companies')
        .doc(companyUID)
        .collection('delegates');

    Future<QuerySnapshot<Map<String, dynamic>>> query(
      String field,
      String value,
    ) async {
      try {
        return await col.where(field, isEqualTo: value).limit(2).get();
      } catch (e) {
        throw const DuplicateChainLookupException();
      }
    }

    Future<void> collect(
      String field,
      String value, {
      required bool phoneMatch,
    }) async {
      if (value.isEmpty) return;
      final snap = await query(field, value);
      if (snap.docs.isEmpty) return;
      found.add(orgId);
      onDelegateDocs.add(orgId);
      for (final doc in snap.docs) {
        final data = doc.data();
        if (phoneMatch) _assertPhoneMatchesIdentity(data);
        final uid = (data['uid'] ?? doc.id).toString();
        recordUid(orgId, uid);
      }
    }

    await collect('nationalId', nid, phoneMatch: false);
    await collect('nationalityID', nid, phoneMatch: false);
    await collect('phoneNumber', phone, phoneMatch: true);
  }

  Future<void> scanRequests(String field, String value) async {
    if (value.isEmpty) return;
    late final QuerySnapshot<Map<String, dynamic>> snap;
    try {
      snap = await firestore
          .collection('delegate_requests')
          .where('companyUID', isEqualTo: companyUID)
          .where(field, isEqualTo: value)
          .where('status', isEqualTo: 'pending')
          .limit(20)
          .get();
    } catch (_) {
      throw const DuplicateChainLookupException();
    }
    // TAS-750: a request whose delegate was deleted (marked by the server,
    // TAS-743) and a delete_delegate request never hold the national ID.
    final holding = snap.docs.where((doc) {
      final data = doc.data();
      if (data['delegateDeletedAt'] != null) return false;
      // TAS-780: read like the rules and requestHoldsIdentity on the server.
      return requestTypeOf(data) != 'delete_delegate';
    }).toList();
    if (holding.isNotEmpty) pendingInCompany = true;
    for (final doc in holding) {
      final data = doc.data();
      final primary = (data['organizationUID'] ?? '').toString().trim();
      final list = data['organizationUIDs'];
      final ids = <String>{
        if (primary.isNotEmpty) primary,
        if (list is List)
          for (final e in list)
            if (e.toString().trim().isNotEmpty) e.toString().trim(),
      };
      final hits = ids.intersection(orgs);
      found.addAll(hits);
      onPendingRequests.addAll(hits);
      // Pending requests only occupy the chain; identity checks that would
      // attach to a live record run against delegate docs, not this scan.
      final existing = (data['existingDelegateUid'] ?? '').toString().trim();
      if (existing.isNotEmpty)
        recordUid(primary.isNotEmpty ? primary : existing, existing);
    }
  }

  await scanRequests('nationalId', nid);
  await scanRequests('phoneNumber', phone);
  return DuplicateChainLookup(
    duplicateOrgUids: found,
    existingDelegateUid: existingUid,
    existingDelegateOrganizationUID: existingOrg,
    delegateOrgUids: onDelegateDocs,
    pendingOrgUids: onPendingRequests,
    hasPendingRequestInCompany: pendingInCompany,
  );
}

/// Chain states for linking a KNOWN existing delegate to more chains (the
/// «ربط بسلاسل إضافية» / HR web «إضافة سلاسل» flow).
///
/// Unlike [lookupDuplicateChains] (a new person typed into the add form),
/// the identity is already known, so a chain counts as linked when the
/// delegate's own doc exists there (a path read, no index needed) or another
/// doc there carries the same national ID. It does NOT query nested
/// `delegates` by phoneNumber: on prod that field has no collection-scope
/// index, so the query fails with FAILED_PRECONDITION.
/// Pending requests use the same `delegate_requests` scan as the add form.
/// Throws [DuplicateChainLookupException] on a query error.
Future<DuplicateChainLookup> lookupLinkChainStates({
  required FirebaseFirestore firestore,
  required String companyUID,
  required String delegateUid,
  required String nationalId,
  required String phoneNumber,
  required Iterable<String> organizationUIDs,
}) async {
  final orgs = {
    for (final id in organizationUIDs)
      if (id.trim().isNotEmpty) id.trim(),
  };
  final co = companyUID.trim();
  if (orgs.isEmpty || co.isEmpty) {
    return const DuplicateChainLookup(duplicateOrgUids: {});
  }
  final uid = delegateUid.trim();
  final nid = nationalId.trim();
  final phone = phoneNumber.trim();
  final linked = <String>{};
  final pending = <String>{};
  const failure = DuplicateChainLookupException();

  // Every chain in parallel (was one chain after another: up to 3 reads
  // per chain, about 114 sequential round trips for 38 chains).
  Future<void> checkOrg(String orgId) async {
    final col = firestore
        .collection('organizations')
        .doc(orgId)
        .collection('companies')
        .doc(co)
        .collection('delegates');
    try {
      final reads = await Future.wait<bool>([
        if (uid.isNotEmpty) col.doc(uid).get().then((d) => d.exists),
        if (nid.isNotEmpty)
          for (final field in const ['nationalId', 'nationalityID'])
            col
                .where(field, isEqualTo: nid)
                .limit(1)
                .get()
                .then((q) => q.docs.isNotEmpty),
      ]);
      if (reads.any((hit) => hit)) linked.add(orgId);
    } catch (_) {
      throw failure;
    }
  }

  Future<void> scanRequests(String field, String value) async {
    if (value.isEmpty) return;
    late final QuerySnapshot<Map<String, dynamic>> snap;
    try {
      snap = await firestore
          .collection('delegate_requests')
          .where('companyUID', isEqualTo: co)
          .where(field, isEqualTo: value)
          .where('status', isEqualTo: 'pending')
          .limit(20)
          .get();
    } catch (_) {
      throw failure;
    }
    for (final doc in snap.docs) {
      final data = doc.data();
      final primary = (data['organizationUID'] ?? '').toString().trim();
      final list = data['organizationUIDs'];
      final ids = <String>{
        if (primary.isNotEmpty) primary,
        if (list is List)
          for (final e in list)
            if (e.toString().trim().isNotEmpty) e.toString().trim(),
      };
      pending.addAll(ids.intersection(orgs));
    }
  }

  await Future.wait([
    for (final orgId in orgs) checkOrg(orgId),
    scanRequests('nationalId', nid),
    scanRequests('phoneNumber', phone),
  ]);
  return DuplicateChainLookup(
    duplicateOrgUids: {...linked, ...pending},
    existingDelegateUid: uid.isEmpty ? null : uid,
    delegateOrgUids: linked,
    pendingOrgUids: pending.difference(linked),
  );
}
