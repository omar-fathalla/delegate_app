import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// Chains hidden from every picker (Fathalla has its own website signup).
bool isHiddenChain({required String uid, required String name}) {
  final n = name.trim().toLowerCase();
  final u = uid.trim().toLowerCase();
  return n.contains('fathalla') ||
      n.contains('فتح الله') ||
      n.contains('فتح_الله') ||
      u.contains('fathalla') ||
      u.contains('فتح_الله');
}

/// Organization id of the Fathalla chain, checked on its own because the id
/// does not contain the name. It came with the delete-request workflow in
/// d8096ea7; which Firebase project it belongs to is not recorded there.
const fathallaChainUid = 'piiobfgxahaeurdjldgj';

/// True when [delegate] belongs to the Fathalla chain directly or through
/// a linked chain (`allOrganizationNames`, TAS-254). Its delete requests go
/// through another path, so neither the card nor the profile offers
/// «طلب حذف» (TAS-634, TAS-659). The one definition for both screens.
bool isFathallaDelegate(Delegate delegate) {
  final orgUid = delegate.organizationUID.toLowerCase().trim();
  return isHiddenChain(uid: orgUid, name: delegate.organizationName) ||
      orgUid.contains('فتح الله') ||
      orgUid == fathallaChainUid ||
      delegate.allOrganizationNames.any(
        (name) => isHiddenChain(uid: '', name: name),
      );
}

/// Fields that belong to one chain's record and are never copied from the
/// company's record in another chain.
const Set<String> kChainSpecificCompanyFields = {
  'id',
  'uid',
  'organizationUID',
  'organizationName',
  'organizationCode',
  'companyCodeInOrg',
  'status',
  'delegates',
  'delegatesCount',
  'totalApprovedDelegates',
  'admins',
  'deferredPayment',
  'createdAt',
  'updatedAt',
  'registeredVia',
  'registeredFromRequestId',
  'registeredFromOrganizationUID',
  'companyCodeInOrgPending',
};

/// TAS-524: private company fields. They are never copied to a new chain
/// (the rules refuse them on the company doc, which every known identity can
/// read) and the move script keeps the old values in companies/{co}/private.
const Set<String> kPrivateCompanyFields = {
  'documentUrls',
  'commercialRegisterNumber',
  'taxCardNumber',
  'phone',
  'email',
};

/// The record written under organizations/{orgId}/companies/{companyUID}
/// when an approved request puts the company in a chain it was not in.
///
/// Company-wide fields (name, type, the deferred-payment flag…) come from
/// [template], the company's record in another chain, except
/// [kPrivateCompanyFields]. Chain fields are set for the new chain; counters
/// and the deferred amount start at 0.
Map<String, dynamic> buildChainCompanyRecord({
  required Map<String, dynamic>? template,
  required String companyUID,
  required String companyName,
  required String orgId,
  required String orgName,
  required String orgCode,
  required String? companyCode,
  required String status,
  String? templateOrgId,
  String? requestId,
}) {
  final data = <String, dynamic>{
    if (template != null)
      for (final e in template.entries)
        if (!kChainSpecificCompanyFields.contains(e.key) &&
            !kPrivateCompanyFields.contains(e.key))
          e.key: e.value,
  };
  final name = (template?['name'] ?? '').toString().trim();
  data['id'] = companyUID;
  data['uid'] = companyUID;
  data['name'] = name.isNotEmpty ? name : companyName;
  data['organizationUID'] = orgId;
  data['organizationName'] = orgName;
  data['organizationCode'] = orgCode;
  data['companyCodeInOrg'] = companyCode ?? '';
  if (companyCode == null || companyCode.isEmpty) {
    data['companyCodeInOrgPending'] = true;
  }
  data['status'] = status;
  data['delegates'] = 0;
  data['delegatesCount'] = 0;
  data['totalApprovedDelegates'] = 0;
  data['deferredPayment'] = 0;
  data['hasDeferredPayment'] = template?['hasDeferredPayment'] == true;
  final admins = template?['admins'];
  data['admins'] = admins is num ? 0 : (admins ?? 0);
  data['registeredVia'] = 'add_organization_approval';
  if (requestId != null && requestId.isNotEmpty) {
    data['registeredFromRequestId'] = requestId;
  }
  if (templateOrgId != null && templateOrgId.isNotEmpty) {
    data['registeredFromOrganizationUID'] = templateOrgId;
  }
  data['createdAt'] = FieldValue.serverTimestamp();
  data['updatedAt'] = FieldValue.serverTimestamp();
  return data;
}

