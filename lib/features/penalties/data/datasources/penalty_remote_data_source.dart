import 'package:delegate_app/core/storage/storage_media.dart';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/core/firestore/chunked_batch.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:delegate_app/core/error/exceptions.dart';
import 'package:delegate_app/core/services/firestore_resilience_helper.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_model.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';

import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/data/datasources/official_penalty_rules_seeder.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';

abstract class PenaltyRemoteDataSource {
  Future<void> createPenalty(PenaltyModel penalty);
  Future<List<PenaltyModel>> getCompanyPenalties(
    String companyId, {
    String? organizationId,
  });
  Future<List<PenaltyModel>> getDelegatePenalties({
    required String delegateId,
    String? companyId,
    String? phoneNumber,
    String? fullName,
  });
  Stream<List<PenaltyModel>> streamDelegatePenalties({
    required String delegateId,
    String? companyId,
  });

  /// Penalties whose subject (`targetDelegateId`) is the signed-in staff user,
  /// by uid or phone. Every query pins `companyId` so the staff list rule can
  /// prove it, and nothing about anyone else is fetched.
  Future<List<PenaltyModel>> getOwnPenalties({
    required String uid,
    required String companyId,
    String? phoneNumber,
  });
  Future<List<PenaltyModel>> getAllPenalties();
  Future<void> updatePenaltyStatus({
    required String penaltyId,
    required PenaltyStatus status,
    String? rejectionReason,
    String? reviewerName,
  });
  Future<void> deletePenalty(String penaltyId);

  /// TAS-365: respondToPenalty callable. [action] is `acknowledge`,
  /// `dispute` or `resolve` ([decision] `uphold` / `cancel`). Throws
  /// [ServerException] with the server's Arabic message.
  Future<String> respondToPenalty({
    required String penaltyId,
    required String action,
    String? reason,
    String? decision,
  });
  Future<void> updatePenalty(PenaltyModel penalty);
  Future<EvidenceFile> uploadEvidenceFile({
    required File file,
    required String penaltyId,
    required String companyId,
  });
  Future<List<PenaltyRuleModel>> getPenaltyRules();
  Future<void> savePenaltyRule(PenaltyRuleModel rule);
  Future<void> updatePenaltyRuleConfidentiality(
    String ruleId,
    bool isConfidential,
  );
  Future<void> deletePenaltyRule(String ruleId);
  Future<void> seedDefaultPenaltyRules();
}

class PenaltyRemoteDataSourceImpl implements PenaltyRemoteDataSource {
  final FirebaseFirestore firestore;
  final FirebaseStorage storage;

  /// Signed-in uid stamped as `createdBy` on penalty notifications.
  final String? Function() currentUid;

  PenaltyRemoteDataSourceImpl({
    required this.firestore,
    required this.storage,
    String? Function()? currentUid,
    this.respondCallable,
  }) : currentUid = currentUid ?? _authUid;

  /// TAS-365: test seam for the respondToPenalty callable.
  final Future<Object?> Function(Map<String, dynamic> payload)? respondCallable;

  static String? _authUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  /// TAS-266: penalty notifications carry no organization fields, so the
  /// rules accept them from staff without a companyUID (branches marketing
  /// manager, marketing) only through `createdBy == auth.uid`. Before this
  /// the manager's approval updated the penalty but every follow-up
  /// notification was denied.
  ///
  /// TAS-51: `createdBy` alone is no longer accepted from non-global staff,
  /// so the sender's own organization / company (from users/{uid}, read once)
  /// rides along too.
  Future<Map<String, dynamic>> _sender() async {
    final uid = currentUid();
    if (uid == null || uid.isEmpty) return const <String, dynamic>{};
    return {...await _senderTenant(uid), 'createdBy': uid};
  }

  /// TAS-767: the Arabic currency word of a penalty's notifications, from
  /// `company_payroll_configs/{companyId}.currency` (same rule as the
  /// server). A missing or unreadable config falls back to the penalty's own
  /// `currency`, else EGP. Notification text only: the 1000 limit is the
  /// same number in every currency.
  Future<String> _currencyLabelAr(
    String companyId,
    String? penaltyCurrency,
  ) async {
    final fallback = PayrollCurrency.fromCode(penaltyCurrency);
    final id = companyId.trim();
    if (id.isEmpty || id.contains('/')) return fallback.labelAr;
    try {
      final code =
          (await firestore.collection('company_payroll_configs').doc(id).get())
              .data()?['currency'];
      if (code == null || code.toString().trim().isEmpty)
        return fallback.labelAr;
      return PayrollCurrency.fromCode(code).labelAr;
    } catch (_) {
      return fallback.labelAr;
    }
  }

  Map<String, String>? _senderTenantCache;
  String? _senderTenantUid;

  Future<Map<String, String>> _senderTenant(String uid) async {
    if (_senderTenantUid == uid && _senderTenantCache != null) {
      return _senderTenantCache!;
    }
    try {
      final data =
          (await firestore.collection('users').doc(uid).get()).data() ??
          const <String, dynamic>{};
      String pick(String a, String b) {
        final v = (data[a] ?? data[b] ?? '').toString().trim();
        return v == 'all' ? '' : v;
      }

      final org = pick('organizationUID', 'organizationId');
      final co = pick('companyUID', 'companyId');
      _senderTenantUid = uid;
      return _senderTenantCache = {
        if (org.isNotEmpty) 'organizationUID': org,
        if (co.isNotEmpty) 'companyUID': co,
      };
    } catch (e) {
      debugPrint('penalty notification: sender tenant not read: $e');
      return const <String, String>{};
    }
  }

