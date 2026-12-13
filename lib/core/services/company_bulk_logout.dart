import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// TAS-901: one company as the bulk-logout tab lists it. A company lives in
/// every chain it is linked to (`organizations/{org}/companies/{id}`, the
/// autolink keeps a delegate copy in each), so the list groups the copies by
/// company id and keeps the chains.
@immutable
class BulkLogoutCompany {
  const BulkLogoutCompany({
    required this.companyUID,
    required this.name,
    required this.organizationUIDs,
  });

  final String companyUID;

  /// One stable name: the most frequent name over the chain copies (ties:
  /// the first in chain order), so the list does not jump between copies.
  final String name;

  /// The chains this company is in, sorted.
  final List<String> organizationUIDs;
}

/// TAS-901: what happened in one chain.
enum ChainLogoutOutcome {
  /// Company stamp written and every delegate copy marked.
  done,

  /// Company stamp written, but marking the delegate copies failed part way.
  /// The logout is in force anyway: the session check reads the company
  /// stamp (`delegatesForceLogoutAt`), only the per-delegate flag is missing.
  stampedPartially,

  /// The company stamp was not written (missing company doc, permission
  /// denied, network). Nothing changed in this chain.
  failed,
}

@immutable
class ChainLogoutResult {
  const ChainLogoutResult({
    required this.organizationUID,
    required this.outcome,
    this.markedDelegates = 0,
    this.error,
  });

  final String organizationUID;
  final ChainLogoutOutcome outcome;
  final int markedDelegates;
  final String? error;
}

@immutable
class CompanyForceLogoutResult {
  const CompanyForceLogoutResult(this.chains);

  final List<ChainLogoutResult> chains;

  /// Chains where the logout is in force (stamp written).
  List<ChainLogoutResult> get inForce =>
      chains.where((c) => c.outcome != ChainLogoutOutcome.failed).toList();

  List<ChainLogoutResult> get failed =>
      chains.where((c) => c.outcome == ChainLogoutOutcome.failed).toList();

  bool get anyInForce => inForce.isNotEmpty;
  bool get allInForce => chains.isNotEmpty && failed.isEmpty;
  int get markedDelegates =>
      chains.fold(0, (total, c) => total + c.markedDelegates);
}

/// TAS-901: bulk force logout of one company over all its chains. Kept apart
/// from [SessionManagementService] so it takes a [FirebaseFirestore] and can
/// be tested with a fake.
class CompanyBulkLogout {
  CompanyBulkLogout(this._db, {@visibleForTesting this.commitBatch});

  final FirebaseFirestore _db;

  /// Tests replace the batch commit to fail part way through a chain.
  final Future<void> Function(WriteBatch batch)? commitBatch;

  static const _batchLimit = 400;
  static const _defaultReason =
      'تم إنهاء جلسات مناديب الشركة من الإدارة لتحديث البيانات. يُرجى إعادة تسجيل الدخول.';

  /// The org id of a `organizations/{org}/companies/{id}` doc, or null for a
  /// `companies` collection anywhere else.
  static String? orgIdOf(DocumentReference<Map<String, dynamic>> ref) {
    final segments = ref.path.split('/');
    if (segments.length == 4 &&
        segments[0] == 'organizations' &&
        segments[2] == 'companies') {
      return segments[1];
    }
    return null;
  }