/// Status written on a new chain record: the template's value when it is an
/// approved/active one (keeps that project's convention), else 'active'.
String chainRecordStatus(Map<String, dynamic>? template) {
  final s = (template?['status'] ?? '').toString().trim();
  const approved = {
    'active',
    'Active',
    'approved',
    'Approved',
    'ACTIVE',
    'APPROVED',
  };
  return approved.contains(s) ? s : 'active';
}

/// Makes sure the company has a record in every chain in [chains]
/// (orgId -> chain name) and that the supervisor is an admin there, like
/// mobile 1.14.3 approvals did. Idempotent: existing records are never
/// overwritten. Returns the chains where a record was created.
///
/// TAS-492: [addSupervisorAdmin] false writes the company records only.
/// Technical support passes false: the rules let only the super-admin / the
/// chain's admin write `admins`, so approveDelegateDocuments adds the
/// supervisor as admin on the server, in the approval transaction.
Future<List<String>> ensureCompanyInChains({
  required FirebaseFirestore firestore,
  required String companyUID,
  required String companyName,
  required Map<String, String> chains,
  required String supervisorUid,
  required String supervisorName,
  required String supervisorPhone,
  Iterable<String> preferredTemplateOrgs = const [],
  String? requestId,
  bool addSupervisorAdmin = true,
}) async {
  final co = companyUID.trim();
  if (co.isEmpty || chains.isEmpty) return const [];
  final created = <String>[];

  // Lazily find the company's record in another chain.
  Map<String, dynamic>? template;
  String? templateOrgId;
  var templateSearched = false;
  Future<void> findTemplate() async {
    if (templateSearched) return;
    templateSearched = true;
    final tried = <String>{};
    Future<bool> tryOrg(String orgId) async {
      if (orgId.isEmpty || !tried.add(orgId)) {
        return false;
      }
      final snap = await firestore
          .collection('organizations')
          .doc(orgId)
          .collection('companies')
          .doc(co)
          .get();
      if (!snap.exists) return false;
      template = snap.data();
      templateOrgId = orgId;
      return true;
    }

    for (final id in preferredTemplateOrgs) {
      if (await tryOrg(id.trim())) return;
    }
    final orgs = await firestore.collection('organizations').get();
    for (final o in orgs.docs) {
      if (await tryOrg(o.id)) return;
    }
  }

  for (final entry in chains.entries) {
    final orgId = entry.key.trim();
    if (orgId.isEmpty) continue;
    final orgRef = firestore.collection('organizations').doc(orgId);
    final ref = orgRef.collection('companies').doc(co);
    final existing = await ref.get();
    if (!existing.exists) {
      await findTemplate();
      final orgSnap = await orgRef.get();
      final org = orgSnap.data() ?? const <String, dynamic>{};
      final orgName = entry.value.trim().isNotEmpty
          ? entry.value.trim()
          : (org['name'] ?? org['title'] ?? orgId).toString();
      final orgCode = (org['code'] ?? org['organizationCode'] ?? '').toString();
      final companyCode = await _freeCompanyCode(
        firestore,
        orgId,
        co,
        (template?['companyCodeInOrg'] ?? '').toString().trim(),
      );
      final record = buildChainCompanyRecord(
        template: template,
        companyUID: co,
        companyName: companyName,
        orgId: orgId,
        orgName: orgName,
        orgCode: orgCode,
        companyCode: companyCode,
        status: chainRecordStatus(template),
        templateOrgId: templateOrgId,
        requestId: requestId,
      );
      final wrote = await firestore.runTransaction<bool>((tx) async {
        final again = await tx.get(ref);
        if (again.exists) return false;
        tx.set(ref, record);
        return true;
      });
      if (wrote) created.add(orgId);
    }

    final sup = supervisorUid.trim();
    if (!addSupervisorAdmin || sup.isEmpty) continue;
    final adminRef = ref.collection('admins').doc(sup);
    final adminSnap = await adminRef.get();
    if (!adminSnap.exists) {
      await adminRef.set({
        'uid': sup,
        'name': supervisorName,
        'phone': supervisorPhone,
        'role': 'company-admin',
        'companyUID': co,
        'companyName': companyName,
        'organizationUID': orgId,
        'organizationName': entry.value,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }
  return created;
}

/// The company's code from its other chain, if no other company in [orgId]
/// already uses it. Null when it is taken or cannot be checked (the record
/// is then flagged companyCodeInOrgPending for the chain to assign one).
Future<String?> _freeCompanyCode(
  FirebaseFirestore firestore,
  String orgId,
  String companyUID,
  String code,
) async {
  if (code.isEmpty) return null;
  try {
    final snap = await firestore
        .collection('organizations')
        .doc(orgId)
        .collection('companies')
        .where('companyCodeInOrg', isEqualTo: code)
        .limit(2)
        .get();
    final taken = snap.docs.any((d) => d.id != companyUID);
    return taken ? null : code;
  } catch (_) {
    return null;
  }
}

/// Ids in `config/subscriptions.freeChainOrgUids` (the base chain). Empty when
/// the config is missing or unreadable.
Future<Set<String>> loadFreeChainIds(FirebaseFirestore firestore) async {
  try {
    final cfg = await firestore.doc('config/subscriptions').get();
    final raw = cfg.data()?['freeChainOrgUids'];
    if (raw is! List) return const {};
    return {
      for (final v in raw)
        if ((v?.toString().trim() ?? '').isNotEmpty) v.toString().trim(),
    };
  } catch (_) {
    return const {};
  }
}

/// Client re-check used when the server stamp is missing (or is the old
/// "org_not_in_company" failure): every chain must exist, and a hidden chain
/// is allowed only when the company is already in it, or when it is the base
/// chain (TAS-254 / TAS-256: every new delegate is registered there and
/// approval registers the company in it). Returns the first bad chain id, or
/// null.
Future<String?> firstInvalidRequestChain({
  required FirebaseFirestore firestore,
  required String companyUID,
  required List<String> orgIds,
}) async => (await checkRequestChains(
  firestore: firestore,
  companyUID: companyUID,
  orgIds: orgIds,
)).bad;

/// [firstInvalidRequestChain] plus, from the same reads, the chains the
/// company is already registered in ([companyIn]).
///
/// TAS-487: a supervisor may only create the pending delegate placeholder
/// under a company record that exists in that chain (the nested delegates
/// create rule checks it, and auditDelegateCreateOrgs deletes the doc
/// otherwise). Chains the company is not in yet get no placeholder; approval
/// registers the company there and creates the delegate doc. A company read
/// that fails counts as "not in" (no placeholder, approval fills it).
Future<({String? bad, Set<String> companyIn})> checkRequestChains({
  required FirebaseFirestore firestore,
  required String companyUID,
  required List<String> orgIds,
}) async {
  // Every chain in parallel; the first bad one in request order wins.
  final ids = [
    for (final raw in orgIds)
      if (raw.trim().isNotEmpty) raw.trim(),
  ];
  final co = companyUID.trim();
  final freeChains = await loadFreeChainIds(firestore);
  final results = await Future.wait(
    ids.map((orgId) async {
      final org = await firestore.collection('organizations').doc(orgId).get();
      if (!org.exists) return (bad: true, inChain: false);
      var inChain = false;
      if (co.isNotEmpty) {
        try {
          inChain = (await org.reference.collection('companies').doc(co).get())
              .exists;
        } catch (_) {
          inChain = false;
        }
      }
      if (freeChains.contains(orgId)) return (bad: false, inChain: inChain);
      final data = org.data() ?? const <String, dynamic>{};
      final name = (data['name'] ?? data['title'] ?? orgId).toString();
      if (isHiddenChain(uid: orgId, name: name) && !inChain) {
        return (bad: true, inChain: false);
      }
      return (bad: false, inChain: inChain);
    }),
  );
  String? bad;
  final companyIn = <String>{};
  for (var i = 0; i < ids.length; i++) {
    if (results[i].bad) {
      bad ??= ids[i];
    } else if (results[i].inChain) {
      companyIn.add(ids[i]);
    }
  }
  return (bad: bad, companyIn: companyIn);
}

const String kRequestChainUnavailableMessage =
    'لا يمكن الطلب على سلسلة غير متاحة. حدّث الصفحة واختر سلسلة أخرى.';
const String kRegisterCompanyInChainDeniedMessage =
    'تعذر تسجيل الشركة في السلسلة الجديدة: ليس لديك صلاحية على كل السلاسل المطلوبة.';

/// True when the server stamp on a request blocks approval. Only a real
/// 'failed' (chain missing / hidden) blocks; a missing stamp or the old
/// 'org_not_in_company' reason falls back to [firstInvalidRequestChain].
bool approvalStampBlocks(Map<String, dynamic>? request) {
  final mark = (request?['orgCompanyCheck'] ?? '').toString();
  if (mark != 'failed') return false;
  final reason = (request?['orgCompanyCheckReason'] ?? '').toString();
  return reason != 'org_not_in_company';
}