  CollectionReference<Map<String, dynamic>> get _penaltiesRef =>
      firestore.collection('penalties');

  @override
  Future<void> createPenalty(PenaltyModel penalty) async {
    try {
      final docRef = _penaltiesRef.doc(
        penalty.penaltyId.isNotEmpty ? penalty.penaltyId : null,
      );
      bool isConfidential = penalty.isConfidential;
      if (!isConfidential) {
        final confidentialTitles = await _getConfidentialRuleTitles();
        final cleanTitle = penalty.title
            .replaceAll('(مخالفة مكررة)', '')
            .trim()
            .toLowerCase();
        final fullTitle = penalty.title.trim().toLowerCase();
        if (confidentialTitles.contains(cleanTitle) ||
            confidentialTitles.contains(fullTitle) ||
            confidentialTitles.any(
              (ct) => cleanTitle.contains(ct) || ct.contains(cleanTitle),
            )) {
          isConfidential = true;
        }
      }

      final finalPenalty = PenaltyModel(
        penaltyId: docRef.id,
        companyId: penalty.companyId,
        companyName: penalty.companyName,
        organizationId: penalty.organizationId,
        branchId: penalty.branchId,
        branchName: penalty.branchName,
        createdById: penalty.createdById,
        createdByName: penalty.createdByName,
        title: penalty.title,
        category: penalty.category,
        incidentDescription: penalty.incidentDescription,
        fineAmount: penalty.fineAmount,
        currency: penalty.currency,
        status: penalty.status,
        evidenceFiles: penalty.evidenceFiles,
        targetDelegateId: penalty.targetDelegateId,
        targetDelegateName: penalty.targetDelegateName,
        isRepeated: penalty.isRepeated,
        isConfidential: isConfidential,
        createdAt: penalty.createdAt,
        updatedAt: penalty.updatedAt,
      );

      await docRef.set(finalPenalty.toJson());

      // Comprehensive Notification Dispatching
      try {
        final fineStr = finalPenalty.fineAmount.toStringAsFixed(0);
        final cur = await _currencyLabelAr(
          finalPenalty.companyId,
          finalPenalty.currency,
        );
        final branchStr =
            (finalPenalty.branchName != null &&
                finalPenalty.branchName!.trim().isNotEmpty)
            ? finalPenalty.branchName!
            : 'الفرع المحدد';
        final delegateStr =
            (finalPenalty.targetDelegateName != null &&
                finalPenalty.targetDelegateName!.trim().isNotEmpty)
            ? finalPenalty.targetDelegateName!
            : 'المندوب';
        final descStr = finalPenalty.incidentDescription.trim();

        // TAS-365: the delegate's notification is written by the server
        // (onPenaltyCreated / onPenaltyUpdated) when the penalty reaches
        // ISSUED. A new penalty starts PENDING_BRANCHES_MARKETING, so the
        // delegate is not told about a penalty that may still be rejected.

        // -------------------------------------------------------------
        // 2. Notifications to Company Supervisors & Company Admins (مشرفي ومسؤولي الشركة)
        // -------------------------------------------------------------
        final supTitle =
            'مخالفة جديدة على مندوب بشركتكم (${finalPenalty.companyName})';
        final supBody =
            'تم تسجيل مخالفة (${finalPenalty.title}) بمبلغ $fineStr $cur على المندوب ($delegateStr) بفرع ($branchStr).'
            '${descStr.isNotEmpty ? "\nالتفاصيل: $descStr" : ""}';

        final notifiedSupervisorUids = <String>{};

        // A. Direct queries for supervisors of this company in `users` collection
        try {
          final compSupervisorsSnap1 = await firestore
              .collection('users')
              .where('companyUID', isEqualTo: finalPenalty.companyId)
              .get();

          for (final uDoc in compSupervisorsSnap1.docs) {
            final uData = uDoc.data();
            final role = uData['role']?.toString().toLowerCase() ?? '';
            if (role.contains('supervisor') ||
                role.contains('company') ||
                role.contains('admin')) {
              notifiedSupervisorUids.add(uDoc.id);
              final phone = (uData['phoneNumber'] ?? uData['phone']) as String?;
              await firestore.collection('notifications').add({
                ...await _sender(),
                'title': supTitle,
                'body': supBody,
                'type': 'penalty',
                'penaltyId': docRef.id,
                'companyId': finalPenalty.companyId,
                'companyName': finalPenalty.companyName,
                'branchId': finalPenalty.branchId,
                'branchName': finalPenalty.branchName,
                'targetDelegateId': finalPenalty.targetDelegateId,
                'targetDelegateName': finalPenalty.targetDelegateName,
                'fineAmount': finalPenalty.fineAmount,
                'category': finalPenalty.category,
                'incidentDescription': finalPenalty.incidentDescription,
                'createdById': finalPenalty.createdById,
                'createdByName': finalPenalty.createdByName,
                'senderName': finalPenalty.createdByName,
                'senderRole': 'supervisor',
                'delegateUid': uDoc.id,
                if (phone != null && phone.isNotEmpty) 'phoneNumber': phone,
                'isRead': false,
                'read': false,
                'createdAt': FieldValue.serverTimestamp(),
                'deletedBy': <String>[],
              });
            }
          }

          final compSupervisorsSnap2 = await firestore
              .collection('users')
              .where('companyId', isEqualTo: finalPenalty.companyId)
              .get();

          for (final uDoc in compSupervisorsSnap2.docs) {
            if (notifiedSupervisorUids.contains(uDoc.id)) continue;
            final uData = uDoc.data();
            final role = uData['role']?.toString().toLowerCase() ?? '';
            if (role.contains('supervisor') ||
                role.contains('company') ||
                role.contains('admin')) {
              notifiedSupervisorUids.add(uDoc.id);
              final phone = (uData['phoneNumber'] ?? uData['phone']) as String?;
              await firestore.collection('notifications').add({
                ...await _sender(),
                'title': supTitle,
                'body': supBody,
                'type': 'penalty',
                'penaltyId': docRef.id,
                'companyId': finalPenalty.companyId,
                'companyName': finalPenalty.companyName,
                'branchId': finalPenalty.branchId,
                'branchName': finalPenalty.branchName,
                'targetDelegateId': finalPenalty.targetDelegateId,
                'targetDelegateName': finalPenalty.targetDelegateName,
                'fineAmount': finalPenalty.fineAmount,
                'category': finalPenalty.category,
                'incidentDescription': finalPenalty.incidentDescription,
                'createdById': finalPenalty.createdById,
                'createdByName': finalPenalty.createdByName,
                'senderName': finalPenalty.createdByName,
                'senderRole': 'supervisor',
                'delegateUid': uDoc.id,
                if (phone != null && phone.isNotEmpty) 'phoneNumber': phone,
                'isRead': false,
                'read': false,
                'createdAt': FieldValue.serverTimestamp(),
                'deletedBy': <String>[],
              });
            }
          }
        } catch (_) {}

        // B. Company & Supervisor channel broadcast records
        final supTargets = finalPenalty.isConfidential
            ? [
                'company_${finalPenalty.companyId}',
                'supervisor_${finalPenalty.companyId}',
              ]
            : [
                'company_${finalPenalty.companyId}',
                'supervisor_${finalPenalty.companyId}',
                'all_company_supervisors',
              ];

        for (final targetKey in supTargets) {
          await firestore.collection('notifications').add({
            ...await _sender(),
            'title': supTitle,
            'body': supBody,
            'type': 'penalty',
            'penaltyId': docRef.id,
            'companyId': finalPenalty.companyId,
            'companyName': finalPenalty.companyName,
            'branchId': finalPenalty.branchId,
            'branchName': finalPenalty.branchName,
            'targetDelegateId': finalPenalty.targetDelegateId,
            'targetDelegateName': finalPenalty.targetDelegateName,
            'fineAmount': finalPenalty.fineAmount,
            'category': finalPenalty.category,
            'incidentDescription': finalPenalty.incidentDescription,
            'createdById': finalPenalty.createdById,
            'createdByName': finalPenalty.createdByName,
            'senderName': finalPenalty.createdByName,
            'senderRole': 'supervisor',
            'delegateUid': targetKey,
            'isRead': false,
            'read': false,
            'createdAt': FieldValue.serverTimestamp(),
            'deletedBy': <String>[],
          });
        }

        // -------------------------------------------------------------
        // 3. Notifications to Branches Marketing Manager (المرحلة الأولى للاعتماد)
        // -------------------------------------------------------------
        final isDirect = finalPenalty.fineAmount <= 1000.0;
        final bmmTitle = 'مخالفة جديدة قيد مراجعتك واعتمادك';
        final bmmBody = isDirect
            ? 'تم تسجيل مخالفة (${finalPenalty.title}) بمبلغ $fineStr $cur على المندوب ($delegateStr) بشركة (${finalPenalty.companyName}) بفرع ($branchStr). المخالفة ضمن صلاحية اعتمادك وإصدارك الفوري (≤ 1000 $cur).'
            : 'تم تسجيل مخالفة (${finalPenalty.title}) بمبلغ $fineStr $cur على المندوب ($delegateStr) بشركة (${finalPenalty.companyName}) بفرع ($branchStr). المخالفة تتطلب مراجعتك وتمريرها للمدير العام (> 1000 $cur).';

        if (!finalPenalty.isConfidential) {
          for (final roleKey in [
            'branchesMarketingManager',
            'branches_marketing',
            'marketing',
          ]) {
            await firestore.collection('notifications').add({
              ...await _sender(),
              'title': bmmTitle,
              'body': bmmBody,
              'type': 'penalty',
              'penaltyId': docRef.id,
              'companyId': finalPenalty.companyId,
              'companyName': finalPenalty.companyName,
              'branchId': finalPenalty.branchId,
              'branchName': finalPenalty.branchName,
              'targetDelegateId': finalPenalty.targetDelegateId,
              'targetDelegateName': finalPenalty.targetDelegateName,
              'fineAmount': finalPenalty.fineAmount,
              'category': finalPenalty.category,
              'incidentDescription': finalPenalty.incidentDescription,
              'createdById': finalPenalty.createdById,
              'createdByName': finalPenalty.createdByName,
              'senderName': finalPenalty.createdByName,
              'senderRole': 'supervisor',
              'delegateUid': roleKey,
              'isRead': false,
              'read': false,
              'createdAt': FieldValue.serverTimestamp(),
              'deletedBy': <String>[],
            });
          }
        }

        // -------------------------------------------------------------
        // 4. Notifications to General Management / Super Admin / Tech Support
        // -------------------------------------------------------------
        final gmTitle = finalPenalty.isConfidential
            ? 'إشعار تسجيل مخالفة سرية على النظام'
            : 'إشعار تسجيل مخالفة جديدة على النظام';
        final gmBody = finalPenalty.isConfidential
            ? 'تم تسجيل مخالفة سرية (${finalPenalty.title}) بمبلغ $fineStr $cur على المندوب ($delegateStr) بشركة (${finalPenalty.companyName}).'
            : 'تم تسجيل مخالفة (${finalPenalty.title}) بمبلغ $fineStr $cur على المندوب ($delegateStr) بشركة (${finalPenalty.companyName}) بفرع ($branchStr)، وهي الآن قيد المراجعة والاعتماد الأول من مدير تسويق الفروع.';

        final adminRoleKeys = finalPenalty.isConfidential
            ? [
                'organizationAdmin',
                'super-admin',
                'superAdmin',
                'technicalSupport',
                'technical_support',
              ]
            : ['organizationAdmin', 'super-admin'];

        for (final roleKey in adminRoleKeys) {
          await firestore.collection('notifications').add({
            ...await _sender(),
            'title': gmTitle,
            'body': gmBody,
            'type': 'penalty',
            'penaltyId': docRef.id,
            'companyId': finalPenalty.companyId,
            'companyName': finalPenalty.companyName,
            'branchId': finalPenalty.branchId,
            'branchName': finalPenalty.branchName,
            'targetDelegateId': finalPenalty.targetDelegateId,
            'targetDelegateName': finalPenalty.targetDelegateName,
            'fineAmount': finalPenalty.fineAmount,
            'category': finalPenalty.category,
            'incidentDescription': finalPenalty.incidentDescription,
            'createdById': finalPenalty.createdById,
            'createdByName': finalPenalty.createdByName,
            'senderName': finalPenalty.createdByName,
            'senderRole': 'supervisor',
            'delegateUid': roleKey,
            'isRead': false,
            'read': false,
            'createdAt': FieldValue.serverTimestamp(),
            'deletedBy': <String>[],
          });
        }

        // TAS-229: the managers of this penalty's organization are notified
        // by name on the server (onPenaltyCreated). Company staff cannot
        // read those users here, and a second copy would duplicate them.
      } catch (_) {
        // Notification failure should not block penalty creation
      }
    } on FirebaseException catch (e) {
      throw ServerException(e.message ?? 'فشل في تسجيل الغرامة.');
    } catch (e) {
      throw ServerException('حدث خطأ غير متوقع أثناء تسجيل الغرامة.');
    }
  }

