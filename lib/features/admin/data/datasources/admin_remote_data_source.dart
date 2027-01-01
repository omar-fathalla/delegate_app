import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/attendance/domain/attendance_day_logs.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/admin/data/models/admin_user_model.dart';
import 'package:delegate_app/features/admin/data/models/branch_model.dart';
import 'package:delegate_app/features/admin/domain/on_leave_today.dart';
import 'package:delegate_app/features/profile/domain/awaiting_chain_copy.dart';
import 'package:delegate_app/features/profile/data/models/delegate_identity.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

abstract class AdminRemoteDataSource {
  Future<List<Map<String, dynamic>>> getOrganizations();
  Future<List<BranchModel>> getBranches();
  Future<BranchModel> addBranch(BranchModel branch);
  Future<BranchModel> updateBranch(BranchModel branch);
  Future<void> deleteBranch(String branchId);
  Future<AdminUserModel> createAdmin(AdminUserModel admin);
  Future<List<AdminUserModel>> getAdmins();
  Future<void> updateAdminUser(AdminUserModel admin);
  Future<void> deleteAdminUser(String adminId);
  Future<void> suspendAdminUser(String adminId, bool suspend);
  Future<List<Map<String, dynamic>>> getCompaniesForOrg(String organizationUID);

  /// [preferOrganizationUID] (TAS-642): when the list spans every chain,
  /// a delegate's copy in this chain wins the de-duplication, so the card
  /// shows and acts on the caller's own chain copy. Empty keeps the old rule.
  Future<List<DelegateModel>> getCompanyDelegates(
    String organizationUID,
    String companyUID, {
    String preferOrganizationUID = '',
  });
  String? get lastDelegatesWarning;

  /// Unique delegates with a check-in today (TAS-739: ids, not a count, so
  /// a delegate on leave who checked in anyway is not counted twice).
  Future<Set<String>> getTodayCheckedInDelegateIds(
    String organizationId,
    String companyId,
  );

  /// TAS-739: delegates with an approved full-day leave covering today.
  Future<Set<String>> getTodayOnLeaveDelegateIds(
    String organizationId,
    String companyId,
  );
  Future<int> getTotalCompaniesCount(String organizationId);
}

class AdminRemoteDataSourceImpl implements AdminRemoteDataSource {
  final FirebaseFirestore firestore;
  final FirebaseFunctions? functions;

  /// Set by [getCompanyDelegates] when some chains failed but others loaded.
  @override
  String? lastDelegatesWarning;

  /// The clock (a test seam; TAS-585).
  final DateTime Function() _now;