  /// Companies the caller manages. A super admin with no chain sees every
  /// chain's companies; one bound to a chain sees that chain only.
  Future<List<BulkLogoutCompany>> loadCompanies({
    required String callerOrganizationUID,
  }) async {
    final QuerySnapshot<Map<String, dynamic>> snap =
        callerOrganizationUID.isNotEmpty
        ? await _db
              .collection('organizations')
              .doc(callerOrganizationUID)
              .collection('companies')
              .get()
        : await _db.collectionGroup('companies').get();

    final names = <String, Map<String, int>>{};
    final firstName = <String, String>{};
    final chains = <String, Set<String>>{};
    for (final doc in snap.docs) {
      final org = orgIdOf(doc.reference);
      if (org == null) continue;
      final id = doc.id;
      chains.putIfAbsent(id, () => <String>{}).add(org);
      final name = (doc.data()['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      firstName.putIfAbsent(id, () => name);
      final counts = names.putIfAbsent(id, () => <String, int>{});
      counts[name] = (counts[name] ?? 0) + 1;
    }

    final list = <BulkLogoutCompany>[];
    for (final entry in chains.entries) {
      final counts = names[entry.key] ?? const <String, int>{};
      var best = firstName[entry.key] ?? '';
      var bestCount = counts[best] ?? 0;
      counts.forEach((n, c) {
        if (c > bestCount) {
          best = n;
          bestCount = c;
        }
      });
      list.add(
        BulkLogoutCompany(
          companyUID: entry.key,
          name: best,
          organizationUIDs: entry.value.toList()..sort(),
        ),
      );
    }
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  /// Delegate copies the logout will mark: the sum over the company's chains
  /// (the same docs [forceLogout] writes). Null when any chain could not be
  /// counted, so the screen says «unknown» instead of a misleading 0.
  Future<int?> countDelegateCopies(BulkLogoutCompany company) async {
    var total = 0;
    var failed = false;
    for (final org in company.organizationUIDs) {
      try {
        final agg = await _companyRef(
          org,
          company.companyUID,
        ).collection('delegates').count().get();
        total += agg.count ?? 0;
      } catch (e) {
        debugPrint('TAS-901 count failed in $org: ${e.runtimeType}');
        failed = true;
      }
    }
    return failed ? null : total;
  }

  /// Chain names for [organizationUIDs] (`organizations/{id}.name`), falling
  /// back to the id when a chain has no name or cannot be read.
  Future<Map<String, String>> chainNames(
    Iterable<String> organizationUIDs,
  ) async {
    final names = <String, String>{};
    for (final org in organizationUIDs) {
      var name = '';
      try {
        final doc = await _db.collection('organizations').doc(org).get();
        name = (doc.data()?['name'] ?? '').toString().trim();
      } catch (_) {}
      names[org] = name.isEmpty ? org : name;
    }
    return names;
  }

  /// The org id of any doc under `organizations/{org}/...`, or null.
  static String? orgIdOfPath(String path) {
    final segments = path.split('/');
    if (segments.length >= 2 && segments[0] == 'organizations') {
      return segments[1];
    }
    return null;
  }

  /// Stamps the company in every chain and marks its delegate copies there.
  /// Never falls back to a default chain: no chains, no writes.
  Future<CompanyForceLogoutResult> forceLogout({
    required BulkLogoutCompany company,
    String? reason,
    String? adminUid,
  }) async {
    final text = reason ?? _defaultReason;
    final by = adminUid ?? 'super-admin';
    final results = <ChainLogoutResult>[];
    for (final org in company.organizationUIDs) {
      results.add(await _logoutChain(org, company, text, by));
    }
    return CompanyForceLogoutResult(results);
  }

  DocumentReference<Map<String, dynamic>> _companyRef(String org, String co) =>
      _db.collection('organizations').doc(org).collection('companies').doc(co);

  Future<ChainLogoutResult> _logoutChain(
    String org,
    BulkLogoutCompany company,
    String reason,
    String by,
  ) async {
    final companyRef = _companyRef(org, company.companyUID);
    try {
      // update() fails on a missing doc, so a chain without the company is
      // reported as failed instead of creating a stray company doc.
      await companyRef.update({
        'delegatesForceLogoutAt': FieldValue.serverTimestamp(),
        'forceLogoutReason': reason,
        'forceLogoutBy': by,
      });
    } catch (e) {
      debugPrint('TAS-901 bulk logout stamp failed in $org: ${e.runtimeType}');
      return ChainLogoutResult(
        organizationUID: org,
        outcome: ChainLogoutOutcome.failed,
        error: e.runtimeType.toString(),
      );
    }

    var marked = 0;
    try {
      final delegates = await companyRef.collection('delegates').get();
      final docs = delegates.docs;
      for (var i = 0; i < docs.length; i += _batchLimit) {
        final end = i + _batchLimit > docs.length
            ? docs.length
            : i + _batchLimit;
        final batch = _db.batch();
        for (final doc in docs.sublist(i, end)) {
          batch.update(doc.reference, {
            'requireReLogin': true,
            'forceLogoutAt': FieldValue.serverTimestamp(),
            'forceLogoutReason': reason,
            // TAS-875: an old id_card_changed code must not hide this reason.
            'forceLogoutCode': FieldValue.delete(),
            'forceLogoutBy': by,
          });
        }
        await (commitBatch ?? (b) => b.commit())(batch);
        marked += end - i;
      }
    } catch (e) {
      debugPrint('TAS-901 bulk logout marks failed in $org: ${e.runtimeType}');
      await _audit(org, company, marked, reason, by, partial: true);
      return ChainLogoutResult(
        organizationUID: org,
        outcome: ChainLogoutOutcome.stampedPartially,
        markedDelegates: marked,
        error: e.runtimeType.toString(),
      );
    }

    await _audit(org, company, marked, reason, by, partial: false);
    return ChainLogoutResult(
      organizationUID: org,
      outcome: ChainLogoutOutcome.done,
      markedDelegates: marked,
    );
  }

  /// One security log line per chain the logout reached (no delegate data).
  Future<void> _audit(
    String org,
    BulkLogoutCompany company,
    int affected,
    String reason,
    String by, {
    required bool partial,
  }) async {
    try {
      await _db.collection('security_audit_logs').add({
        'actionType': 'إنهاء جلسات شركة كاملة (جماعي)',
        'companyUID': company.companyUID,
        'companyName': company.name,
        'organizationUID': org,
        'performedBy': by,
        'affectedCount': affected,
        'reason': reason,
        'timestamp': FieldValue.serverTimestamp(),
        'status': partial ? 'executed_partial' : 'executed',
      });
    } catch (_) {}
  }
}