  Set<String> _confidentialRuleTitlesCache = {};
  DateTime? _lastConfidentialRulesFetch;

  Future<Set<String>> _getConfidentialRuleTitles() async {
    final now = DateTime.now();
    if (_lastConfidentialRulesFetch != null &&
        now.difference(_lastConfidentialRulesFetch!) <
            const Duration(minutes: 2) &&
        _confidentialRuleTitlesCache.isNotEmpty) {
      return _confidentialRuleTitlesCache;
    }
    try {
      final rulesSnap = await _penaltyRulesRef
          .where('isConfidential', isEqualTo: true)
          .getResilient(forceServer: true);
      final titles = <String>{};
      for (final doc in rulesSnap.docs) {
        final data = doc.data();
        if (data['title'] != null) {
          final t = data['title'].toString().trim().toLowerCase();
          titles.add(t);
        }
      }
      _confidentialRuleTitlesCache = titles;
      _lastConfidentialRulesFetch = now;
      return titles;
    } catch (_) {
      return _confidentialRuleTitlesCache;
    }
  }

  List<PenaltyModel> _enrichPenaltiesWithConfidentiality(
    List<PenaltyModel> list,
    Set<String> confidentialTitles,
  ) {
    if (confidentialTitles.isEmpty) return list;
    return list.map((p) {
      if (p.isConfidential) return p;
      final cleanTitle = p.title
          .replaceAll('(مخالفة مكررة)', '')
          .trim()
          .toLowerCase();
      final fullTitle = p.title.trim().toLowerCase();
      if (confidentialTitles.contains(cleanTitle) ||
          confidentialTitles.contains(fullTitle) ||
          confidentialTitles.any(
            (ct) => cleanTitle.contains(ct) || ct.contains(cleanTitle),
          )) {
        return PenaltyModel(
          penaltyId: p.penaltyId,
          companyId: p.companyId,
          companyName: p.companyName,
          organizationId: p.organizationId,
          branchId: p.branchId,
          branchName: p.branchName,
          createdById: p.createdById,
          createdByName: p.createdByName,
          createdByPhone: p.createdByPhone,
          title: p.title,
          category: p.category,
          categoryRaw: p.categoryRaw,
          incidentDescription: p.incidentDescription,
          fineAmount: p.fineAmount,
          currency: p.currency,
          status: p.status,
          evidenceFiles: p.evidenceFiles,
          branchesMarketingApprovedBy: p.branchesMarketingApprovedBy,
          branchesMarketingApprovedAt: p.branchesMarketingApprovedAt,
          generalManagerApprovedBy: p.generalManagerApprovedBy,
          generalManagerApprovedAt: p.generalManagerApprovedAt,
          rejectionReason: p.rejectionReason,
          targetDelegateId: p.targetDelegateId,
          targetDelegateName: p.targetDelegateName,
          isRepeated: p.isRepeated,
          isConfidential: true,
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
        );
      }
      return p;
    }).toList();
  }