  AdminRemoteDataSourceImpl({
    required this.firestore,
    this.functions,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  CollectionReference get _branches => firestore.collection('branches');

  @override
  Future<List<Map<String, dynamic>>> getOrganizations() async {
    try {
      final snapshot = await firestore.collection('organizations').get();
      return snapshot.docs
          .map((doc) => {'uid': doc.id, ...doc.data()})
          .toList();
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في جلب المنظمات.');
    }
  }

  @override
  Future<List<BranchModel>> getBranches() async {
    try {
      developer.log('DEBUG: getBranches called');
      final snapshot = await _branches.get();
      developer.log(
        'DEBUG: getBranches snapshot size: ${snapshot.docs.length}',
      );
      final branches = snapshot.docs.map((doc) {
        developer.log('DEBUG: Parsing branch doc: ${doc.id} -> ${doc.data()}');
        return BranchModel.fromFirestore(doc);
      }).toList();
      branches.sort((a, b) => a.branchName.compareTo(b.branchName));
      developer.log(
        'DEBUG: getBranches parsed successfully: ${branches.length} branches',
      );
      return branches;
    } on FirebaseException catch (e) {
      developer.log('DEBUG: getBranches FirebaseException: $e');
      throwFirestoreFailure(e, 'فشل في جلب بيانات الفروع.');
    } catch (e, stack) {
      developer.log('DEBUG: getBranches Generic Exception: $e\n$stack');
      rethrow;
    }
  }

  @override
  Future<BranchModel> addBranch(BranchModel branch) async {
    try {
      final data = branch.toMap();
      final ref = await _branches.add(data);
      BranchesSessionCache.invalidate();

      // If the branch is assigned to an organization, save it directly under the organization's branches subcollection
      if (branch.organizationUID != null &&
          branch.organizationUID!.isNotEmpty) {
        final orgBranchData = {
          ...data,
          'id': ref.id,
          'branchId': ref.id,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        await firestore
            .collection('organizations')
            .doc(branch.organizationUID)
            .collection('branches')
            .doc(ref.id)
            .set(orgBranchData, SetOptions(merge: true));
      }

      return BranchModel(
        id: ref.id,
        branchName: branch.branchName,
        latitude: branch.latitude,
        longitude: branch.longitude,
        geofenceRadius: branch.geofenceRadius,
        organizationUID: branch.organizationUID,
        organizationName: branch.organizationName,
      );
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في إضافة الفرع.');
    }
  }

  @override
  Future<BranchModel> updateBranch(BranchModel branch) async {
    try {
      final data = branch.toUpdateMap();
      await _branches.doc(branch.id).update(data);
      BranchesSessionCache.invalidate();

      if (branch.organizationUID != null &&
          branch.organizationUID!.isNotEmpty) {
        final orgBranchData = {
          ...data,
          'id': branch.id,
          'branchId': branch.id,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        await firestore
            .collection('organizations')
            .doc(branch.organizationUID)
            .collection('branches')
            .doc(branch.id)
            .set(orgBranchData, SetOptions(merge: true));
      }

      return branch;
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في تحديث بيانات الفرع.');
    }
  }

  @override
  Future<void> deleteBranch(String branchId) async {
    try {
      // Check if branch belongs to an organization to clean up subcollection
      try {
        final doc = await _branches.doc(branchId).get();
        final orgUID =
            (doc.data() as Map<String, dynamic>?)?['organizationUID']
                as String?;
        if (orgUID != null && orgUID.isNotEmpty) {
          await firestore
              .collection('organizations')
              .doc(orgUID)
              .collection('branches')
              .doc(branchId)
              .delete();
        }
      } catch (_) {}

      await _branches.doc(branchId).delete();
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في حذف الفرع.');
    } finally {
      // Always refresh the shared branches list after any delete attempt
      // (full, partial org-subcollection cleanup, or failure).
      BranchesSessionCache.invalidate();
    }
  }

  /// Staff (admin) accounts only. The createStaffUser callable creates the
  /// Firebase Auth user with no password and emails a set-password link.
  /// No password is generated, stored or sent by the app. Delegate accounts
  /// and delegate login (phone + national ID) are not affected.
  @override
  Future<AdminUserModel> createAdmin(AdminUserModel admin) async {
    try {
      final result = await (functions ?? FirebaseFunctions.instance)
          .httpsCallable('createStaffUser')
          .call<Map<String, dynamic>>({
            'email': admin.email,
            'phoneNumber': admin.phoneNumber,
            'displayName': admin.displayName,
            'role': AdminUserModel.storedRole(admin.role),
            'organizationUID': admin.organizationUID ?? '',
            'companyUID': admin.companyUID ?? '',
            if (admin.companyName != null) 'companyName': admin.companyName,
            if (admin.jobTitle != null) 'jobTitle': admin.jobTitle,
          });
      final uid = (result.data['uid'] ?? '').toString();
      return AdminUserModel(
        uid: uid,
        phoneNumber: admin.phoneNumber,
        email: admin.email,
        displayName: admin.displayName,
        role: admin.role,
        organizationUID: admin.organizationUID,
        companyUID: admin.companyUID,
        createdAt: admin.createdAt,
        createdBy: admin.createdBy,
        temporaryPassword: '',
      );
    } on FirebaseFunctionsException catch (e) {
      throw ServerFailure(staffCreateErrorMessage(e));
    }
  }

  /// Generic text for a createStaffUser failure with no known reason. The
  /// reason (or the error code) is appended in brackets so a screenshot is
  /// enough to tell why it failed (TAS-709).
  static const kStaffCreateGenericMessage = 'فشل في إنشاء حساب الأدمن.';

  /// Arabic message for a createStaffUser error reason. Keep in step with the
  /// reasons createStaffUser, decideStaffCreate and scopeBlockReason return
  /// (functions/src/staff_accounts*.ts).
  static String staffCreateErrorMessage(FirebaseFunctionsException e) {
    final details = e.details;
    final reason = details is Map ? details['reason']?.toString() : null;
    switch (reason) {
      case 'phone_taken':
        return 'هذا الرقم مسجل من قبل';
      case 'email_taken':
        return 'هذا الإيميل مسجل من قبل';
      case 'invalid_email':
        return 'البريد الإلكتروني غير صحيح';
      case 'invalid_phone':
        return 'رقم الهاتف غير صحيح';
      case 'invalid_name':
        return 'اكتب اسم الأدمن.';
      case 'rate_limited':
        return 'محاولات كثيرة. حاول لاحقاً.';
      case 'role_not_allowed':
      case 'out_of_scope':
      case 'caller_not_allowed':
      case 'super_admin_not_creatable':
      case 'not_staff_role':
        return 'ليس لديك صلاحية لإنشاء هذا الحساب.';
      case 'company_required':
        return 'اختر الشركة لهذا الدور.';
      case 'org_not_found':
      case 'scope_not_found':
        return 'السلسلة أو الشركة المختارة غير موجودة. حدّث الصفحة واختر من جديد.';
      case 'company_not_found':
        return 'الشركة المختارة غير موجودة. حدّث الصفحة واختر من جديد.';
      case 'scope_deleting':
        return 'السلسلة أو الشركة المختارة يجري حذفها، ولا يمكن إضافة أدمن لها.';
      case 'staff_create_disabled':
        return 'إنشاء حسابات الأدمن من التطبيق متوقف حالياً من الخادم. تواصل مع الدعم الفني.';
      case 'caller_not_staff':
      case 'caller_inactive':
        return 'حسابك لا يملك صلاحية إنشاء حسابات حالياً.';
      case 'sign_in_required':
        return 'جلستك انتهت. سجّل الدخول من جديد.';
    }
    final code = (reason != null && reason.isNotEmpty) ? reason : e.code;
    return code.isEmpty
        ? kStaffCreateGenericMessage
        : '$kStaffCreateGenericMessage [$code]';
  }

  @override
  Future<List<AdminUserModel>> getAdmins() async {
    try {
      final snapshot = await firestore
          .collection('users')
          .where(
            'role',
            whereIn: [
              'company-admin',
              'organization-admin',
              'Supervisor',
              'super-admin',
              'super_admin',
              'marketing',
              'marketing_promotion',
              'technical_support',
              'technicalSupport',
              'tech_support',
              'accountant',
              'accounting',
              'hr',
              'company-hr',
            ],
          )
          .get();
      return snapshot.docs
          .map((doc) => AdminUserModel.fromFirestore(doc))
          .toList();
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في جلب بيانات الأدمن.');
    }
  }

  @override
  Future<void> updateAdminUser(AdminUserModel admin) async {
    try {
      await firestore.collection('users').doc(admin.uid).update({
        'displayName': admin.displayName,
        'phoneNumber': admin.phoneNumber,
        'email': admin.email,
      });
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في تحديث بيانات الأدمن.');
    }
  }

  @override
  Future<void> deleteAdminUser(String adminId) async {
    try {
      await firestore.collection('users').doc(adminId).delete();
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في حذف الأدمن.');
    }
  }

  @override
  Future<void> suspendAdminUser(String adminId, bool suspend) async {
    try {
      await firestore.collection('users').doc(adminId).update({
        'isActive': !suspend,
      });
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في تغيير حالة الأدمن.');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getCompaniesForOrg(
    String organizationUID,
  ) async {
    try {
      final snapshot = await firestore
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .get();
      final list = snapshot.docs
          .map((doc) => {'uid': doc.id, ...doc.data()})
          .toList();
      list.sort(
        (a, b) => (a['name']?.toString() ?? '').toLowerCase().compareTo(
          (b['name']?.toString() ?? '').toLowerCase(),
        ),
      );
      return list;
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في جلب بيانات الشركات.');
    }
  }

  @override
  Future<List<DelegateModel>> getCompanyDelegates(
    String organizationUID,
    String companyUID, {
    String preferOrganizationUID = '',
  }) async {
    lastDelegatesWarning = null;
    try {
      final List<DelegateModel> delegatesList = [];

      if (companyUID.isNotEmpty) {
        if (organizationUID.isNotEmpty && organizationUID != 'all') {
          // Direct path query for the specified organization - instant and never requires collectionGroup index!
          final orgDoc = await firestore
              .collection('organizations')
              .doc(organizationUID)
              .get();
          final orgName = orgDoc.data()?['name']?.toString() ?? '';
          final snap = await firestore
              .collection('organizations')
              .doc(organizationUID)
              .collection('companies')
              .doc(companyUID)
              .collection('delegates')
              .limit(1000)
              .get();
          for (final doc in snap.docs) {
            if (!delegateDocHasIdentity(doc.data())) {
              logSkippedGhostDelegate(doc.reference.path);
              continue;
            }
            final data = Map<String, dynamic>.from(doc.data());
            if ((data['organizationUID'] as String?)?.isEmpty ?? true) {
              data['organizationUID'] = organizationUID;
            }
            if ((data['organizationName'] as String?)?.isEmpty ?? true) {
              data['organizationName'] = orgName;
            }
            delegatesList.add(DelegateModel.fromJson(data, doc.id));
          }
        } else {
          // Query all organizations in parallel via direct paths. A single
          // denied chain must not fail the whole list.
          final orgsSnap = await firestore.collection('organizations').get();
          final failedChains = <String>[];
          final futures = orgsSnap.docs.map((orgDoc) async {
            final orgName = orgDoc.data()['name']?.toString() ?? '';
            try {
              final snap = await firestore
                  .collection('organizations')
                  .doc(orgDoc.id)
                  .collection('companies')
                  .doc(companyUID)
                  .collection('delegates')
                  .limit(1000)
                  .get();
              return snap.docs
                  .where((doc) {
                    if (delegateDocHasIdentity(doc.data())) return true;
                    logSkippedGhostDelegate(doc.reference.path);
                    return false;
                  })
                  .map((doc) {
                    final data = Map<String, dynamic>.from(doc.data());
                    if ((data['organizationUID'] as String?)?.isEmpty ?? true) {
                      data['organizationUID'] = orgDoc.id;
                    }
                    if ((data['organizationName'] as String?)?.isEmpty ??
                        true) {
                      data['organizationName'] = orgName;
                    }
                    return DelegateModel.fromJson(data, doc.id);
                  })
                  .toList();
            } catch (_) {
              failedChains.add(orgName.isNotEmpty ? orgName : orgDoc.id);
              return <DelegateModel>[];
            }
          });
          final results = await Future.wait(futures);
          if (failedChains.isNotEmpty) {
            lastDelegatesWarning =
                'تعذر تحميل بعض السلاسل (${failedChains.length}). تم عرض المناديب المتاحين.';
          }
          final Map<String, DelegateModel> unique = {};
          final Map<String, Set<String>> orgNamesByDelegate = {};
          for (final list in results) {
            for (final model in list) {
              final key = model.uid.isNotEmpty ? model.uid : model.phoneNumber;
              // TAS-1193: a chain still to approve is not the delegate's yet.
              if (model.organizationName.isNotEmpty &&
                  !isAwaitingChainCopy(model)) {
                orgNamesByDelegate
                    .putIfAbsent(key, () => {})
                    .add(model.organizationName);
              }
              if (!unique.containsKey(key) ||
                  preferDelegateCopy(
                    current: unique[key]!,
                    candidate: model,
                    preferOrganizationUID: preferOrganizationUID,
                  )) {
                unique[key] = model;
              }
            }
          }

          for (final entry in unique.entries) {
            final allOrgs =
                orgNamesByDelegate[entry.key]
                    ?.where((s) => s.isNotEmpty)
                    .toList() ??
                [];
            if (allOrgs.length > 1) {
              delegatesList.add(
                entry.value.copyWith(allOrganizationNames: allOrgs),
              );
            } else {
              delegatesList.add(entry.value);
            }
          }
          if (delegatesList.isEmpty && failedChains.isNotEmpty) {
            throw ServerFailure(
              'فشل في جلب قائمة المناديب. (خطأ في الصلاحيات)',
            );
          }
        }
      } else if (organizationUID.isNotEmpty && organizationUID != 'all') {
        final compSnap = await firestore
            .collection('organizations')
            .doc(organizationUID)
            .collection('companies')
            .get();
        final futures = compSnap.docs.map(
          (cDoc) => firestore
              .collection('organizations')
              .doc(organizationUID)
              .collection('companies')
              .doc(cDoc.id)
              .collection('delegates')
              .limit(1000)
              .get(),
        );
        final results = await Future.wait(futures);
        final Map<String, DelegateModel> unique = {};
        for (final res in results) {
          for (final doc in res.docs) {
            if (!delegateDocHasIdentity(doc.data())) {
              logSkippedGhostDelegate(doc.reference.path);
              continue;
            }
            final model = DelegateModel.fromJson(doc.data(), doc.id);
            unique[model.uid] = model;
          }
        }
        delegatesList.addAll(unique.values);
      } else {
        // TAS-894: super admin, every chain. The chains load in parallel (the
        // time is the slowest chain, not the sum), and a chain that fails
        // does not fail the whole list (same warning as the company path).
        final orgsSnap = await firestore.collection('organizations').get();
        final Map<String, DelegateModel> unique = {};
        final failedChains = <String>[];
        Object? firstChainError;
        final perChain = await Future.wait(
          orgsSnap.docs.map((orgDoc) async {
            try {
              final compSnap = await firestore
                  .collection('organizations')
                  .doc(orgDoc.id)
                  .collection('companies')
                  .get();
              return await Future.wait(
                compSnap.docs.map(
                  (cDoc) => firestore
                      .collection('organizations')
                      .doc(orgDoc.id)
                      .collection('companies')
                      .doc(cDoc.id)
                      .collection('delegates')
                      .limit(1000)
                      .get(),
                ),
              );
            } catch (e) {
              firstChainError ??= e;
              final orgName = orgDoc.data()['name']?.toString() ?? '';
              failedChains.add(orgName.isNotEmpty ? orgName : orgDoc.id);
              return <QuerySnapshot<Map<String, dynamic>>>[];
            }
          }),
        );
        // Every chain failed (offline, no access): the first error goes to
        // the usual handling below, as before.
        if (firstChainError != null &&
            failedChains.length == orgsSnap.docs.length) {
          throw firstChainError!;
        }
        if (failedChains.isNotEmpty) {
          lastDelegatesWarning =
              'تعذر تحميل بعض السلاسل (${failedChains.length}). تم عرض المناديب المتاحين.';
        }
        // Same order as the old loop, so the same copy wins on a duplicate.
        for (final results in perChain) {
          for (final res in results) {
            for (final doc in res.docs) {
              if (!delegateDocHasIdentity(doc.data())) {
                logSkippedGhostDelegate(doc.reference.path);
                continue;
              }
              final model = DelegateModel.fromJson(doc.data(), doc.id);
              final shown = unique[model.uid];
              if (shown != null &&
                  settledCopyWins(current: shown, candidate: model) == false) {
                continue;
              }
              unique[model.uid] = model;
            }
          }
        }
        delegatesList.addAll(unique.values);
      }

      // Fetch marketing staff from /users for Organization or General Manager assignment
      // Only fetch marketing staff if this is an organization-wide query (no specific company)
      if (companyUID.isEmpty) {
        try {
          Query<Map<String, dynamic>> usersQuery = firestore
              .collection('users')
              .where('role', whereIn: ['marketing', 'marketing_promotion']);

          if (organizationUID.isNotEmpty) {
            usersQuery = usersQuery.where(
              'organizationUID',
              isEqualTo: organizationUID,
            );
          }

          final usersSnap = await usersQuery.get();
          for (final uDoc in usersSnap.docs) {
            final uData = uDoc.data();
            final uRole = uData['role'] as String? ?? '';
            final roleEnum = uRole == 'marketing'
                ? UserRole.marketing
                : uRole == 'marketing_promotion'
                ? UserRole.marketingPromotion
                : UserRole.delegate;

            final roleBadge = uRole == 'marketing'
                ? '📢 (تسويق الفروع)'
                : '🖼️ (تسويق العروض)';

            final dName = uData['displayName'] as String? ?? 'تسويق';

            delegatesList.add(
              DelegateModel(
                uid: uDoc.id,
                firstName: dName,
                middleName: '',
                lastName: '',
                fullName: '$dName $roleBadge',
                nationalityID: '',
                motherName: '',
                city: '',
                phoneNumber: uData['phoneNumber'] as String? ?? '',
                gender: DelegateGender.male,
                position: DelegatePosition.supervisor,
                birthDate: null,
                organizationUID: uData['organizationUID'] as String? ?? '',
                organizationName: uData['organizationName'] as String? ?? '',
                companyUID: '',
                companyName: '',
                status: DelegateStatus.approved,
                delegatePublicId: '',
                allReceiptCodes: const [],
                createdAt: DateTime.now(),
                createdBy: uData['createdBy'] as String? ?? '',
                hasPendingUpdate: false,
                isDeductedFromCompany: false,
                isPrinted: false,
                isProfileComplete: true,
                numberOfDocuments: 0,
                paymentAmount: 0,
                version: 1,
                documents: const [],
                role: roleEnum,
              ),
            );
          }
        } catch (_) {}
      }

      return delegatesList;
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في جلب قائمة المناديب.');
    } catch (e) {
      if (e is Failure) rethrow;
      throw ServerFailure('فشل في جلب قائمة المناديب.');
    }
  }

  @override
  Future<Set<String>> getTodayOnLeaveDelegateIds(
    String organizationId,
    String companyId,
  ) => loadTodayOnLeaveDelegateIds(
    firestore,
    organizationUID: organizationId,
    companyUID: companyId,
  );

  @override
  Future<Set<String>> getTodayCheckedInDelegateIds(
    String organizationId,
    String companyId,
  ) async {
    try {
      final now = _now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));
      // TAS-585: same rule as the attendance sheet on the admin home: read
      // from yesterday (a session from last night still running counts
      // today), every log type (check-outs pair the sessions), then keep
      // today's logs with logsForDay.
      final readFrom = startOfDay.subtract(const Duration(days: 1));
      try {
        await MissingCheckOutRule.ensureLoaded(firestore);
      } catch (_) {}

      Query<Map<String, dynamic>> query = firestore.collection(
        kAttendanceCollection,
      );
      if (organizationId.isNotEmpty) {
        query = query.where('organizationId', isEqualTo: organizationId);
      }
      if (companyId.isNotEmpty) {
        query = query.where('companyId', isEqualTo: companyId);
      }

      QuerySnapshot<Map<String, dynamic>> snapshot;
      try {
        snapshot = await query
            .where(
              'timestamp',
              isGreaterThanOrEqualTo: Timestamp.fromDate(readFrom),
            )
            .where('timestamp', isLessThan: Timestamp.fromDate(endOfDay))
            .get();
      } catch (e) {
        // The (scope, timestamp) index is missing: read the scope and filter
        // here (a limit without orderBy would return an arbitrary slice
        // without today's logs), and say so.
        developer.log(
          'TAS-585: checked-in range query failed, reading the scope: $e',
          name: 'AdminRemoteDataSource',
        );
        snapshot = await query.get();
      }

      final allLogsByDelegate = <String, List<Map<String, dynamic>>>{};
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final delegateId = (data['delegateId'] ?? data['userId'] ?? '')
            .toString();
        if (delegateId.isEmpty) continue;
        allLogsByDelegate.putIfAbsent(delegateId, () => []).add({
          ...data,
          kAttendanceDocIdKey: doc.id, // TAS-574: pairing by id
        });
      }

      final uniqueDelegateIds = <String>{};
      allLogsByDelegate.forEach((delegateId, logs) {
        final today = logsForDay(logs, startOfDay, now);
        if (today.any((l) => l['type'] == 'check_in')) {
          uniqueDelegateIds.add(delegateId);
        }
      });
      return uniqueDelegateIds;
    } on FirebaseException catch (_) {
      return <String>{};
    } catch (_) {
      return <String>{};
    }
  }

  @override
  Future<int> getTotalCompaniesCount(String organizationId) async {
    try {
      if (organizationId.isNotEmpty) {
        final snapshot = await firestore
            .collection('organizations')
            .doc(organizationId)
            .collection('companies')
            .get();
        return snapshot.docs.length;
      } else {
        final snapshot = await firestore.collectionGroup('companies').get();
        return snapshot.docs.length;
      }
    } catch (_) {
      return 0;
    }
  }
}

/// TAS-642: whether [candidate] should replace [current], two copies of one
/// delegate in different chains. A copy in [preferOrganizationUID] (the
/// caller's chain) always wins, whatever its status: holds are written per
/// chain copy and are not synced, so the caller must see and act on their
/// own chain's copy. Otherwise an active / approved copy replaces one that
/// is not.
bool preferDelegateCopy({
  required Delegate current,
  required Delegate candidate,
  String preferOrganizationUID = '',
}) {
  final settled = settledCopyWins(current: current, candidate: candidate);
  if (settled != null) return settled;
  final prefer = preferOrganizationUID.trim();
  if (prefer.isNotEmpty) {
    if (current.organizationUID == prefer) return false;
    if (candidate.organizationUID == prefer) return true;
  }
  bool live(Delegate d) =>
      d.status == DelegateStatus.active || d.status == DelegateStatus.approved;
  return !live(current) && live(candidate);
}

/// TAS-739: delegates with an approved full-day leave covering [now]'s day,
/// in the dashboard's scope. Shared by the «Today's Overview» card and the
/// attendance sheet behind it so both count the same people.
///
/// Scope follows the rules for `leave_requests` reads: a chain (with or
/// without a company) for org-scoped staff, a company for company-scoped
/// staff. With neither (super admin, all chains) nothing is read: that view
/// shows no absent count. Any read error gives an empty set, so the count
/// falls back to the old one instead of failing the card.
/// TAS-739 follow-up: the company's zone ([CompanyClock.zoneFor]) for the
/// leave days; Africa/Cairo when there is no company or the read fails.
Future<String> _companyZone(
  FirebaseFirestore firestore,
  String companyUID,
) async {
  if (companyUID.isEmpty) return CompanyClock.cairoZone;
  try {
    final doc = await firestore
        .collection('company_payroll_configs')
        .doc(companyUID)
        .get();
    final data = doc.data();
    return CompanyClock.zoneFor(
      timeZone: data?['timeZone'],
      currency: data?['currency'],
    );
  } catch (_) {
    return CompanyClock.cairoZone;
  }
}

Future<Set<String>> loadTodayOnLeaveDelegateIds(
  FirebaseFirestore firestore, {
  required String organizationUID,
  required String companyUID,
  DateTime? now,
}) async {
  if (organizationUID.isEmpty && companyUID.isEmpty) return <String>{};
  try {
    Query<Map<String, dynamic>> query = firestore.collection('leave_requests');
    if (organizationUID.isNotEmpty) {
      query = query.where('organizationUID', isEqualTo: organizationUID);
    }
    if (companyUID.isNotEmpty) {
      query = query.where('companyUID', isEqualTo: companyUID);
    }
    final snap = await query.where('status', isEqualTo: 'approved').get();
    return delegatesOnFullDayLeave(
      snap.docs.map((d) => d.data()),
      now ?? DateTime.now(),
      zone: await _companyZone(firestore, companyUID),
    );
  } catch (e) {
    developer.log('TAS-739: leave_requests read failed: $e');
    return <String>{};
  }
}