  @override
  Future<List<PenaltyModel>> getCompanyPenalties(
    String companyId, {
    String? organizationId,
  }) async {
    try {
      Query<Map<String, dynamic>> query = _penaltiesRef;
      if (organizationId != null && organizationId.isNotEmpty) {
        // Org-scoped only (no company composite) so org-admin rules can
        // prove the list without a new index. Company is filtered below.
        query = query.where('organizationId', isEqualTo: organizationId);
      } else if (companyId.isNotEmpty) {
        query = query.where('companyId', isEqualTo: companyId);
      }
      final snapshot = await query.getResilient(forceServer: true);

      var list = snapshot.docs
          .map((doc) => PenaltyModel.fromFirestore(doc))
          .toList();
      if (organizationId != null &&
          organizationId.isNotEmpty &&
          companyId.isNotEmpty) {
        list = list.where((p) => p.companyId == companyId).toList();
      }
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final confidentialTitles = await _getConfidentialRuleTitles();
      return _enrichPenaltiesWithConfidentiality(list, confidentialTitles);
    } on FirebaseException catch (e) {
      throw ServerException(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'فشل في جلب قائمة المخالفات (${e.code}).',
      );
    }
  }

  @override
  Future<List<PenaltyModel>> getDelegatePenalties({
    required String delegateId,
    String? companyId,
    String? phoneNumber,
    String? fullName,
  }) async {
    try {
      final Map<String, PenaltyModel> results = {};

      // 1. Direct query by targetDelegateId == delegateId
      try {
        final snap = await _penaltiesRef
            .where('targetDelegateId', isEqualTo: delegateId)
            .getResilient(forceServer: true);
        for (var doc in snap.docs) {
          results[doc.id] = PenaltyModel.fromFirestore(doc);
        }
      } catch (_) {}

      // 2. Query company's penalties and match personal identifiers
      if (companyId != null && companyId.isNotEmpty) {
        try {
          final compSnap = await _penaltiesRef
              .where('companyId', isEqualTo: companyId)
              .getResilient(forceServer: true);
          for (var doc in compSnap.docs) {
            final model = PenaltyModel.fromFirestore(doc);
            if (_isPenaltyMatchingDelegate(
              model,
              delegateId: delegateId,
              phoneNumber: phoneNumber,
              fullName: fullName,
            )) {
              results[doc.id] = model;
            }
          }
        } catch (_) {}
      }

      final list = results.values.toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final confidentialTitles = await _getConfidentialRuleTitles();
      return _enrichPenaltiesWithConfidentiality(list, confidentialTitles);
    } on FirebaseException catch (e) {
      throw ServerException(e.message ?? 'فشل في جلب مخالفات المندوب.');
    } catch (_) {
      return [];
    }
  }

  @override
  Stream<List<PenaltyModel>> streamDelegatePenalties({
    required String delegateId,
    String? companyId,
  }) {
    return _penaltiesRef
        .where('targetDelegateId', isEqualTo: delegateId)
        .streamResilient(includeMetadataChanges: true)
        .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => PenaltyModel.fromFirestore(doc))
              .toList();
          list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return list;
        });
  }

  @override
  Future<List<PenaltyModel>> getOwnPenalties({
    required String uid,
    required String companyId,
    String? phoneNumber,
  }) async {
    final subjects = {uid.trim(), if (phoneNumber != null) phoneNumber.trim()}
      ..remove('');
    if (companyId.isEmpty || uid.trim().isEmpty) return [];
    try {
      final results = <String, PenaltyModel>{};
      for (final subject in subjects) {
        final snap = await _penaltiesRef
            .where('companyId', isEqualTo: companyId)
            .where('targetDelegateId', isEqualTo: subject)
            .getResilient(forceServer: true);
        for (final doc in snap.docs) {
          final model = PenaltyModel.fromFirestore(doc);
          if (model.companyId == companyId &&
              subjects.contains(model.targetDelegateId?.trim())) {
            results[doc.id] = model;
          }
        }
      }
      final list = results.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final confidentialTitles = await _getConfidentialRuleTitles();
      return _enrichPenaltiesWithConfidentiality(list, confidentialTitles);
    } on FirebaseException catch (e) {
      throw ServerException(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'فشل في جلب مخالفاتك (${e.code}).',
      );
    }
  }

  bool _isPenaltyMatchingDelegate(
    PenaltyModel p, {
    required String delegateId,
    String? phoneNumber,
    String? fullName,
  }) {
    if (p.targetDelegateId != null && p.targetDelegateId!.trim().isNotEmpty) {
      final tid = p.targetDelegateId!.trim();
      if (tid == delegateId) return true;
      if (phoneNumber != null && phoneNumber.trim().isNotEmpty) {
        final cleanTid = tid.replaceAll(RegExp(r'\D'), '');
        final cleanPhone = phoneNumber.replaceAll(RegExp(r'\D'), '');
        if (cleanTid.isNotEmpty && cleanPhone.isNotEmpty) {
          if (cleanTid == cleanPhone ||
              cleanTid.endsWith(cleanPhone) ||
              cleanPhone.endsWith(cleanTid)) {
            return true;
          }
        }
      }
    }

    if (fullName != null &&
        fullName.trim().isNotEmpty &&
        p.targetDelegateName != null &&
        p.targetDelegateName!.trim().isNotEmpty) {
      final tName = p.targetDelegateName!.trim().toLowerCase();
      final fName = fullName.trim().toLowerCase();
      if (tName == fName) return true;
    }

    return false;
  }

  @override
  Future<List<PenaltyModel>> getAllPenalties() async {
    try {
      final snapshot = await _penaltiesRef.getResilient(forceServer: true);
      final list = snapshot.docs
          .map((doc) => PenaltyModel.fromFirestore(doc))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final confidentialTitles = await _getConfidentialRuleTitles();
      return _enrichPenaltiesWithConfidentiality(list, confidentialTitles);
    } on FirebaseException catch (e) {
      throw ServerException(e.message ?? 'فشل في جلب كافة المخالفات.');
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> updatePenaltyStatus({
    required String penaltyId,
    required PenaltyStatus status,
    String? rejectionReason,
    String? reviewerName,
  }) async {
    try {
      final updateData = <String, dynamic>{
        'status': status.toFirestoreString(),
        'updatedAt': FieldValue.serverTimestamp(),
        // TAS-365: same serverTimestamp as updatedAt tells onPenaltyUpdated
        // that this app does not write the delegate's notification itself.
        'notifyByServerAt': FieldValue.serverTimestamp(),
      };

      if (rejectionReason != null && rejectionReason.isNotEmpty) {
        updateData['rejectionReason'] = rejectionReason;
      }

      if (status == PenaltyStatus.pendingGeneralManager &&
          reviewerName != null) {
        updateData['branchesMarketingApprovedBy'] = reviewerName;
        updateData['branchesMarketingApprovedAt'] =
            FieldValue.serverTimestamp();
      } else if (status == PenaltyStatus.issued && reviewerName != null) {
        updateData['generalManagerApprovedBy'] = reviewerName;
        updateData['generalManagerApprovedAt'] = FieldValue.serverTimestamp();
      }

      await _penaltiesRef.doc(penaltyId).update(updateData);

      // Notify relevant parties of status update
      try {
        final penDoc = await _penaltiesRef.doc(penaltyId).get();
        if (penDoc.exists) {
          final pen = PenaltyModel.fromFirestore(penDoc);
          final statusLabel = pen.status.displayName;
          final fineStr = pen.fineAmount.toStringAsFixed(0);
          final cur = await _currencyLabelAr(pen.companyId, pen.currency);
          final branchStr =
              (pen.branchName != null && pen.branchName!.trim().isNotEmpty)
              ? pen.branchName!
              : 'الفرع';
          final delegateStr =
              (pen.targetDelegateName != null &&
                  pen.targetDelegateName!.trim().isNotEmpty)
              ? pen.targetDelegateName!
              : 'المندوب';
          final revName = reviewerName ?? 'المسؤول';

          final revRole =
              (status == PenaltyStatus.issued ||
                  status == PenaltyStatus.rejectedByGeneralManager)
              ? 'superAdmin'
              : 'branchesMarketingManager';

          String updateTitle = 'تحديث حالة المخالفة';
          String updateBody =
              'تم تحديث حالة مخالفة (${pen.title}) على المندوب ($delegateStr) بشركة (${pen.companyName}) إلى: $statusLabel.';

          if (status == PenaltyStatus.pendingGeneralManager) {
            // 1. Forwarded to General Manager (> 1000 in the company's currency)
            final gmPendingTitle =
                'مخالفة بانتظار اعتماد سيادتكم النهائي (> 1000 $cur)';
            final gmPendingBody =
                'قام مدير تسويق الفروع ($revName) بالموافقة على مخالفة (${pen.title}) بمبلغ $fineStr $cur على المندوب ($delegateStr) بشركة (${pen.companyName}) بفرع ($branchStr). المخالفة الآن بانتظار اعتماد سيادتكم النهائي.';

            for (final r in ['organizationAdmin', 'super-admin']) {
              await firestore.collection('notifications').add({
                ...await _sender(),
                'title': gmPendingTitle,
                'body': gmPendingBody,
                'type': 'penalty',
                'penaltyId': penaltyId,
                'companyId': pen.companyId,
                'companyName': pen.companyName,
                'branchId': pen.branchId,
                'branchName': pen.branchName,
                'targetDelegateId': pen.targetDelegateId,
                'targetDelegateName': pen.targetDelegateName,
                'fineAmount': pen.fineAmount,
                'senderName': revName,
                'senderRole': 'branchesMarketingManager',
                'delegateUid': r,
                'isRead': false,
                'read': false,
                'createdAt': FieldValue.serverTimestamp(),
                'deletedBy': <String>[],
              });
            }

            updateTitle = 'تمرير المخالفة للاعتماد النهائي';
            updateBody =
                'تمت الموافقة المبدئية من تسويق الفروع ($revName) وتمرير المخالفة (${pen.title}) بمبلغ $fineStr $cur للاعتماد النهائي من المدير العام.';
          } else if (status == PenaltyStatus.issued) {
            // 2. Officially Issued / Approved
            updateTitle = 'اعتماد وصدور غرامة رسمية';
            updateBody =
                'تم اعتماد الغرامة رسمياً بمبلغ $fineStr $cur على المندوب ($delegateStr) بشركة (${pen.companyName}) بفرع ($branchStr) من قبل ($revName).';

            // Also inform Branches Marketing Manager if approved by GM
            for (final r in [
              'branchesMarketingManager',
              'branches_marketing',
            ]) {
              await firestore.collection('notifications').add({
                ...await _sender(),
                'title': 'اعتماد نهائي للغرامة',
                'body':
                    'اعتمد $revName الغرامة رسمياً بمبلغ $fineStr $cur على المندوب ($delegateStr) بشركة (${pen.companyName}).',
                'type': 'penalty',
                'penaltyId': penaltyId,
                'companyId': pen.companyId,
                'companyName': pen.companyName,
                'branchId': pen.branchId,
                'branchName': pen.branchName,
                'targetDelegateId': pen.targetDelegateId,
                'targetDelegateName': pen.targetDelegateName,
                'fineAmount': pen.fineAmount,
                'senderName': revName,
                'senderRole': 'superAdmin',
                'delegateUid': r,
                'isRead': false,
                'read': false,
                'createdAt': FieldValue.serverTimestamp(),
                'deletedBy': <String>[],
              });
            }
          } else if (status == PenaltyStatus.deducted) {
            updateTitle = 'خصم قيمة المخالفة';
            updateBody =
                'تم خصم قيمة المخالفة ($fineStr $cur) للمندوب ($delegateStr) من مستحقات شركة (${pen.companyName}).';
          } else if (status == PenaltyStatus.rejectedByBranchesMarketing ||
              status == PenaltyStatus.rejectedByGeneralManager) {
            updateTitle = 'رفض وإلغاء الغرامة';
            updateBody =
                'تم رفض وإلغاء المخالفة (${pen.title}) على المندوب ($delegateStr) من قبل ($revName).'
                '${rejectionReason != null && rejectionReason.isNotEmpty ? "\nسبب الرفض: $rejectionReason" : ""}';
          }

          // TAS-365: the delegate's notification (issued, cancelled,
          // deducted, dispute result) is written by onPenaltyUpdated.

          // Notify company supervisors
          await firestore.collection('notifications').add({
            ...await _sender(),
            'title': updateTitle,
            'body': updateBody,
            'type': 'penalty',
            'penaltyId': penaltyId,
            'companyId': pen.companyId,
            'companyName': pen.companyName,
            'branchId': pen.branchId,
            'branchName': pen.branchName,
            'targetDelegateId': pen.targetDelegateId,
            'targetDelegateName': pen.targetDelegateName,
            'fineAmount': pen.fineAmount,
            'senderName': revName,
            'senderRole': revRole,
            'delegateUid': 'company_${pen.companyId}',
            'isRead': false,
            'read': false,
            'createdAt': FieldValue.serverTimestamp(),
            'deletedBy': <String>[],
          });
        }
      } catch (_) {}
    } on FirebaseException catch (e) {
      throw ServerException(e.message ?? 'فشل في تحديث حالة المخالفة.');
    } catch (e) {
      throw ServerException('حدث خطأ غير متوقع أثناء تحديث حالة المخالفة.');
    }
  }

  @override
  Future<void> deletePenalty(String penaltyId) async {
    try {
      await _penaltiesRef.doc(penaltyId).delete();
    } on FirebaseException catch (e) {
      throw ServerException(e.message ?? 'فشل في حذف المخالفة.');
    } catch (_) {
      throw ServerException('حدث خطأ غير متوقع أثناء حذف المخالفة.');
    }
  }

  @override
  Future<String> respondToPenalty({
    required String penaltyId,
    required String action,
    String? reason,
    String? decision,
  }) async {
    try {
      final payload = <String, dynamic>{
        'penaltyId': penaltyId,
        'action': action,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        'decision': ?decision,
      };
      final call =
          respondCallable ??
          (Map<String, dynamic> p) async =>
              (await FirebaseFunctions.instanceFor(
                region: 'us-central1',
              ).httpsCallable('respondToPenalty').call(p)).data;
      final data = await call(payload);
      if (data is Map && data['status'] is String)
        return data['status'] as String;
      return '';
    } on FirebaseFunctionsException catch (e) {
      throw ServerException(e.message ?? 'تعذر إرسال الرد على الجزاء.');
    } on ServerException {
      rethrow;
    } catch (_) {
      throw ServerException('تعذر إرسال الرد على الجزاء. حاول تاني.');
    }
  }

  @override
  Future<void> updatePenalty(PenaltyModel penalty) async {
    try {
      await _penaltiesRef
          .doc(penalty.penaltyId)
          .set(penalty.toJson(), SetOptions(merge: true));
    } on FirebaseException catch (e) {
      throw ServerException(e.message ?? 'فشل في تعديل بيانات المخالفة.');
    } catch (_) {
      throw ServerException('حدث خطأ غير متوقع أثناء تعديل بيانات المخالفة.');
    }
  }

  @override
  Future<EvidenceFile> uploadEvidenceFile({
    required File file,
    required String penaltyId,
    required String companyId,
  }) async {
    try {
      final companyUID = companyId.trim();
      if (companyUID.isEmpty) {
        throw ServerException('تعذر تحديد الشركة لرفع مستند الإثبات.');
      }
      final fileName = file.path.split('/').last.split('\\').last;
      final ext = fileName.split('.').last.toLowerCase();
      final fileType = (ext == 'pdf')
          ? 'PDF'
          : (ext == 'doc' || ext == 'docx')
          ? 'DOC'
          : 'IMAGE';

      final ref = storage
          .ref()
          .child('penalties')
          .child(companyUID)
          .child('evidence')
          .child(penaltyId.isNotEmpty ? penaltyId : 'temp')
          .child('${DateTime.now().millisecondsSinceEpoch}_$fileName');

      final uploadTask = await ref.putFile(file);
      // TAS-42: keep the object path; the URL only for old app versions.
      return EvidenceFile(
        fileUrl: uploadTask.ref.fullPath,
        fileType: fileType,
        fileName: fileName,
        legacyUrl: await LegacyStorageUrls.urlFor(uploadTask.ref),
      );
    } catch (e) {
      throw ServerException('فشل في رفع المستند/الصورة المرفقة.');
    }
  }

  CollectionReference<Map<String, dynamic>> get _penaltyRulesRef =>
      firestore.collection('penalty_rules');

  @override
  Future<List<PenaltyRuleModel>> getPenaltyRules() async {
    try {
      final snapshot = await _penaltyRulesRef
          .orderBy('createdAt', descending: false)
          .getResilient(forceServer: true);
      if (snapshot.docs.isEmpty) {
        // Auto seed default standard violations to Firestore. TAS-880: this
        // throws when the write is refused (only the super admin may create
        // rules); the catch below returns the official schedule instead.
        await seedDefaultPenaltyRules();
        final seeded = await _penaltyRulesRef
            .orderBy('createdAt', descending: false)
            .getResilient(forceServer: true);
        if (seeded.docs.isNotEmpty) {
          // TAS-930: the seeder gives every rule the same createdAt.
          return sortPenaltyRules(
            seeded.docs.map((doc) => PenaltyRuleModel.fromFirestore(doc)),
          );
        }
      } else {
        return sortPenaltyRules(
          snapshot.docs.map((doc) => PenaltyRuleModel.fromFirestore(doc)),
        );
      }

      // Fallback if empty
      return officialViolationsSchedule
          .map(
            (v) => PenaltyRuleModel(
              id: 'standard_${v.id}',
              title: v.title,
              defaultFine: v.defaultFine,
              repeatedFine: v.repeatedFine,
              isConfidential: false,
              category: v.category,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
              createdBy: 'system_default',
            ),
          )
          .toList();
    } catch (e) {
      // Offline / fallback from official schedule
      return officialViolationsSchedule
          .map(
            (v) => PenaltyRuleModel(
              id: 'standard_${v.id}',
              title: v.title,
              defaultFine: v.defaultFine,
              repeatedFine: v.repeatedFine,
              isConfidential: false,
              category: v.category,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
              createdBy: 'system_default',
            ),
          )
          .toList();
    }
  }

  @override
  Future<void> savePenaltyRule(PenaltyRuleModel rule) async {
    try {
      final docRef = rule.id.isNotEmpty && !rule.id.startsWith('temp_')
          ? _penaltyRulesRef.doc(rule.id)
          : _penaltyRulesRef.doc();
      final modelToSave = PenaltyRuleModel(
        id: docRef.id,
        title: rule.title,
        defaultFine: rule.defaultFine,
        repeatedFine: rule.repeatedFine,
        isConfidential: rule.isConfidential,
        category: rule.category,
        categoryRaw: rule.categoryRaw,
        createdAt: rule.createdAt,
        updatedAt: DateTime.now(),
        createdBy: rule.createdBy,
      );
      await docRef.set(modelToSave.toJson(), SetOptions(merge: true));
    } catch (e) {
      throw ServerException('فشل في حفظ إعدادات بند الغرامة: $e');
    }
  }

  @override
  Future<void> updatePenaltyRuleConfidentiality(
    String ruleId,
    bool isConfidential,
  ) async {
    try {
      final ruleDoc = await _penaltyRulesRef.doc(ruleId).get();
      final ruleData = ruleDoc.data();
      final ruleTitle = ruleData?['title'] as String?;

      await _penaltyRulesRef.doc(ruleId).update({
        'isConfidential': isConfidential,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _lastConfidentialRulesFetch = null;

      // Synchronize all existing penalties matching this rule's title
      if (ruleTitle != null && ruleTitle.trim().isNotEmpty) {
        final penaltiesSnap = await penaltiesWithTitle(
          firestore,
          ruleTitle,
        ).get();
        await commitInChunks(firestore, penaltiesSnap.docs, (b, doc) {
          b.update(doc.reference, {
            'isConfidential': isConfidential,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
      }
    } catch (e) {
      throw ServerException('فشل في تعديل حالة سرية الغرامة: $e');
    }
  }

  @override
  Future<void> deletePenaltyRule(String ruleId) async {
    try {
      await _penaltyRulesRef.doc(ruleId).delete();
    } catch (e) {
      throw ServerException('فشل في حذف بند الغرامة: $e');
    }
  }

  /// TAS-880: adds only the missing official items (never overwrites an
  /// edited one) and throws on failure. [getPenaltyRules] catches it and
  /// returns the official schedule, so a reader who may not create rules
  /// (anyone but the super admin) still gets a list.
  @override
  Future<void> seedDefaultPenaltyRules() async {
    try {
      await seedMissingOfficialPenaltyRules(
        firestore,
        createdBy: 'system_default',
      );
    } catch (e) {
      throw ServerException('فشل في استيراد اللائحة الافتراضية: $e');
    }
  }
}
