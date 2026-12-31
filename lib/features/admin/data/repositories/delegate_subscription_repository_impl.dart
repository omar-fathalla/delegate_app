import 'package:delegate_app/core/utils/request_type.dart';
import 'package:delegate_app/core/storage/storage_media.dart';
import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/notifications/list_global_notify_staff_parse.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/services/delegate_duplicate.dart';
import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/domain/entities/chain_selection.dart';
import 'package:delegate_app/features/admin/data/company_chain_registration.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';

/// TAS-1145: one key per role. The app reads several spellings of each role,
/// so a second key showed the same alert twice.
const _requestAlertRoleKeys = ['super-admin', 'technicalSupport'];

class DelegateSubscriptionRepositoryImpl
    implements DelegateSubscriptionRepository {
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;
  final FirebaseFunctions? _functionsOverride;

  DelegateSubscriptionRepositoryImpl({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
    FirebaseFunctions? functions,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance,
       _functionsOverride = functions;

  FirebaseFunctions get _functions =>
      _functionsOverride ??
      FirebaseFunctions.instanceFor(region: 'us-central1');

  @override
  Future<Either<Failure, String>> submitSubscriptionRequest({
    required String supervisorUid,
    required String supervisorName,
    required String supervisorPhone,
    required String companyUID,
    required String companyName,
    required String organizationUID,
    required String organizationName,
    List<String> organizationUIDs = const [],
    List<String> organizationNames = const [],
    List<String> skippedDuplicateOrgUIDs = const [],
    bool baseChainExcluded = false,
    required String firstName,
    required String secondName,
    required String thirdName,
    required String phoneNumber,
    required String nationalId,
    required File profileImage,
    required File nationalIdFront,
    required File nationalIdBack,
    required SubscriptionPaymentMethod paymentMethod,
    String? receiptCode,
    File? receiptImage,
    double? fee,
    int? remainingMonths,
  }) async {
    try {
      final docRef = _firestore.collection('delegate_requests').doc();
      final requestId = docRef.id;

      // Subscription terms are always computed here (never trusted from the
      // caller). From 2027 the paid methods are Paymob (online) and
      // «يخصم من الشركة» (TAS-711: the super admin approves it through the
      // approveCompanyDeductionRequest callable and the company is billed).
      final now = SubscriptionCycleHelper.currentTime();
      final isFree = SubscriptionCycleHelper.isFreePromotionActive(
        now,
        companyUID,
      );
      if (!isFree) {
        // TAS-727: freeChain is kept; the server (verifyFreeChainRequest)
        // waives it, or rejects it when the company is in a paid chain.
        if (paymentMethod != SubscriptionPaymentMethod.companyDeduction &&
            paymentMethod != SubscriptionPaymentMethod.freeChain) {
          paymentMethod = SubscriptionPaymentMethod.paymob;
        }
        receiptCode = null;
        receiptImage = null;
      }
      final paymentStatus = isFree
          ? SubscriptionPaymentStatus.waived
          : SubscriptionPaymentStatus.pending;

      // 0. Global uniqueness: a delegate can belong to one company only.
      // Clients cannot query other companies, so this is enforced by the
      // Admin-SDK callable checkDelegateDuplicate (pending requests and
      // existing delegates, national ID and phone).
      final cleanNationalId = nationalId.trim();
      final cleanPhone = phoneNumber.trim();
      try {
        final callable = _functions.httpsCallable(
          CloudCallableNames.checkDelegateDuplicate,
        );
        final result = await callable.call({
          'nationalId': cleanNationalId,
          'phoneNumber': cleanPhone,
          'companyUID': companyUID,
        });
        final raw = result.data;
        final data = raw is Map
            ? Map<dynamic, dynamic>.from(raw)
            : <dynamic, dynamic>{};
        // TAS-917: a reason the screen shows in the app language.
        final duplicate = duplicateFailure(
          DelegateDuplicateResult.fromMap(data),
        );
        if (duplicate != null) return Left(duplicate);
      } on FirebaseFunctionsException catch (e) {
        if (e.code == 'already-exists' || e.code == 'failed-precondition') {
          final details = e.details;
          if (details is Map) {
            final duplicate = duplicateFailure(
              DelegateDuplicateResult.fromMap(
                Map<dynamic, dynamic>.from(details),
              ),
            );
            if (duplicate != null) return Left(duplicate);
          }
        }
        return Left(duplicateCheckFailure(e));
      }

      // 0b. Payment method & receipt validation
      if (paymentMethod == SubscriptionPaymentMethod.branchReceipt) {
        final cleanCode = normalizeReceiptCode(receiptCode) ?? '';
        receiptCode = cleanCode;
        if (cleanCode.length != 5) {
          return Left(
            submitFailure(
              kSubmitReceiptCodeLength,
              kSubmitReceiptCodeLengthMessage,
            ),
          );
        }
        if (receiptImage == null) {
          return Left(
            submitFailure(
              kSubmitReceiptImageMissing,
              kSubmitReceiptImageMissingMessage,
            ),
          );
        }
        final checkUsed = await isReceiptCodeUsed(
          cleanCode,
          companyUID: companyUID,
        );
        // TAS-921: a failed check stops the request instead of letting it through.
        final checkFailed = checkUsed.isLeft();
        final isUsed = checkUsed.fold((_) => false, (used) => used);
        if (checkFailed) {
          return const Left(receiptCheckFailedFailure);
        }
        if (isUsed) {
          return const Left(receiptCodeUsedFailure);
        }
      } else if (paymentMethod == SubscriptionPaymentMethod.instaPay) {
        if (receiptImage == null) {
          return Left(
            submitFailure(
              kSubmitInstaPayImageMissing,
              kSubmitInstaPayImageMissingMessage,
            ),
          );
        }
      }

      // 1. Bind the storage folder to this company, then upload images.
      final intent = await ensureStorageUploadIntentResult(
        functions: _functions,
        folderId: requestId,
        companyUID: companyUID,
        where: 'subscription',
      );
      final intentReason = intent.reason;
      if (intentReason != null) {
        // TAS-903: the reason travels with the failure; the message keeps
        // the Arabic text for callers that show it as is.
        return Left(
          StorageIntentFailure(
            storageUploadIntentArabicText(intentReason),
            reason: intentReason,
            problemCode: intent.problemCode,
          ),
        );
      }

      // 2. Upload Profile Image. TAS-331: each file is stored by its
      // Storage path (`<field>Path`); the download URL is written only for
      // older app versions while write_legacy_storage_urls is on ('' after).
      final profileSnap = await _storage
          .ref('delegate_documents/$requestId/profile.jpg')
          .putFile(profileImage);
      final profilePath = profileSnap.ref.fullPath;
      final profileUrl = await LegacyStorageUrls.urlFor(profileSnap.ref) ?? '';

      // 2. Upload National ID Front
      final frontSnap = await _storage
          .ref('delegate_documents/$requestId/national_id_front.jpg')
          .putFile(nationalIdFront);
      final frontPath = frontSnap.ref.fullPath;
      final frontUrl = await LegacyStorageUrls.urlFor(frontSnap.ref) ?? '';

      // 3. Upload National ID Back
      final backSnap = await _storage
          .ref('delegate_documents/$requestId/national_id_back.jpg')
          .putFile(nationalIdBack);
      final backPath = backSnap.ref.fullPath;
      final backUrl = await LegacyStorageUrls.urlFor(backSnap.ref) ?? '';

      // 4. Upload Receipt Image (if provided)
      String? receiptUrl;
      String receiptPath = '';
      if (receiptImage != null) {
        final receiptSnap = await _storage
            .ref('delegate_subscription_receipts/$requestId/receipt.jpg')
            .putFile(receiptImage);
        receiptPath = receiptSnap.ref.fullPath;
        receiptUrl = await LegacyStorageUrls.urlFor(receiptSnap.ref) ?? '';
      }

      // 5. Subscription cycle dates and prorated fee
      final cycleCode = SubscriptionCycleHelper.getCycleCode(now);
      final cycleStartDate = SubscriptionCycleHelper.getCycleStartDate(now);
      final cycleEndDate = SubscriptionCycleHelper.getCycleEndDate(now);
      final calculatedRemainingMonths =
          SubscriptionCycleHelper.getRemainingMonthsInCycle(now);
      // TAS-727: nothing is due for a free-chain-only company.
      final calculatedFee = paymentMethod == SubscriptionPaymentMethod.freeChain
          ? 0.0
          : SubscriptionCycleHelper.getProratedSubscriptionFee(now, companyUID);

      final fullName = '$firstName $secondName $thirdName'.trim();

      final resolveOrgs = resolveOrganizationUIDs(
        organizationUID: organizationUID,
        organizationUIDs: organizationUIDs,
      );
      final nameByUid = <String, String>{
        organizationUID: organizationName,
        for (
          var i = 0;
          i < organizationUIDs.length && i < organizationNames.length;
          i++
        )
          organizationUIDs[i]: organizationNames[i],
      };
      final resolveNames = [
        for (final id in resolveOrgs)
          (nameByUid[id] ?? '').trim().isEmpty ? id : nameByUid[id]!.trim(),
      ];

      if (companyUID.trim().isEmpty) {
        return Left(submitFailure(kSubmitNoCompany, kSubmitNoCompanyMessage));
      }
      // Any company may request any chain; approval registers the company
      // in chains it is not in yet. Only missing/hidden chains are refused.
      final chainCheck = await checkRequestChains(
        firestore: _firestore,
        companyUID: companyUID,
        orgIds: resolveOrgs,
      );
      if (chainCheck.bad != null) {
        return const Left(chainUnavailableFailure);
      }

      final request = DelegateSubscriptionRequest(
        id: requestId,
        supervisorUid: supervisorUid,
        supervisorName: supervisorName,
        supervisorPhone: supervisorPhone,
        companyUID: companyUID,
        companyName: companyName,
        organizationUID: organizationUID,
        organizationName: organizationName,
        organizationUIDs: resolveOrgs,
        organizationNames: resolveNames,
        skippedDuplicateOrgUIDs: skippedDuplicateOrgUIDs,
        baseChainExcluded: baseChainExcluded,
        firstName: firstName,
        secondName: secondName,
        thirdName: thirdName,
        fullName: fullName,
        phoneNumber: phoneNumber,
        nationalId: nationalId,
        profileImageUrl: profileUrl,
        nationalIdFrontUrl: frontUrl,
        nationalIdBackUrl: backUrl,
        profileImagePath: profilePath,
        nationalIdFrontPath: frontPath,
        nationalIdBackPath: backPath,
        receiptImagePath: receiptPath,
        paymentMethod: paymentMethod,
        receiptCode: receiptCode,
        receiptImageUrl: receiptUrl,
        subscriptionCycle: cycleCode,
        cycleStartDate: cycleStartDate,
        cycleEndDate: cycleEndDate,
        fee: calculatedFee,
        remainingMonths: calculatedRemainingMonths,
        status: SubscriptionRequestStatus.pending,
        createdAt: DateTime.now(),
        paymentStatus: paymentStatus,
      );

      // 6+7. Write the pending request and the pending delegate placeholder
      // in one batch so stampDelegateSource sees delegate_requests/{uid}
      // (pending + supervisorUid → rule 2 app) on the first delegate write.
      // TAS-487: the placeholder goes only into chains the company is
      // already in (chainCheck.companyIn); the nested create rule needs the
      // company record. Chains it is not in get none: approval registers the
      // company there and creates the delegate doc (tech support: pending
      // placeholder while the request is still pending → rule 2; super admin:
      // created with the request approved in the same batch → rule 1, app).
      final city = _extractCityFromNationalId(cleanNationalId);
      final birthDate = _extractBirthDateFromNationalId(cleanNationalId);
      final gender = _extractGenderFromNationalId(cleanNationalId);
      String? existingPid;
      try {
        // TAS-75: company-scoped so the rules can prove the list (an
        // unscoped one was denied and silently returned nothing). Other
        // companies are covered by checkDelegateDuplicate above.
        final existingByNat = await _firestore
            .collectionGroup('delegates')
            .where('companyUID', isEqualTo: companyUID)
            .where('nationalId', isEqualTo: cleanNationalId)
            .limit(1)
            .get();
        if (existingByNat.docs.isNotEmpty) {
          existingPid =
              existingByNat.docs.first.data()['delegatePublicId'] as String?;
        }
      } catch (_) {}

      Map<String, dynamic> pendingDelegateDataFor(
        String orgId,
        String orgName,
      ) => <String, dynamic>{
        'uid': requestId,
        if (existingPid != null && existingPid.trim().isNotEmpty)
          'delegatePublicId': existingPid.trim(),
        'firstName': firstName,
        'secondName': secondName,
        'thirdName': thirdName,
        'fullName': fullName,
        'phoneNumber': phoneNumber,
        'nationalId': nationalId,
        'nationalityID': nationalId,
        if (city.isNotEmpty) 'city': city,
        if (birthDate != null) 'birthDate': Timestamp.fromDate(birthDate),
        if (gender != null && gender.isNotEmpty) 'gender': gender,
        'organizationUID': orgId,
        'organizationName': orgName,
        'companyUID': companyUID,
        'companyName': companyName,
        'profileImageUrl': profileUrl,
        'nationalIdFrontUrl': frontUrl,
        'nationalIdBackUrl': backUrl,
        'profileImagePath': profilePath,
        'nationalIdFrontPath': frontPath,
        'nationalIdBackPath': backPath,
        if (receiptPath.isNotEmpty) 'receiptImagePath': receiptPath,
        'documents': [
          {
            'documentKey': 'personalPhoto',
            'documentStatus': 'pending',
            'documentURL': profileUrl,
            'documentPath': profilePath,
            'uploadedAt': DateTime.now().toIso8601String(),
          },
          {
            'documentKey': 'nationalityId',
            'documentStatus': 'pending',
            'documentURL': frontUrl,
            'secondaryURL': backUrl,
            'documentPath': frontPath,
            'secondaryPath': backPath,
            'uploadedAt': DateTime.now().toIso8601String(),
          },
          if (receiptPath.isNotEmpty)
            {
              'documentKey': 'paymentReceipt',
              'documentStatus': 'pending',
              'documentURL': receiptUrl ?? '',
              'documentPath': receiptPath,
              'receiptCode': receiptCode,
              'uploadedAt': DateTime.now().toIso8601String(),
            },
        ],
        'status': 'pending',
        'position': 'Promoter',
        'role': 'delegate',
        'registeredVia': 'mobile_app',
        if (baseChainExcluded) 'baseChainExcluded': true,
        'originOrganizationUID': organizationUID,
        'originOrganizationName': organizationName,
        if (resolveNames.length > 1) 'allOrganizationNames': resolveNames,
        'isDeductedFromCompany':
            paymentMethod == SubscriptionPaymentMethod.companyDeduction,
        'receiptCode': receiptCode,
        'subscriptionCycle': cycleCode,
        'subscription': {
          'periodCode': cycleCode,
          'periodStart': SubscriptionCycleHelper.periodStartDay(now),
          'periodEnd': SubscriptionCycleHelper.periodEndDay(now),
          'amountDue': calculatedFee,
          'paymentStatus': paymentStatus.wire,
          'registrationRequestId': requestId,
        },
        'createdAt': FieldValue.serverTimestamp(),
      };

      final receiptRef =
          (paymentMethod == SubscriptionPaymentMethod.branchReceipt &&
              receiptCode != null &&
              receiptCode.trim().isNotEmpty)
          ? _firestore.collection('used_receipt_codes').doc(receiptCode.trim())
          : null;
      final receiptData = receiptRef == null
          ? null
          : <String, dynamic>{
              'receiptCode': receiptCode!.trim(),
              'requestId': requestId,
              'supervisorUid': supervisorUid,
              'supervisorName': supervisorName,
              'companyUID': companyUID,
              'companyName': companyName,
              'organizationUID': organizationUID,
              'organizationName': organizationName,
              'status': 'reserved',
              'createdAt': FieldValue.serverTimestamp(),
            };

      try {
        final submitBatch = _firestore.batch();
        submitBatch.set(docRef, request.toMap());
        if (receiptRef != null && receiptData != null) {
          submitBatch.set(receiptRef, receiptData);
        }
        for (var i = 0; i < resolveOrgs.length; i++) {
          final orgId = resolveOrgs[i];
          if (!chainCheck.companyIn.contains(orgId)) continue;
          final orgName = resolveNames[i];
          final pendingRef = _firestore
              .collection('organizations')
              .doc(orgId)
              .collection('companies')
              .doc(companyUID)
              .collection('delegates')
              .doc(requestId);
          submitBatch.set(pendingRef, pendingDelegateDataFor(orgId, orgName));
        }
        await submitBatch.commit();
      } catch (e) {
        // TAS-921: the rules refuse a set on a code someone else holds, so a
        // code taken between the check and the commit fails the whole batch.
        if (receiptRef != null) {
          try {
            final taken = await receiptRef.get();
            if (taken.exists) return const Left(receiptCodeUsedFailure);
          } catch (_) {
            // Fall through to the batch's own message.
          }
        }
        // TAS-509: the batch (request + receipt code + placeholders) fails
        // as a whole, so the message names no chain.
        return Left(submitBatchFailure(e, submitRequestBatchErrorMessage(e)));
      }

      // 8. Notify Technical Support and Super Admins ONLY (Restricted Targeting)
      final notifTitle = 'طلب إضافة مندوب جديد';
      final notifBody =
          'قام المشرف $supervisorName ($companyName) بطلب تسجيل المندوب $fullName للمنظمات ${resolveNames.join("، ")}';

      try {
        final callable = _functions.httpsCallable(
          CloudCallableNames.listGlobalNotifyStaff,
        );
        final notifyResult = await callable.call<Map<String, dynamic>>({});
        final staffRows = parseListGlobalNotifyStaffUsers(
          notifyResult.data['users'],
        );

        final batch = _firestore.batch();

        // 1. Direct notifications to individual Super Admin and Tech Support users
        for (final data in staffRows) {
          final uid = (data['uid'] ?? '').toString();
          if (uid.isEmpty) continue;
          final phone = (data['phoneNumber'] ?? data['phone'])?.toString();
          final ref = _firestore.collection('notifications').doc();
          batch.set(ref, {
            'delegateUid': uid,
            if (phone != null && phone.isNotEmpty) 'phoneNumber': phone,
            'title': notifTitle,
            'body': notifBody,
            'type': 'delegate_subscription_request',
            'requestId': requestId,
            'senderName': supervisorName,
            'senderRole': 'supervisor',
            'createdBy': supervisorUid,
            'companyUID': companyUID,
            'organizationUID': organizationUID,
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
            'targetRoles': ['superAdmin', 'technicalSupport'],
          });
        }

        // 2. Role-based fallback notifications for session logins (e.g. super-admin-login)
        for (final roleKey in _requestAlertRoleKeys) {
          final ref = _firestore.collection('notifications').doc();
          batch.set(ref, {
            'delegateUid': roleKey,
            'title': notifTitle,
            'body': notifBody,
            'type': 'delegate_subscription_request',
            'requestId': requestId,
            'senderName': supervisorName,
            'senderRole': 'supervisor',
            'createdBy': supervisorUid,
            'companyUID': companyUID,
            'organizationUID': organizationUID,
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
            'targetRoles': ['superAdmin', 'technicalSupport'],
          });
        }

        await batch.commit();
      } catch (e) {
        // Fallback: write role-targeted notifications. Never fail the
        // already-committed request (form reset depends on Right).
        try {
          for (final roleKey in _requestAlertRoleKeys) {
            await _firestore.collection('notifications').add({
              'delegateUid': roleKey,
              'title': notifTitle,
              'body': notifBody,
              'type': 'delegate_subscription_request',
              'requestId': requestId,
              'senderName': supervisorName,
              'senderRole': 'supervisor',
              'createdBy': supervisorUid,
              'companyUID': companyUID,
              'organizationUID': organizationUID,
              'createdAt': FieldValue.serverTimestamp(),
              'isRead': false,
              'targetRoles': ['superAdmin', 'technicalSupport'],
            });
          }
        } catch (_) {}
      }

      return Right(requestId);
    } catch (e, st) {
      // TAS-917: never the raw exception text (it can hold paths).
      return Left(unexpectedSubmitFailure(e, st));
    }
  }

  @override
  Future<Either<Failure, Delegate>> loadCompanyDelegate({
    required String companyUID,
    required String organizationUID,
    required String uid,
  }) async {
    try {
      final col = _firestore
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .doc(companyUID)
          .collection('delegates');
      var snap = await col.doc(uid).get();
      if (!snap.exists) {
        final q = await col.where('uid', isEqualTo: uid).limit(1).get();
        if (q.docs.isNotEmpty) snap = q.docs.first;
      }
      if (!snap.exists) {
        return const Left(
          ServerFailure(
            'تعذر العثور على المندوب المسجل. لن يتم إنشاء هوية جديدة.',
          ),
        );
      }
      final data = snap.data() ?? <String, dynamic>{};
      if ((data['companyUID'] ?? companyUID).toString().trim() !=
          companyUID.trim()) {
        return const Left(
          ServerFailure(
            'لا يمكن ربط مندوب من شركة أخرى. الاشتراك واحد داخل الشركة نفسها.',
          ),
        );
      }
      return Right(
        DelegateModel.fromJson({
          ...data,
          'uid': data['uid'] ?? snap.id,
        }, (data['uid'] ?? snap.id).toString()),
      );
    } catch (e) {
      return Left(
        ServerFailure('تعذر التحقق من المندوب المسجل. أعد المحاولة.'),
      );
    }
  }

  Future<Either<Failure, String>> submitDeleteDelegateRequest({
    required String supervisorUid,
    required String supervisorName,
    required String supervisorPhone,
    required Delegate delegate,
    required String reason,
  }) async {
    try {
      final now = DateTime.now();

      // 1. Check if a pending delete request already exists for this delegate
      final existingPending = await _firestore
          .collection('delegate_requests')
          .where('companyUID', isEqualTo: delegate.companyUID)
          .where('existingDelegateUid', isEqualTo: delegate.uid)
          .where('requestType', isEqualTo: 'delete_delegate')
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      if (existingPending.docs.isNotEmpty) {
        return Left(
          ServerFailure(
            'يوجد طلب حذف معلق بالفعل لهذا المندوب وبانتظار موافقة الإدارة العليا.',
          ),
        );
      }

      // 2. Create the delete request document in delegate_requests
      final docRef = _firestore.collection('delegate_requests').doc();
      final requestId = docRef.id;

      final requestData = {
        'id': requestId,
        'supervisorUid': supervisorUid,
        'supervisorName': supervisorName,
        'supervisorPhone': supervisorPhone,
        'companyUID': delegate.companyUID,
        'companyName': delegate.companyName,
        'organizationUID': delegate.organizationUID,
        'organizationName': delegate.organizationName,
        'firstName': delegate.firstName,
        'secondName': delegate.middleName,
        'thirdName': delegate.lastName,
        'fullName': delegate.fullName,
        'phoneNumber': delegate.phoneNumber,
        'nationalId': delegate.nationalityID,
        'profileImageUrl': existingDelegateDocumentRefs(delegate).profileUrl,
        if (existingDelegateDocumentRefs(delegate).profilePath.isNotEmpty)
          'profileImagePath': existingDelegateDocumentRefs(
            delegate,
          ).profilePath,
        'nationalIdFrontUrl': '',
        'nationalIdBackUrl': '',
        'paymentMethod': 'free_promotion',
        'subscriptionCycle': '',
        'cycleStartDate': now.toIso8601String(),
        'cycleEndDate': now.toIso8601String(),
        'fee': 0.0,
        'remainingMonths': 0,
        'status': 'pending',
        'requestType': 'delete_delegate',
        'existingDelegateUid': delegate.uid,
        'currentOrganizationName': delegate.organizationName,
        'rejectionReason': reason.trim(),
        'createdAt': now.toIso8601String(),
      };

      await docRef.set(requestData);

      // 3. Send notifications to Super Admin & Tech Support
      final notifTitle = 'طلب حذف مندوب جديد';
      final notifBody =
          'طلب المشرف $supervisorName حذف المندوب ${delegate.fullName} (${delegate.companyName})${reason.trim().isNotEmpty ? " - السبب: ${reason.trim()}" : ""}';

      // The request is already saved: a refused alert must not report it as
      // failed (the supervisor would send it again and be refused).
      try {
        final alerts = _firestore.batch();
        for (final roleKey in _requestAlertRoleKeys) {
          alerts.set(_firestore.collection('notifications').doc(), {
            'delegateUid': roleKey,
            'title': notifTitle,
            'body': notifBody,
            'type': 'delegate_delete_request',
            'requestId': requestId,
            // TAS-51: sender and own company so the rules accept the alert.
            'createdBy': supervisorUid,
            'companyUID': delegate.companyUID,
            'organizationUID': delegate.organizationUID,
            'senderName': supervisorName,
            'senderRole': 'supervisor',
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
            'targetRoles': ['superAdmin', 'technicalSupport'],
          });
        }
        await alerts.commit();
      } catch (e) {
        debugPrint('TAS-1145 delete request alert not written: $e');
      }

      return Right(requestId);
    } catch (e, st) {
      // Never the raw exception text (TAS-917).
      return Left(unexpectedSubmitFailure(e, st));
    }
  }

  @override
  Future<Either<Failure, bool>> isReceiptCodeUsed(
    String receiptCode, {
    required String companyUID,
  }) async {
    try {
      // TAS-921: any code, in the one registry shared with the web. A failed
      // read is a failure, never "not used".
      final cleanCode = normalizeReceiptCode(receiptCode);
      if (cleanCode == null) {
        return const Right(false);
      }

      // 1. Check used_receipt_codes collection (O(1) doc get)
      try {
        final usedDoc = await _firestore
            .collection('used_receipt_codes')
            .doc(cleanCode)
            .get();
        // Any entry is used: the rules refuse taking over an existing code
        // whatever its status.
        if (usedDoc.exists) {
          return const Right(true);
        }
      } on FirebaseException catch (e) {
        return Left(
          ServerFailure('$kReceiptCodeCheckFailedMessage (${e.code})'),
        );
      }

      // 2. Check delegate_requests where receiptCode == cleanCode and status != 'rejected'
      try {
        for (final companyField in ['companyUID', 'companyId']) {
          if (companyUID.isEmpty) break;
          final reqSnap = await _firestore
              .collection('delegate_requests')
              .where(companyField, isEqualTo: companyUID)
              .where('receiptCode', isEqualTo: cleanCode)
              .get();
          for (final doc in reqSnap.docs) {
            final status = doc.data()['status'] as String?;
            if (status != 'rejected') {
              return const Right(true);
            }
          }
        }
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') {
          return Left(
            ServerFailure('تعذر التحقق من كود الإيصال: ${e.message ?? e.code}'),
          );
        }
      }

      // 3. Check collectionGroup('delegates') where receiptCode == cleanCode
      try {
        Query<Map<String, dynamic>> delQuery = _firestore
            .collectionGroup('delegates')
            .where('receiptCode', isEqualTo: cleanCode);
        if (companyUID.isNotEmpty) {
          delQuery = delQuery.where('companyUID', isEqualTo: companyUID);
        }
        final delSnap = await delQuery.limit(1).get();
        if (delSnap.docs.isNotEmpty) {
          return const Right(true);
        }
      } on FirebaseException catch (e) {
        return Left(
          ServerFailure('تعذر التحقق من كود الإيصال: ${e.message ?? e.code}'),
        );
      }

      return const Right(false);
    } catch (e) {
      return Left(ServerFailure('تعذر التحقق من كود الإيصال: $e'));
    }
  }

  @override
  Stream<List<DelegateSubscriptionRequest>> getSubscriptionRequestsStream({
    SubscriptionRequestStatus? statusFilter,
    String? organizationUID,
    String? companyUID,
    int? limit,
  }) {
    Query query = _firestore.collection('delegate_requests');

    if (statusFilter != null) {
      query = query.where('status', isEqualTo: statusFilter.name);
    }
    if (organizationUID != null && organizationUID.isNotEmpty) {
      query = query.where('organizationUID', isEqualTo: organizationUID);
    }
    if (companyUID != null && companyUID.isNotEmpty) {
      query = query.where('companyUID', isEqualTo: companyUID);
    }
    if (limit != null && limit > 0) {
      // TAS-260: no orderBy, so no composite index; the caller only counts.
      query = query.limit(limit);
    }

    final tenantCompany = companyUID?.trim() ?? '';
    final org = organizationUID?.trim() ?? '';
    if (org.isNotEmpty && tenantCompany.isEmpty) {
      // TAS-254: requests on the base (free) chain come from every company and
      // only super admins / tech support review them. The rules deny that
      // chain's org admin the chain query, so it is not run for that chain.
      // TAS-666: plus the delete requests this chain reviews
      // (deleteApproverOrgUids, written by the server). TAS-858: the base
      // chain is in that list when it holds the delegate, so its admin gets
      // those delete requests only. No orderBy, so no composite index.
      Query deletes = _firestore
          .collection('delegate_requests')
          .where('deleteApproverOrgUids', arrayContains: org);
      if (statusFilter != null) {
        deletes = deletes.where('status', isEqualTo: statusFilter.name);
      }
      if (limit != null && limit > 0) deletes = deletes.limit(limit);
      return Stream.fromFuture(_isBaseChainOrg(org)).asyncExpand(
        (isBase) => isBase == true
            ? _requestsFromQuery(deletes, tenantCompany)
            : mergeRequestStreams(
                _requestsFromQuery(query, tenantCompany),
                _requestsFromQuery(deletes, tenantCompany),
                // TAS-867: config/subscriptions could not be read, so this
                // may be the base chain, whose chain query the rules deny.
                // A denied chain query then counts as empty and the delete
                // requests still show, instead of an error screen.
                tolerateMainDenied: isBase == null,
              ),
      );
    }
    return _requestsFromQuery(query, tenantCompany);
  }

  /// TAS-867: null when config/subscriptions could not be read (unknown).
  Future<bool?> _isBaseChainOrg(String org) async {
    try {
      final cfg = await _firestore.doc('config/subscriptions').get();
      final raw = cfg.data()?['freeChainOrgUids'];
      return raw is List && raw.map((e) => e.toString().trim()).contains(org);
    } catch (e) {
      debugPrint('TAS-867 config/subscriptions read failed: $e');
      return null;
    }
  }

  Stream<List<DelegateSubscriptionRequest>> _requestsFromQuery(
    Query query,
    String tenantCompany,
  ) {
    return query.snapshots().map((snapshot) {
      var list = snapshot.docs.map((doc) {
        return DelegateSubscriptionRequest.fromMap(
          doc.data() as Map<String, dynamic>,
          doc.id,
        );
      }).toList();

      if (tenantCompany.isNotEmpty) {
        list = list.where((r) {
          final co = r.companyUID.trim();
          return co.isEmpty || co == tenantCompany;
        }).toList();
      }

      // Sort client-side by createdAt descending (newest first)
      // to avoid requiring composite indexes in Firestore
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// TAS-711: calls approveCompanyDeductionRequest (super admin only).
  Future<Either<Failure, void>> approveCompanyDeduction(
    String requestId,
  ) async {
    try {
      await _functions
          .httpsCallable(CloudCallableNames.approveCompanyDeductionRequest)
          .call({'requestId': requestId});
      return const Right(null);
    } on FirebaseFunctionsException catch (e) {
      final message = (e.message ?? '').trim();
      return Left(
        message.isNotEmpty
            ? SubscriptionDecisionFailure(
                message,
                SubscriptionDecisionReason.serverMessage,
              )
            : const SubscriptionDecisionFailure(
                'تعذر اعتماد طلب الخصم من الشركة.',
                SubscriptionDecisionReason.companyDeductionFailed,
              ),
      );
    } catch (e) {
      debugPrint('approveCompanyDeduction failed: $e');
      return const Left(
        SubscriptionDecisionFailure(
          'تعذر اعتماد طلب الخصم من الشركة.',
          SubscriptionDecisionReason.companyDeductionFailed,
        ),
      );
    }
  }

  @override
  Future<Either<Failure, void>> approveSubscriptionRequest({
    required DelegateSubscriptionRequest request,
    required String reviewerUid,
    required String reviewerName,
    String? reviewerRole,
  }) async {
    // TAS-711: «يخصم من الشركة» is approved by the server only (super
    // admin): it computes the amount, marks the request paid, activates or
    // renews the delegates and adds them to the company's balance. The
    // rules refuse a client approval of an unpaid company_deduction request.
    if (request.paymentMethod == SubscriptionPaymentMethod.companyDeduction &&
        !request.isPaymentSettled &&
        (request.isRenewalRequest || request.isNewDelegateRequest)) {
      return approveCompanyDeduction(request.id);
    }
    // TAS-666: a delete request is decided on the server for every role (super
    // admin, technical support, the delegate's chain admin): it checks the
    // delegate is in the request's company, deletes every copy, users/{uid}
    // and the tracking, and alerts the supervisor.
    if (request.requestType == 'delete_delegate') {
      return _decideDeleteRequest(
        request,
        approve: true,
        reviewerName: reviewerName,
      );
    }
    // TAS-1022 (Grok note 2): national-id updates and document re-uploads
    // carry existingDelegateUid and are decided on their own paths; this
    // activation path must never run for them, even if a page calls it.
    if (request.isNationalIdUpdateRequest ||
        request.requestType == kRequestTypeDocReupload) {
      return const Left(
        SubscriptionDecisionFailure(
          'نوع الطلب لا يُعتمد بهذه الطريقة.',
          SubscriptionDecisionReason.serverMessage,
        ),
      );
    }
    try {
      final now = DateTime.now();

      // Renewals are approved by the server when Paymob confirms payment.
      if (request.isRenewalRequest) {
        return const Left(
          SubscriptionDecisionFailure(
            'طلبات التجديد تُعتمد تلقائياً بعد تأكيد الدفع الإلكتروني (Paymob)، ولا تحتاج اعتماداً يدوياً.',
            SubscriptionDecisionReason.renewalAutoApproved,
          ),
        );
      }
      // From 2027 a new delegate can be activated only after a verified payment.
      if (request.isNewDelegateRequest && !request.isPaymentSettled) {
        return const Left(
          SubscriptionDecisionFailure(
            'لا يمكن اعتماد المندوب قبل تأكيد دفع الاشتراك إلكترونياً (Paymob).',
            SubscriptionDecisionReason.paymentNotSettled,
          ),
        );
      }

      // MED-2 (relaxed 2026-11-17 by product decision): any company may
      // request any chain, and approval registers the company in it.
      // A server stamp 'failed' (chain missing / hidden) blocks approval.
      // A missing stamp (function not deployed) or the old
      // 'org_not_in_company' failure falls back to the client re-check.
      if (request.isNewDelegateRequest || request.isAddOrganizationRequest) {
        final live = await _firestore
            .collection('delegate_requests')
            .doc(request.id)
            .get();
        final blocked = approvalStampBlocks(live.data());
        if (blocked) {
          return const Left(
            SubscriptionDecisionFailure(
              kRequestChainUnavailableMessage,
              SubscriptionDecisionReason.chainUnavailable,
            ),
          );
        }
        final badOrg = await firstInvalidRequestChain(
          firestore: _firestore,
          companyUID: request.companyUID,
          orgIds: request.resolvedOrganizationUIDs,
        );
        if (badOrg != null) {
          return const Left(
            SubscriptionDecisionFailure(
              kRequestChainUnavailableMessage,
              SubscriptionDecisionReason.chainUnavailable,
            ),
          );
        }
      }

      // 1. Request status. For new_delegate / add_organization the approval is
      // written in the same WriteBatch as the delegate activation (r4 F2):
      // either both land or the request stays pending.
      final requestRef = _firestore
          .collection('delegate_requests')
          .doc(request.id);
      final requestApproval = <String, dynamic>{
        'status': 'approved',
        'reviewedBy': reviewerName,
        'reviewedAt': now.toIso8601String(),
      };

      // TAS-1022: the same delegate id the server binds the request to
      // (boundDelegateId in approve_delegate_documents_logic.ts):
      // existingDelegateUid for add_organization only, the request id for
      // any other type, so the super-admin batch and the tech-support
      // placeholders + callable all land on one doc.
      final bound = boundDelegateIdOf(
        requestId: request.id,
        requestType: request.requestType,
        existingDelegateUid: request.existingDelegateUid,
      );
      final targetDelegateUid = bound.isNotEmpty ? bound : request.id;

      // TAS-1007: a receipt code held by another request or delegate stops
      // the approval before anything is written, as the web functions do
      // (`already-exists`, same message). A code with no entry yet is
      // reserved for this request here, before the batch, so two approvals
      // of the same code cannot both go through.
      final approvedCode = normalizeReceiptCode(request.receiptCode);
      if (approvedCode != null) {
        final Map<String, dynamic>? holder;
        try {
          holder = await _reserveReceiptCodeForApproval(approvedCode, request);
        } catch (e, st) {
          debugPrint(
            'approve: used_receipt_codes $approvedCode check failed: $e',
          );
          unawaited(
            CrashlyticsService.recordError(
              e,
              st,
              reason:
                  'TAS-1007 approve: receipt code $approvedCode of request ${request.id} could not be checked',
            ),
          );
          return const Left(
            SubscriptionDecisionFailure(
              kReceiptCodeCheckFailedMessage,
              SubscriptionDecisionReason.receiptCheckFailed,
            ),
          );
        }
        if (receiptCodeTakenByOther(
          holder,
          requestId: request.id,
          delegateUid: targetDelegateUid,
        )) {
          _recordReceiptCodeTaken(approvedCode, request.id, holder);
          return const Left(
            SubscriptionDecisionFailure(
              kReceiptCodeUsedMessage,
              SubscriptionDecisionReason.receiptCodeTaken,
            ),
          );
        }
      }

      // N-9: add_organization must use the live national ID, not a stale
      // copy left on the request after a later NID approval.
      final nationalId = request.isAddOrganizationRequest
          ? await _currentNationalIdForDelegate(
              targetDelegateUid,
              fallback: request.nationalId,
              excludeOrgUids: request.resolvedOrganizationUIDs.toSet(),
              companyUID: request.companyUID,
            )
          : request.nationalId;
      if (request.isAddOrganizationRequest && nationalId.trim().isNotEmpty) {
        requestApproval['nationalId'] = nationalId;
        requestApproval['nationalityID'] = nationalId;
      }

      final delegatePublicId = await _resolveOrAllocateDelegatePublicId(
        delegateUid: targetDelegateUid,
        nationalId: nationalId,
      );

      final city = _extractCityFromNationalId(nationalId);
      final birthDate = _extractBirthDateFromNationalId(nationalId);
      final gender = _extractGenderFromNationalId(nationalId);

      Map<String, dynamic>? inheritedSubscription;
      if (request.isAddOrganizationRequest) {
        final source = await _activeSameCompanyDelegateData(
          uid: targetDelegateUid,
          companyUID: request.companyUID,
        );
        if (source == null) {
          return const Left(
            SubscriptionDecisionFailure(
              'لا يمكن اعتماد ربط سلسلة إضافية إلا لمندوب له اشتراك نشط في الشركة. '
              'التغطية واحدة: جدّد الاشتراك مرة واحدة ثم أضف السلسلة بدون رسوم.',
              SubscriptionDecisionReason.addOrgNeedsSubscription,
            ),
          );
        }
        final sub = source['subscription'];
        if (sub is Map) {
          inheritedSubscription = Map<String, dynamic>.from(sub);
        }
      }

      // 2. Update delegate record to active in company branch
      final delegateData = {
        'uid': targetDelegateUid,
        if (delegatePublicId.isNotEmpty) 'delegatePublicId': delegatePublicId,
        'firstName': request.firstName,
        'secondName': request.secondName,
        'thirdName': request.thirdName,
        'fullName': request.fullName,
        'phoneNumber': request.phoneNumber,
        'nationalId': nationalId,
        'nationalityID': nationalId,
        if (city.isNotEmpty) 'city': city,
        if (birthDate != null) 'birthDate': Timestamp.fromDate(birthDate),
        if (gender != null && gender.isNotEmpty) 'gender': gender,
        'organizationUID': request.organizationUID,
        'organizationName': request.organizationName,
        'companyUID': request.companyUID,
        'companyName': request.companyName,
        'profileImageUrl': request.profileImageUrl,
        'nationalIdFrontUrl': request.nationalIdFrontUrl,
        'nationalIdBackUrl': request.nationalIdBackUrl,
        ...requestPathFields(request),
        'documents': approvedDocumentsFromRequest(request, now),
        'status': 'active',
        'position': 'Promoter',
        'role': 'delegate',
        if (request.baseChainExcluded) 'baseChainExcluded': true,
        'isDeductedFromCompany':
            request.paymentMethod == SubscriptionPaymentMethod.companyDeduction,
        'receiptCode': request.receiptCode,
        // add_organization copies the existing subscription mirror (one per
        // delegate, no per-chain fee). new_delegate writes a fresh mirror.
        if (!request.isAddOrganizationRequest)
          'subscription': {
            'periodCode': request.subscriptionCycle,
            'periodStart': SubscriptionCycleHelper.periodStartDay(
              request.cycleStartDate,
            ),
            'periodEnd': SubscriptionCycleHelper.periodEndDay(
              request.cycleStartDate,
            ),
            'amountDue': request.fee,
            // Mirror only; the server decides coverage from delegate_requests.
            'paymentStatus': request.paymentStatus.wire,
            'paymentMethod': request.paymentMethod.name,
            'registrationRequestId': request.id,
            'renewalRequestId': null,
            'approvedBy': reviewerName,
            'approvedAt': now.toIso8601String(),
          },
        if (request.isAddOrganizationRequest && inheritedSubscription != null)
          'subscription': inheritedSubscription,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // 2c. Provision delegate record to active in company branch (target organization)
      final orgUidsEarly = request.resolvedOrganizationUIDs;
      final allKnownOrgs = <String>{
        request.organizationName.trim(),
        if (request.currentOrganizationName != null &&
            request.currentOrganizationName!.trim().isNotEmpty)
          request.currentOrganizationName!.trim(),
        for (final id in orgUidsEarly) request.nameForOrganization(id).trim(),
      }.where((s) => s.isNotEmpty).toList();

      final originOrgName =
          (request.currentOrganizationName != null &&
              request.currentOrganizationName!.trim().isNotEmpty)
          ? request.currentOrganizationName!.trim()
          : request.organizationName.trim();

      final smartPosition = formatSmartPosition(
        allOrgs: allKnownOrgs,
        currentOrgName: request.organizationName,
        originOrgName: originOrgName,
      );

      final isExternal =
          originOrgName.toLowerCase() != request.organizationName.toLowerCase();

      final targetDelegateData = Map<String, dynamic>.from(delegateData);
      targetDelegateData['position'] = smartPosition;
      targetDelegateData['originOrganizationName'] = originOrgName;
      targetDelegateData['isExternal'] = isExternal;
      targetDelegateData['registeredVia'] = 'mobile_app';
      if (allKnownOrgs.length > 1) {
        targetDelegateData['allOrganizationNames'] = allKnownOrgs;
      }

      targetDelegateData['approvedRequestId'] = request.id;

      final orgUids = request.resolvedOrganizationUIDs;
      final orgNames = [
        for (final id in orgUids) request.nameForOrganization(id),
      ];
      if (allKnownOrgs.length > 1) {
        targetDelegateData['allOrganizationNames'] = allKnownOrgs;
      }

      // Supervisor's own organization (2d for add_organization, 2e copy for
      // new_delegate). Read before the batch. Skip the copy when that org
      // is already in organizationUIDs, and for a baseChainExcluded request
      // (TAS-1189): that org is the base chain then.
      String? supOrg;
      String supOrgName = '';
      try {
        final supDoc = await _firestore
            .collection('users')
            .doc(request.supervisorUid)
            .get();
        supOrg = supDoc.data()?['organizationUID'] as String?;
        supOrgName = (supDoc.data()?['organizationName'] as String?) ?? '';
      } catch (_) {}
      final hasSupOrg =
          supOrg != null &&
          supOrg.isNotEmpty &&
          !request.baseChainExcluded &&
          !orgUids.contains(supOrg);

      Map<String, dynamic>? supDelegateData;
      DocumentReference<Map<String, dynamic>>? supRef;
      if (request.requestType != 'add_organization' && hasSupOrg) {
        supDelegateData = Map<String, dynamic>.from(delegateData);
        supDelegateData['organizationUID'] = supOrg;
        if (supOrgName.isNotEmpty) {
          supDelegateData['organizationName'] = supOrgName;
        }
        supDelegateData['position'] = formatSmartPosition(
          allOrgs: allKnownOrgs,
          currentOrgName: supOrgName,
          originOrgName: originOrgName,
        );
        supDelegateData['originOrganizationName'] = originOrgName;
        supDelegateData['isExternal'] =
            originOrgName.toLowerCase() != supOrgName.toLowerCase();
        supDelegateData['registeredVia'] = 'mobile_app';
        if (allKnownOrgs.length > 1) {
          supDelegateData['allOrganizationNames'] = allKnownOrgs;
        }
        supDelegateData['approvedRequestId'] = request.id;
        supRef = _firestore
            .collection('organizations')
            .doc(supOrg)
            .collection('companies')
            .doc(request.companyUID)
            .collection('delegates')
            .doc(targetDelegateUid);
      }

      // 2a/2b. Register the company in every requested chain it is not in
      // yet (copying its record from another chain) and add the supervisor
      // as admin, BEFORE the batch: nested delegate creates require the
      // company record, and auditDelegateCreateOrgs deletes delegates
      // under a missing company. Idempotent, never overwrites.
      // TAS-492: technical support writes the company records only; the
      // supervisor becomes an admin on the server (approveDelegateDocuments,
      // in the approval transaction). The rules deny it `admins`.
      if (request.companyUID.trim().isNotEmpty) {
        try {
          await ensureCompanyInChains(
            firestore: _firestore,
            companyUID: request.companyUID,
            companyName: request.companyName,
            chains: {
              for (var i = 0; i < orgUids.length; i++) orgUids[i]: orgNames[i],
            },
            supervisorUid: request.supervisorUid,
            supervisorName: request.supervisorName,
            supervisorPhone: request.supervisorPhone,
            preferredTemplateOrgs: [?supOrg],
            requestId: request.id,
            addSupervisorAdmin: !isTechSupportReviewer(reviewerRole),
          );
        } on FirebaseException catch (e) {
          if (e.code == 'permission-denied') {
            return const Left(
              SubscriptionDecisionFailure(
                kRegisterCompanyInChainDeniedMessage,
                SubscriptionDecisionReason.registerCompanyDenied,
              ),
            );
          }
          rethrow;
        }
      }

      // 2c/2e. One WriteBatch (same for super-admin and technical support):
      // request -> approved, plus each delegate doc either created in full or,
      // if it already exists as 'pending', activated with a status-only write
      // (status + pending->approved document flips). Profile fields follow
      // after the commit as a plain merge.
      // No chain cap any more, so the delegate docs are written in chunks:
      // each nested create costs one exists() in the rules and a batch may
      // use about 20 such lookups. Up to [kApprovalDocsPerBatch] docs keep
      // the old single atomic batch (every request up to 10 chains + the
      // supervisor copy). Larger requests write the delegate docs first and
      // the request approval in the LAST batch, so the request only turns
      // approved when every doc landed; a retry is idempotent (existing docs
      // are merged / status-flipped, not duplicated).
      final followUps =
          <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
      final pendingWrites = <void Function(WriteBatch)>[];
      final activations =
          <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[];

      for (var i = 0; i < orgUids.length; i++) {
        final orgId = orgUids[i];
        final orgName = orgNames[i];
        final data = Map<String, dynamic>.from(targetDelegateData);
        data['organizationUID'] = orgId;
        data['organizationName'] = orgName;
        data['position'] = formatSmartPosition(
          allOrgs: allKnownOrgs,
          currentOrgName: orgName,
          originOrgName: originOrgName,
        );
        data['isExternal'] =
            originOrgName.toLowerCase() != orgName.toLowerCase();
        if (allKnownOrgs.length > 1) {
          data['allOrganizationNames'] = allKnownOrgs;
        }
        final ref = _firestore
            .collection('organizations')
            .doc(orgId)
            .collection('companies')
            .doc(request.companyUID)
            .collection('delegates')
            .doc(targetDelegateUid);
        activations.add((ref, data));
      }
      if (supRef != null && supDelegateData != null) {
        activations.add((supRef, supDelegateData));
      }
      // Read every target doc in parallel (was one after another).
      final snaps = await Future.wait(activations.map((a) => a.$1.get()));
      for (var i = 0; i < activations.length; i++) {
        final (ref, fullData) = activations[i];
        final snap = snaps[i];
        if (!snap.exists) {
          pendingWrites.add((b) => b.set(ref, newDelegateDocData(fullData)));
          continue;
        }
        final existing = snap.data() ?? const <String, dynamic>{};
        if (existing['status'] == 'pending') {
          final flip = buildStatusOnlyActivation(
            existingDocuments: existing['documents'],
            reviewerName: reviewerName,
            reviewedAtIso: now.toIso8601String(),
            approvedRequestId: request.id,
          );
          pendingWrites.add((b) => b.update(ref, flip));
          followUps[ref] = profileMergeFields(fullData);
        } else {
          pendingWrites.add(
            (b) => b.set(ref, fullData, SetOptions(merge: true)),
          );
        }
      }
      // TAS-446: technical support ALWAYS approves in two steps, also a
      // mixed request (a doc to create, the supervisor copy):
      // 1. every missing doc is created as a 'pending' placeholder (all
      //    entries 'pending'; nestedDelegateCreateOk allows that), an
      //    existing 'pending' doc is left as it is;
      // 2. approveDelegateDocuments approves the request and activates every
      //    doc in one server transaction, writing the identity, URL and
      //    Storage path fields from the request (the placeholder is bound to
      //    nothing in the rules).
      // No client batch writes 'active' / 'approved' for technical support
      // and there is no fallback to one, so the rules can drop the tech
      // create / flip branches (TAS-448). The super-admin keeps the batch.
      final useCallable =
          isTechSupportReviewer(reviewerRole) && activations.isNotEmpty;
      if (useCallable) {
        // Cheap checks first (Grok review 2, point 5), so a request the
        // callable would refuse leaves no orphan 'pending' placeholders.
        final reqSnap = await requestRef.get();
        final blocked = techApprovalPrecheck(
          request: reqSnap.data() ?? const <String, dynamic>{},
          requestId: request.id,
          existing: [for (final s in snaps) s.exists ? s.data() : null],
          reviewerUid: reviewerUid,
        );
        if (blocked != null) {
          return Left(
            SubscriptionDecisionFailure(
              blocked,
              SubscriptionDecisionReason.serverMessage,
            ),
          );
        }
        // TAS-491 (Grok review 3): an add_organization target already
        // active by the server's autoLink only gets the request binding
        // stamped by the callable; the profile merge below must skip it
        // (it would rewrite name / subscription / position from the request
        // and can start an autoLink reconcile).
        final stampOnly = <String>{
          for (var i = 0; i < activations.length; i++)
            if (snaps[i].exists &&
                isAutoLinkedStampTarget(
                  snaps[i].data(),
                  request.id,
                  addOrganization: request.isAddOrganizationRequest,
                ))
              activations[i].$1.path,
        };
        final creates =
            <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[
              for (var i = 0; i < activations.length; i++)
                if (!snaps[i].exists)
                  (
                    activations[i].$1,
                    pendingPlaceholderData(activations[i].$2),
                  ),
            ];
        for (final (start, end) in approvalWriteChunks(creates.length)) {
          final part = creates.sublist(start, end);
          final b = _firestore.batch();
          for (final (ref, data) in part) {
            b.set(ref, data);
          }
          try {
            await b.commit();
          } on FirebaseException catch (e) {
            if (e.code != 'permission-denied') rethrow;
            // A doc created meanwhile turns the create into an update the
            // rules deny (Grok review 2, point 3). Re-read: create only what
            // is still missing, and go on if the rest is usable.
            for (final (ref, data) in part) {
              final again = await ref.get();
              if (!again.exists) {
                try {
                  await ref.set(data);
                } on FirebaseException catch (e2) {
                  if (e2.code == 'permission-denied') {
                    return const Left(
                      SubscriptionDecisionFailure(
                        approvalBatchDeniedMessage,
                        SubscriptionDecisionReason.approvalDenied,
                      ),
                    );
                  }
                  rethrow;
                }
              } else if (!techPlaceholderUsable(
                again.data(),
                request.id,
                addOrganization: request.isAddOrganizationRequest,
              )) {
                return const Left(
                  SubscriptionDecisionFailure(
                    approvalBatchDeniedMessage,
                    SubscriptionDecisionReason.approvalDenied,
                  ),
                );
              } else if (isAutoLinkedStampTarget(
                again.data(),
                request.id,
                addOrganization: request.isAddOrganizationRequest,
              )) {
                stampOnly.add(ref.path);
              }
            }
          }
        }
        try {
          await _functions
              .httpsCallable(CloudCallableNames.approveDelegateDocuments)
              .call<dynamic>({
                'requestId': request.id,
                'organizationUIDs': [
                  for (final a in activations)
                    a.$1.parent.parent!.parent.parent!.id,
                ],
                'reviewerName': reviewerName,
              });
        } on FirebaseFunctionsException catch (e) {
          return Left(
            SubscriptionDecisionFailure(
              approveDocumentsCallableMessage(e),
              SubscriptionDecisionReason.serverMessage,
            ),
          );
        }
        for (final a in activations) {
          if (stampOnly.contains(a.$1.path)) continue;
          followUps[a.$1] = callableFollowUpFields(a.$2);
        }
      }
      final chunks = useCallable
          ? const <(int, int)>[]
          : approvalWriteChunks(pendingWrites.length);
      for (var c = 0; c < chunks.length - 1; c++) {
        final b = _firestore.batch();
        for (final w in pendingWrites.sublist(chunks[c].$1, chunks[c].$2)) {
          w(b);
        }
        try {
          await b.commit();
        } on FirebaseException catch (e) {
          if (e.code == 'permission-denied') {
            return const Left(
              SubscriptionDecisionFailure(
                approvalBatchDeniedMessage,
                SubscriptionDecisionReason.approvalDenied,
              ),
            );
          }
          rethrow;
        }
      }
      final batch = _firestore.batch();
      batch.update(requestRef, requestApproval);
      if (chunks.isNotEmpty) {
        for (final w in pendingWrites.sublist(chunks.last.$1, chunks.last.$2)) {
          w(batch);
        }
      }
      try {
        if (!useCallable) await batch.commit();
      } on FirebaseException catch (e) {
        // Atomic: nothing was written, the request is still pending.
        if (e.code == 'permission-denied') {
          final requestId = request.nationalId.trim();
          final liveId = nationalId.trim();
          final staleAddOrgId =
              request.isAddOrganizationRequest &&
              requestId.isNotEmpty &&
              liveId.isNotEmpty &&
              requestId != liveId;
          return Left(
            staleAddOrgId
                ? const SubscriptionDecisionFailure(
                    addOrgStaleIdDeniedMessage,
                    SubscriptionDecisionReason.addOrgStaleId,
                  )
                : const SubscriptionDecisionFailure(
                    approvalBatchDeniedMessage,
                    SubscriptionDecisionReason.approvalDenied,
                  ),
          );
        }
        rethrow;
      }

      // 2d. If add_organization: ensure original organization document maintains its own organizationUID/Name and updates allOrganizationNames
      if (request.requestType == 'add_organization' && hasSupOrg) {
        try {
          final origSmartPos = formatSmartPosition(
            allOrgs: allKnownOrgs,
            currentOrgName: supOrgName.isNotEmpty
                ? supOrgName
                : request.currentOrganizationName,
            originOrgName: originOrgName,
          );
          await _firestore
              .collection('organizations')
              .doc(supOrg)
              .collection('companies')
              .doc(request.companyUID)
              .collection('delegates')
              .doc(targetDelegateUid)
              .update({
                'position': origSmartPos,
                'allOrganizationNames': FieldValue.arrayUnion([
                  request.organizationName,
                ]),
                'updatedAt': FieldValue.serverTimestamp(),
              });
        } catch (_) {}
      }

      // 3. Profile merges (status-only activations) and the users/{uid}
      // record the delegate logs in with. These run after the batch, so a
      // failure is surfaced with a retry instead of being swallowed (the
      // request is already approved, so approving again is not possible).
      Future<void> criticalFollowUps() async {
        for (final e in followUps.entries) {
          await e.key.set(e.value, SetOptions(merge: true));
        }
        await _firestore.collection('users').doc(targetDelegateUid).set({
          'uid': targetDelegateUid,
          if (delegatePublicId.isNotEmpty) 'delegatePublicId': delegatePublicId,
          'fullName': request.fullName,
          'phoneNumber': request.phoneNumber,
          'phone': request.phoneNumber,
          'role': 'delegate',
          'organizationUID': request.organizationUID,
          'companyUID': request.companyUID,
          'organizationNames': FieldValue.arrayUnion(allKnownOrgs),
          // add_organization must not unsuspend a login: coverage is one
          // subscription, and we only approve when a chain is already active.
          if (!request.isAddOrganizationRequest) 'status': 'active',
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      Failure? followUpFailure;
      try {
        await criticalFollowUps();
      } catch (e) {
        debugPrint('approveSubscriptionRequest follow-up failed: $e');
        followUpFailure = ApprovalFollowUpFailure(
          'تم اعتماد الطلب وتفعيل المندوب، لكن تعذّر إكمال بيانات حسابه. اضغط "إعادة المحاولة".',
          retry: () async {
            try {
              await criticalFollowUps();
              return const Right(null);
            } catch (e) {
              debugPrint(
                'approveSubscriptionRequest follow-up retry failed: $e',
              );
              return const Left(
                SubscriptionDecisionFailure(
                  'تعذّر إكمال بيانات حساب المندوب، حاول مرة أخرى.',
                  SubscriptionDecisionReason.followUpRetryFailed,
                ),
              );
            }
          },
        );
      }

      // 3a. Sync delegatePublicId to any existing delegate records across other organizations
      if (delegatePublicId.isNotEmpty) {
        try {
          final groupQuery = await _firestore
              .collectionGroup('delegates')
              .where('uid', isEqualTo: targetDelegateUid)
              .get();
          for (final doc in groupQuery.docs) {
            final existingPid = doc
                .data()['delegatePublicId']
                ?.toString()
                .trim();
            if (existingPid == null || existingPid.isEmpty) {
              await doc.reference.set({
                'delegatePublicId': delegatePublicId,
                'updatedAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true));
            }
          }
        } catch (_) {}
      }

      // 3b. Mark the receipt code approved (branch receipt).
      if (approvedCode != null) {
        await _approveReceiptCode(
          code: approvedCode,
          request: request,
          delegateUid: targetDelegateUid,
          reviewerName: reviewerName,
        );
      }

      // 4. Send notification to supervisor and delegate
      try {
        final isAddOrg = request.requestType == 'add_organization';
        final senderRole = _senderRoleForReviewer(reviewerRole);
        await _firestore.collection('notifications').add({
          'delegateUid': request.supervisorUid,
          'title': isAddOrg
              ? 'تم اعتماد إضافة المندوب للسلسلة بنجاح'
              : 'تم اعتماد المندوب بنجاح',
          'body': isAddOrg
              ? 'تمت الموافقة على إضافة المندوب ${request.fullName} إلى ${request.organizationName}، وأصبح بإمكانه التبديل إليها وتسجيل حضوره.'
              : 'تمت الموافقة على اشتراك المندوب ${request.fullName} في ${request.organizationName}، وأصبح حسابه نشطاً الآن.',
          'type': 'subscription_approved',
          'senderName': reviewerName.isNotEmpty
              ? reviewerName
              : 'الإدارة العامة',
          'senderRole': senderRole,
          'createdAt': FieldValue.serverTimestamp(),
          'isRead': false,
        });

        if (isAddOrg) {
          // Notify the delegate directly
          await _firestore.collection('notifications').add({
            'delegateUid': targetDelegateUid,
            'title': 'تمت إضافتك لسلسلة ${request.organizationName}',
            'body':
                'تمت إضافة سلسلة ${request.organizationName} إلى حسابك بنجاح! يمكنك الآن التبديل إليها وتسجيل حضورك وانصرافك.',
            'type': 'organization_added',
            'senderName': reviewerName.isNotEmpty
                ? reviewerName
                : 'الإدارة العامة',
            'senderRole': senderRole,
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
          });
        }
      } catch (e) {
        // Log non-blocking auxiliary error
      }

      if (followUpFailure != null) return Left(followUpFailure);
      return const Right(null);
    } catch (e) {
      debugPrint('approveSubscriptionRequest failed: $e');
      return const Left(
        SubscriptionDecisionFailure(
          'فشل اعتماد طلب المندوب. حاول مرة أخرى.',
          SubscriptionDecisionReason.approveFailed,
        ),
      );
    }
  }

  /// TAS-1007: logs (non-fatal) a receipt code held by someone else. Only the
  /// code and the request ids go out, never a national ID or a phone.
  void _recordReceiptCodeTaken(
    String code,
    String requestId,
    Map<String, dynamic>? holder,
  ) {
    final heldBy = holder?['requestId']?.toString() ?? '';
    final reason =
        'TAS-1007 approve: receipt code $code of request $requestId '
        'is held by request ${heldBy.isEmpty ? '(none)' : heldBy}';
    debugPrint(reason);
    unawaited(
      CrashlyticsService.recordError(
        StateError('receipt code held by another request'),
        StackTrace.current,
        reason: reason,
      ),
    );
  }

  /// TAS-1007: the registry entry of [code] before the approval. A code with
  /// no entry (a request sent before the registry reset) is created here for
  /// this request, with the same shape as the reservation at submit: the
  /// rules let a non-global reviewer create only a `reserved` entry for one
  /// request, with its company and chain. A transaction, so a code someone
  /// reserved in between is never overwritten (a set would be an update for
  /// global staff). If the create fails, the re-read decides: someone else
  /// took it (the caller refuses), or it is still missing (logged; the
  /// approval goes on, as before). A failed read throws.
  Future<Map<String, dynamic>?> _reserveReceiptCodeForApproval(
    String code,
    DelegateSubscriptionRequest request,
  ) async {
    final ref = _firestore.collection('used_receipt_codes').doc(code);
    final data = (await ref.get()).data();
    if (data != null) return data;
    Object? createError;
    StackTrace? createStack;
    try {
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (snap.exists) return;
        tx.set(ref, <String, dynamic>{
          'receiptCode': code,
          'requestId': request.id,
          'supervisorUid': request.supervisorUid,
          'supervisorName': request.supervisorName,
          'companyUID': request.companyUID,
          'companyName': request.companyName,
          'organizationUID': request.organizationUID,
          'organizationName': request.organizationName,
          'status': 'reserved',
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
    } catch (e, st) {
      createError = e;
      createStack = st;
    }
    final after = (await ref.get()).data();
    if (after == null && createError != null) {
      debugPrint(
        'approve: used_receipt_codes $code could not be registered: $createError',
      );
      unawaited(
        CrashlyticsService.recordError(
          createError,
          createStack,
          reason:
              'TAS-1007 approve: receipt code $code of request ${request.id} could not be registered',
        ),
      );
    }
    return after;
  }

  /// TAS-921 / TAS-1007: after the approval batch, this request's
  /// reservation moves to `approved` (the only change the rules allow), with
  /// the real delegate uid. The delegate's own code (approved before, e.g.
  /// from the web) is left as is; anyone else's is left and logged. A
  /// failure here never undoes the approval; it is logged.
  Future<void> _approveReceiptCode({
    required String code,
    required DelegateSubscriptionRequest request,
    required String delegateUid,
    required String reviewerName,
  }) async {
    final ref = _firestore.collection('used_receipt_codes').doc(code);
    try {
      final data = (await ref.get()).data();
      if (receiptCodeHeldBy(data, request.id)) {
        if (data!['status'] != 'approved') {
          await ref.update({
            'status': 'approved',
            'approvedAt': FieldValue.serverTimestamp(),
            'approvedBy': reviewerName,
            'delegateUID': delegateUid,
          });
        }
      } else if (receiptCodeTakenByOther(
        data,
        requestId: request.id,
        delegateUid: delegateUid,
      )) {
        _recordReceiptCodeTaken(code, request.id, data);
      } else {
        // The delegate's own code, or no entry (its create failure is logged).
        debugPrint('approve: used_receipt_codes $code left as is');
      }
    } catch (e, st) {
      debugPrint('approve: used_receipt_codes $code not marked approved: $e');
      unawaited(
        CrashlyticsService.recordError(
          e,
          st,
          reason:
              'TAS-1007 approve: receipt code $code of request ${request.id} not marked approved',
        ),
      );
    }
  }

  @override
  Future<Either<Failure, void>> rejectSubscriptionRequest({
    required DelegateSubscriptionRequest request,
    required String reason,
    required String reviewerUid,
    required String reviewerName,
  }) async {
    // TAS-666: the chain admin cannot change a request's status from the
    // client, so every delete request is rejected through the callable.
    if (request.requestType == 'delete_delegate') {
      return _decideDeleteRequest(
        request,
        approve: false,
        reason: reason,
        reviewerName: reviewerName,
      );
    }
    try {
      final now = DateTime.now();

      // 1. Update request status to rejected
      await _firestore.collection('delegate_requests').doc(request.id).update({
        'status': 'rejected',
        'rejectionReason': reason,
        'reviewedBy': reviewerName,
        'reviewedAt': now.toIso8601String(),
      });

      // 2. Update delegate doc status if exists (only for new delegate requests)
      // update(), never set(merge): a missing doc must stay missing. A merge
      // set here created the 3-field «rejected» stubs seen on prod (7 Nov).
      // (delete requests never reach here: _decideDeleteRequest above.)
      await markRejectedDelegateDocIfExists(
        firestore: _firestore,
        organizationUID: request.organizationUID,
        companyUID: request.companyUID,
        docId: request.id,
        reason: reason,
      );

      // 3. Send notification to supervisor
      const notifTitle = 'تم رفض طلب اشتراك المندوب';
      final notifBody =
          'تم رفض طلب المندوب ${request.fullName}. السبب: $reason';

      await _firestore.collection('notifications').add({
        'delegateUid': request.supervisorUid,
        'title': notifTitle,
        'body': notifBody,
        'type': 'subscription_rejected',
        'senderName': reviewerName,
        'senderRole': 'superAdmin',
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      // 4. Release used receipt code so it can be corrected or reused
      // TAS-921: only this request's own reservation is released, never a
      // code another request holds.
      final rejectedCode = normalizeReceiptCode(request.receiptCode);
      if (rejectedCode != null) {
        try {
          final codeRef = _firestore
              .collection('used_receipt_codes')
              .doc(rejectedCode);
          final held = await codeRef.get();
          if (receiptCodeHeldBy(held.data(), request.id)) {
            await codeRef.delete();
          }
        } catch (e) {
          debugPrint(
            'reject: used_receipt_codes $rejectedCode not released: $e',
          );
        }
      }

      return const Right(null);
    } catch (e) {
      debugPrint('rejectSubscriptionRequest failed: $e');
      return const Left(
        SubscriptionDecisionFailure(
          'فشل رفض الطلب. حاول مرة أخرى.',
          SubscriptionDecisionReason.rejectFailed,
        ),
      );
    }
  }

  /// TAS-666: approveDelegateDeleteRequest decides a delete_delegate request
  /// (approve or reject) on the server. A retry of an approval that stopped
  /// half way finishes the cleanup there.
  Future<Either<Failure, void>> _decideDeleteRequest(
    DelegateSubscriptionRequest request, {
    required bool approve,
    required String reviewerName,
    String reason = '',
  }) async {
    try {
      await _functions
          .httpsCallable(CloudCallableNames.approveDelegateDeleteRequest)
          .call<dynamic>({
            'requestId': request.id,
            'approve': approve,
            'reason': reason.trim(),
            'reviewerName': reviewerName,
          });
      if (approve) AdminDelegatesBloc.clearCache();
      return const Right(null);
    } on FirebaseFunctionsException catch (e) {
      return Left(
        SubscriptionDecisionFailure(
          deleteDecisionCallableMessage(e, approve: approve),
          SubscriptionDecisionReason.serverMessage,
        ),
      );
    } catch (e) {
      debugPrint('decideDeleteRequest failed: $e');
      return Left(
        approve
            ? const SubscriptionDecisionFailure(
                'فشل حذف المندوب. حاول مرة أخرى.',
                SubscriptionDecisionReason.deleteFailed,
              )
            : const SubscriptionDecisionFailure(
                'فشل رفض طلب الحذف. حاول مرة أخرى.',
                SubscriptionDecisionReason.deleteRejectFailed,
              ),
      );
    }
  }

  /// Resolve an existing delegatePublicId across chains or allocate a new atomic sequence from /counters/delegates
  /// Re-read the live delegate national ID so approving an add-organization
  /// request cannot write a stale ID after a later NID approval (N-9).
  String _senderRoleForReviewer(String? role) {
    final r = (role ?? '').trim();
    if (r.isEmpty) return 'superAdmin';
    final n = r.toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
    if (n.contains('technical') ||
        n.contains('support') ||
        n.contains('tech')) {
      return 'technicalSupport';
    }
    if (n.contains('marketing_promotion') ||
        n.contains('marketingpromotion') ||
        n == 'marketingpromotion') {
      return 'marketingPromotion';
    }
    if (n.contains('super')) return 'superAdmin';
    return r;
  }

  Future<String> _currentNationalIdForDelegate(
    String delegateUid, {
    required String fallback,
    Set<String> excludeOrgUids = const {},
    String companyUID = '',
  }) async {
    final uid = delegateUid.trim();
    if (uid.isEmpty) return fallback;
    try {
      final snap = await _firestore
          .collectionGroup('delegates')
          .where('uid', isEqualTo: uid)
          .limit(25)
          .get();
      // TAS-446: same choice as approveDelegateDocuments (liveNationalId):
      // the approval targets left out, an active doc first, then any.
      final candidates = [
        for (final doc in snap.docs)
          if (!(excludeOrgUids.contains(
                (doc.data()['organizationUID'] ?? '').toString(),
              ) &&
              (companyUID.isEmpty || doc.data()['companyUID'] == companyUID)))
            doc.data(),
      ];
      return liveNationalIdFrom(candidates, fallback: fallback);
    } catch (_) {}
    return fallback;
  }

  Future<String> _resolveOrAllocateDelegatePublicId({
    required String delegateUid,
    required String nationalId,
  }) async {
    final cleanNat = nationalId.trim();
    final cleanUid = delegateUid.trim();
    final found = <String?>[];
    var lookupFailed = false;

    // 1. Codes the delegate already holds in any chain (by UID).
    // A chain admin may read only its own chain's copies, so this query can be
    // denied; that must never lead to a second code (TAS-246).
    if (cleanUid.isNotEmpty) {
      try {
        final uidSnap = await _firestore
            .collectionGroup('delegates')
            .where('uid', isEqualTo: cleanUid)
            .get();
        found.addAll(
          uidSnap.docs.map((d) => d.data()['delegatePublicId']?.toString()),
        );
      } catch (_) {
        lookupFailed = true;
      }
    }

    // 2. By national ID.
    if (cleanNat.isNotEmpty) {
      try {
        final natSnap = await _firestore
            .collectionGroup('delegates')
            .where('nationalId', isEqualTo: cleanNat)
            .limit(5)
            .get();
        found.addAll(
          natSnap.docs.map((d) => d.data()['delegatePublicId']?.toString()),
        );
      } catch (_) {
        lookupFailed = true;
      }
    }

    final existing = oldestDelegatePublicId(found);
    if (existing != null) return existing;
    // Could not see the other chains: leave the code empty. The server
    // (enforceSingleDelegatePublicId) gives the delegate its one code.
    if (lookupFailed) return '';

    // 3. Atomically allocate next counter from /counters/delegates
    try {
      final allocated = await _firestore.runTransaction<String>((
        transaction,
      ) async {
        final counterRef = _firestore.collection('counters').doc('delegates');
        final counterSnap = await transaction.get(counterRef);
        int currentCount = 6232;
        if (counterSnap.exists && counterSnap.data() != null) {
          currentCount =
              (counterSnap.data()!['count'] as num?)?.toInt() ?? 6232;
        }
        final nextCount = currentCount + 1;
        transaction.set(counterRef, {
          'count': nextCount,
        }, SetOptions(merge: true));
        return 'DEL-$nextCount';
      });
      return allocated;
    } catch (e) {
      debugPrint('Error allocating delegatePublicId: $e');
      return '';
    }
  }

  static String _extractCityFromNationalId(String nationalId) {
    final clean = nationalId.trim();
    if (clean.length == 14 && RegExp(r'^\d+$').hasMatch(clean)) {
      final code = clean.substring(7, 9);
      const govMap = {
        '01': 'القاهرة',
        '02': 'الإسكندرية',
        '03': 'بورسعيد',
        '04': 'السويس',
        '11': 'دمياط',
        '12': 'الدقهلية',
        '13': 'الشرقية',
        '14': 'القليوبية',
        '15': 'كفر الشيخ',
        '16': 'الغربية',
        '17': 'المنوفية',
        '18': 'البحيرة',
        '19': 'الإسماعيلية',
        '21': 'الجيزة',
        '22': 'بني سويف',
        '23': 'الفيوم',
        '24': 'المنيا',
        '25': 'أسيوط',
        '26': 'سوهاج',
        '27': 'قنا',
        '28': 'أسوان',
        '29': 'الأقصر',
        '31': 'البحر الأحمر',
        '32': 'الوادي الجديد',
        '33': 'مطروح',
        '34': 'شمال سيناء',
        '35': 'جنوب سيناء',
        '88': 'خارج الجمهورية',
      };
      return govMap[code] ?? '';
    }
    return '';
  }

  static DateTime? _extractBirthDateFromNationalId(String nationalId) {
    final clean = nationalId.trim();
    if (clean.length == 14 && RegExp(r'^\d+$').hasMatch(clean)) {
      final century = clean[0] == '2' ? 1900 : (clean[0] == '3' ? 2000 : null);
      if (century != null) {
        final year = century + int.parse(clean.substring(1, 3));
        final month = int.parse(clean.substring(3, 5));
        final day = int.parse(clean.substring(5, 7));
        if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
          return DateTime(year, month, day);
        }
      }
    }
    return null;
  }

  static String? _extractGenderFromNationalId(String nationalId) {
    final clean = nationalId.trim();
    if (clean.length == 14 && RegExp(r'^\d+$').hasMatch(clean)) {
      final digit = int.tryParse(clean[12]);
      if (digit != null) {
        return digit % 2 == 0 ? 'female' : 'male';
      }
    }
    return null;
  }

  /// The `position` to store on a delegate copy: only the base role
  /// (`Promoter` / `Supervisor`), never the chain names (TAS-232).
  ///
  /// Chains live in `organizationName`, `originOrganizationName`,
  /// `allOrganizationNames` and `isExternal`. A legacy value such as
  /// `Promoter (جملة ماركت + 9 سلاسل)` is cleaned back to `Promoter`.
  /// The chain arguments are kept so existing call sites stay unchanged.
  /// The oldest (lowest number) "DEL-n" code in [codes], or null.
  /// One code per delegate, whatever the number of chains (TAS-246).
  static String? oldestDelegatePublicId(Iterable<String?> codes) {
    String? best;
    int? bestN;
    for (final raw in codes) {
      final c = (raw ?? '').trim();
      final m = RegExp(r'^DEL-(\d+)$', caseSensitive: false).firstMatch(c);
      if (m == null) continue;
      final n = int.parse(m.group(1)!);
      if (bestN == null || n < bestN) {
        bestN = n;
        best = c;
      }
    }
    return best;
  }

  static String formatSmartPosition({
    required List<String> allOrgs,
    String? currentOrgName,
    String? originOrgName,
    String basePosition = 'Promoter',
  }) {
    final paren = basePosition.indexOf('(');
    final base = (paren >= 0 ? basePosition.substring(0, paren) : basePosition)
        .trim();
    return base.isEmpty ? 'Promoter' : base;
  }

  /// A same-company chain doc with a real paid (or waived) subscription
  /// for [uid], if any. Status `active` is not treated as paid.
  Future<Map<String, dynamic>?> _activeSameCompanyDelegateData({
    required String uid,
    required String companyUID,
  }) async {
    final snaps = await _firestore
        .collectionGroup('delegates')
        .where('uid', isEqualTo: uid)
        .get();
    for (final doc in snaps.docs) {
      final d = doc.data();
      if ((d['companyUID'] ?? '').toString() != companyUID) continue;
      final sub = d['subscription'];
      final next = d['nextSubscription'];
      if (!SubscriptionCycleHelper.hasPaidCoverage(
        sub is Map ? Map<String, dynamic>.from(sub) : null,
        companyUID: companyUID,
        nextSubscription: next is Map ? Map<String, dynamic>.from(next) : null,
      )) {
        continue;
      }
      return d;
    }
    return null;
  }

  /// Returns the first org in [orgIds] that has no companies/{companyUID} doc.
}

/// TAS-509: message for a failed add-delegate submit batch. A Firestore batch
/// reports one error for all its writes (request, receipt code, pending
/// placeholders), so the message names no chain and never shows the raw
/// English exception text; the Firestore code is kept for support.
String submitRequestBatchErrorMessage(Object error) {
  if (error is FirebaseException) {
    final code = error.code;
    if (code == 'permission-denied') {
      return 'تعذر إرسال طلب التسجيل: لا توجد صلاحية لحفظ الطلب. تواصل مع الدعم الفني. ($code)';
    }
    if (code == 'unavailable' || code == 'deadline-exceeded') {
      return 'تعذر إرسال طلب التسجيل: تحقق من الاتصال بالإنترنت ثم حاول مرة أخرى. ($code)';
    }
    return 'تعذر إرسال طلب التسجيل. حاول مرة أخرى. ($code)';
  }
  return 'تعذر إرسال طلب التسجيل. حاول مرة أخرى.';
}

/// Shown when the approval batch is denied. Nothing was written. Known causes:
/// an old app build approving in separate writes, a request that is no longer
/// pending, or (technical support) more than 4 pending documents to approve
/// on one delegate doc, or 4 with extra entries on each of two docs, exceeds Firestore's
/// 1000-expression rules limit (see techFlipOk in firestore.rules).
const approvalBatchDeniedMessage =
    'تعذّر اعتماد الطلب ولم يُحفظ أي تغيير. تأكد أن الطلب ما زال قيد المراجعة. '
    'إذا كان على المندوب مستندات كثيرة قيد المراجعة فيعتمده السوبر أدمن.';

/// TAS-336: approveDelegateDocuments failed. Nothing was written (one
/// server transaction). The server sends an Arabic message with a `reason`
/// in details; without one (function not deployed, network) a generic text.
String approveDocumentsCallableMessage(FirebaseFunctionsException e) {
  final details = e.details;
  final msg = e.message?.trim() ?? '';
  if (details is Map && details['reason'] != null && msg.isNotEmpty) {
    return msg;
  }
  if (e.code == 'not-found' || e.code == 'unimplemented') {
    return 'خدمة اعتماد الطلبات غير متاحة حالياً، ولم يُحفظ أي تغيير. حاول لاحقاً.';
  }
  return 'تعذّر اعتماد الطلب ولم يُحفظ أي تغيير. حاول مرة أخرى.';
}

/// TAS-666: the chain admin's requests: its chain's [main] list plus the
/// delete requests it reviews ([extra]), one entry per id, newest first.
/// Emits once both have answered. An error on [extra] (rules not deployed
/// yet) counts as an empty answer, so the main list still shows.
/// TAS-867: with [tolerateMainDenied], a `permission-denied` on [main] counts
/// as an empty main list too (the stream then lives as long as [extra]);
/// any other error on [main] still reaches the screen.
@visibleForTesting
Stream<List<DelegateSubscriptionRequest>> mergeRequestStreams(
  Stream<List<DelegateSubscriptionRequest>> main,
  Stream<List<DelegateSubscriptionRequest>> extra, {
  bool tolerateMainDenied = false,
}) {
  late StreamController<List<DelegateSubscriptionRequest>> controller;
  StreamSubscription<List<DelegateSubscriptionRequest>>? subMain;
  StreamSubscription<List<DelegateSubscriptionRequest>>? subExtra;
  List<DelegateSubscriptionRequest>? latestMain;
  var latestExtra = const <DelegateSubscriptionRequest>[];
  var extraAnswered = false;
  var mainDone = false;
  var mainDenied = false;

  void emit() {
    final m = latestMain;
    if (m == null || !extraAnswered) return;
    final byId = <String, DelegateSubscriptionRequest>{
      for (final r in latestExtra) r.id: r,
      for (final r in m) r.id: r,
    };
    final list = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    controller.add(list);
  }

  controller = StreamController<List<DelegateSubscriptionRequest>>(
    onListen: () {
      subMain = main.listen(
        (v) {
          latestMain = v;
          emit();
        },
        onError: (Object e, StackTrace st) {
          if (tolerateMainDenied &&
              e is FirebaseException &&
              e.code == 'permission-denied') {
            debugPrint(
              'TAS-867 chain requests denied, showing delete requests only',
            );
            mainDenied = true;
            latestMain ??= const [];
            emit();
            return;
          }
          controller.addError(e, st);
        },
        onDone: () {
          mainDone = true;
          if (!mainDenied) controller.close();
        },
      );
      subExtra = extra.listen(
        (v) {
          latestExtra = v;
          extraAnswered = true;
          emit();
        },
        onError: (Object e) {
          debugPrint('TAS-666 delete requests stream failed: $e');
          if (extraAnswered) return;
          extraAnswered = true;
          emit();
        },
        onDone: () {
          if (mainDenied && !controller.isClosed) controller.close();
        },
      );
    },
    onCancel: () async {
      await subExtra?.cancel();
      if (!mainDone) await subMain?.cancel();
    },
  );
  return controller.stream;
}

/// TAS-666: approveDelegateDeleteRequest failed. The server sends an Arabic
/// message with a `reason` in details (not an approver, not in the company,
/// already decided). Without one (function not deployed, network) a generic
/// text. An approval that stopped after the claim is finished by a retry.
String deleteDecisionCallableMessage(
  FirebaseFunctionsException e, {
  required bool approve,
}) {
  final details = e.details;
  final msg = e.message?.trim() ?? '';
  if (details is Map && details['reason'] != null && msg.isNotEmpty) {
    return msg;
  }
  if (e.code == 'not-found' || e.code == 'unimplemented') {
    return 'خدمة طلبات الحذف غير متاحة حالياً. حاول لاحقاً.';
  }
  return approve
      ? 'تعذّر إكمال حذف المندوب. أعد المحاولة لإكمال الحذف.'
      : 'تعذّر رفض طلب الحذف. حاول مرة أخرى.';
}

/// True for the technical-support role name the page passes
/// (`UserRole.technicalSupport.name`) and its other spellings.
bool isTechSupportReviewer(String? role) {
  final k = (role ?? '').toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  return k == 'technicalsupport' || k == 'techsupport';
}

const addOrgStaleIdDeniedMessage =
    'تعذّر اعتماد طلب إضافة السلسلة لأن الرقم القومي على الطلب لا يطابق الرقم الحالي للمندوب. '
    'أعد المحاولة بعد تحديث الرقم، أو اعتمده من حساب سوبر أدمن.';

/// r4 F4: status-only activation payload for an existing 'pending' delegate
/// doc. Same list size and order; each 'pending' entry flips to 'approved'
/// with only documentStatus / reviewedBy / reviewedAt changed.
@visibleForTesting
Map<String, dynamic> buildStatusOnlyActivation({
  required dynamic existingDocuments,
  required String reviewerName,
  required String reviewedAtIso,
  required String approvedRequestId,
}) {
  final out = <String, dynamic>{
    'status': 'active',
    'reviewedBy': reviewerName,
    'reviewedAt': reviewedAtIso,
    'approvedRequestId': approvedRequestId,
    'updatedAt': FieldValue.serverTimestamp(),
  };
  if (existingDocuments is List) {
    out['documents'] = existingDocuments.map((e) {
      if (e is Map && e['documentStatus'] == 'pending') {
        return <String, dynamic>{
          ...Map<String, dynamic>.from(e),
          'documentStatus': 'approved',
          'reviewedBy': reviewerName,
          'reviewedAt': reviewedAtIso,
        };
      }
      return e;
    }).toList();
  }
  return out;
}

/// TAS-230: a delegate doc created by the approval gets the server's
/// `createdAt`. Without it the model fell back to the first document's
/// `uploadedAt`, which is the approving device's clock, and that date
/// decides which days count as absences and whether a global force-logout
/// applies. Only on create: an existing doc keeps its own date.
@visibleForTesting
Map<String, dynamic> newDelegateDocData(Map<String, dynamic> full) =>
    full.containsKey('createdAt')
    ? full
    : {...full, 'createdAt': FieldValue.serverTimestamp()};

/// Profile / subscription fields written after the approval batch commits.
/// Never status, documents, the request binding, or document URLs.
@visibleForTesting
Map<String, dynamic> profileMergeFields(Map<String, dynamic> full) {
  const excluded = {
    'status', 'documents', 'approvedRequestId', 'profileImageUrl',
    'personalPhotoURL', 'photoURL', 'nationalIdFrontUrl', 'nationalIdBackUrl',
    'receiptImageUrl',
    // TAS-331: the Storage paths are document fields too.
    'profileImagePath', 'nationalIdFrontPath', 'nationalIdBackPath',
    'receiptImagePath',
  };
  return Map<String, dynamic>.from(full)
    ..removeWhere((k, _) => excluded.contains(k));
}

/// TAS-446: profile merge after approveDelegateDocuments. The server wrote
/// the national ID (N-9 live value for add_organization), and the rules
/// lock it on the client after approval (idClientLock), so it is left out.
@visibleForTesting
Map<String, dynamic> callableFollowUpFields(Map<String, dynamic> full) =>
    profileMergeFields(full)
      ..remove('nationalId')
      ..remove('nationalityID');

/// TAS-446: step 1 of a technical-support approval. The full doc as the
/// batch would write it, but 'pending' with every entry 'pending' and no
/// request binding: approveDelegateDocuments activates and binds it.
@visibleForTesting
Map<String, dynamic> pendingPlaceholderData(Map<String, dynamic> full) {
  final out = newDelegateDocData(
    Map<String, dynamic>.from(full)..remove('approvedRequestId'),
  );
  final copy = Map<String, dynamic>.from(out);
  copy['status'] = 'pending';
  final docs = copy['documents'];
  if (docs is List) {
    copy['documents'] = [
      for (final e in docs)
        if (e is Map)
          {...Map<String, dynamic>.from(e), 'documentStatus': 'pending'}
        else
          e,
    ];
  }
  return copy;
}

/// TAS-446: an existing doc approveDelegateDocuments accepts: 'pending',
/// already active from this same request (an interrupted earlier approval),
/// or (add_organization only) active by the server's autoLink.
@visibleForTesting
bool techPlaceholderUsable(
  Map<String, dynamic>? d,
  String requestId, {
  bool addOrganization = false,
}) {
  if (d == null || d['statusReason'] == 'delete') return false;
  final st = (d['status'] ?? '').toString();
  if (st == 'pending' || st == 'Pending') return true;
  if (st.toLowerCase() != 'active') return false;
  if (d['approvedRequestId'] == requestId) return true;
  // TAS-491: an add_organization target made active by the server's
  // autoLink: the callable only stamps the binding on it. Its
  // approvedRequestId, if any, was copied from the source chain.
  return addOrganization && d['autoLinked'] == true;
}

/// TAS-491: an add_organization target the callable only stamps: active and
/// made by the server's autoLink. Also when it is already bound to this
/// request (TAS-493: a retry after a success the app did not see), so the
/// profile merge never runs on it. The app's own placeholder has no
/// autoLinked flag.
@visibleForTesting
bool isAutoLinkedStampTarget(
  Map<String, dynamic>? d,
  String requestId, {
  required bool addOrganization,
}) =>
    addOrganization &&
    d != null &&
    d['autoLinked'] == true &&
    (d['status'] ?? '').toString().toLowerCase() == 'active';

/// TAS-446: N-9 live national ID, the same choice as the server's
/// liveNationalId: an active doc first, then any doc, then [fallback].
@visibleForTesting
String liveNationalIdFrom(
  List<Map<String, dynamic>> docs, {
  required String fallback,
}) {
  String id(Map<String, dynamic> d) =>
      (d['nationalId'] ?? '').toString().trim().isNotEmpty
      ? d['nationalId'].toString().trim()
      : (d['nationalityID'] ?? '').toString().trim();
  for (final d in docs) {
    if ((d['status'] ?? '').toString().toLowerCase() == 'active' &&
        id(d).isNotEmpty)
      return id(d);
  }
  for (final d in docs) {
    if (id(d).isNotEmpty) return id(d);
  }
  return fallback.trim();
}

/// TAS-1022: the delegate doc id a delegate_requests doc is bound to, as
/// the server's boundDelegateId (approve_delegate_documents_logic.ts):
/// [existingDelegateUid] (trimmed) for 'add_organization' only, [requestId]
/// for any other type. [requestType] is read by requestTypeOf (no trim), so
/// ' add_organization' is not add_organization, like the server and rules.
/// May return '' for an add_organization request with no existingDelegateUid.
String boundDelegateIdOf({
  required String requestId,
  required String requestType,
  String? existingDelegateUid,
}) {
  if (requestType != 'add_organization') return requestId;
  return (existingDelegateUid ?? '').trim();
}

/// TAS-446: the callable's cheap checks, run by the app before step 1 so a
/// request it would refuse leaves no orphan 'pending' placeholders. Null =
/// go on; otherwise the Arabic message (same text as the server's).
@visibleForTesting
String? techApprovalPrecheck({
  required Map<String, dynamic> request,
  required String requestId,
  required List<Map<String, dynamic>?> existing,
  String reviewerUid = '',
}) {
  final type = requestTypeOf(request);
  // TAS-780: checkRequestState's first check (unsupported_request_type), so
  // a legacy ' new_delegate' or null type is refused here, not by the
  // callable after the placeholders exist.
  if ((type != 'new_delegate' && type != 'add_organization') ||
      (request['actionType'] is String &&
          (request['actionType'] as String).trim() == 'update_national_id')) {
    return 'نوع الطلب لا يُعتمد بهذه الطريقة.';
  }
  final uid = reviewerUid.trim();
  final bound = boundDelegateIdOf(
    requestId: requestId,
    requestType: type,
    existingDelegateUid: request['existingDelegateUid']?.toString(),
  );
  if (uid.isNotEmpty &&
      ((request['supervisorUid'] ?? '').toString().trim() == uid ||
          (request['createdBy'] ?? '').toString().trim() == uid ||
          bound == uid)) {
    return 'لا يمكنك اعتماد طلب قمت بإنشائه.';
  }
  final allDone =
      existing.isNotEmpty &&
      existing.every(
        (d) =>
            d != null &&
            (d['status'] ?? '').toString().toLowerCase() == 'active' &&
            d['approvedRequestId'] == requestId,
      );
  // A retry after success: the callable answers alreadyApproved.
  if (request['status'] == 'approved' && allDone) return null;
  if (request['status'] != 'pending') return 'الطلب لم يعد قيد المراجعة.';
  final method = (request['paymentMethod'] ?? '').toString().trim();
  final pay = (request['paymentStatus'] ?? '').toString().trim();
  // Same allowlist as checkRequestState on the server (TAS-727): any payment
  // method must be settled first. free_chain waits for verifyFreeChainRequest.
  // TAS-722: not_required is the server's mark on other request types only,
  // so a new_delegate needs paid / waived (same condition as checkRequestState).
  if (type == 'new_delegate' &&
      method.isNotEmpty &&
      !const ['paid', 'waived'].contains(pay)) {
    if (method == 'free_chain') {
      return 'السيرفر لسه ما أكّدش إن الشركة في سلسلة مجانية بس. استنى شوية وجرّب تاني.';
    }
    return 'لا يمكن اعتماد المندوب قبل تأكيد دفع الاشتراك إلكترونياً (Paymob).';
  }
  if (request['orgCompanyCheck'] != 'ok')
    return 'السلسلة المطلوبة غير متاحة لهذه الشركة حالياً.';
  for (final d in existing) {
    if (d == null ||
        techPlaceholderUsable(
          d,
          requestId,
          addOrganization: type == 'add_organization',
        ))
      continue;
    if (d['statusReason'] == 'delete') return 'سجل المندوب عليه طلب حذف.';
    if ((d['status'] ?? '').toString().toLowerCase() == 'active') {
      return 'المندوب نشط بالفعل في إحدى السلاسل من طلب آخر.';
    }
    return 'سجل المندوب في إحدى السلاسل مرفوض أو غير نشط، فلا يعتمده الدعم الفني. يعتمده السوبر أدمن.';
  }
  return null;
}

/// Delegate docs per approval batch (see approveSubscriptionRequest).
const int kApprovalDocsPerBatch = 11;

/// [start, end) ranges over [count] writes, [kApprovalDocsPerBatch] each.
/// The last range goes into the batch that also approves the request.
List<(int, int)> approvalWriteChunks(
  int count, {
  int size = kApprovalDocsPerBatch,
}) {
  final out = <(int, int)>[];
  for (var i = 0; i < count; i += size) {
    out.add((i, i + size > count ? count : i + size));
  }
  return out;
}

/// Marks the pending delegate doc of a rejected request, only if it exists.
/// Returns true when a doc was updated.
///
/// TAS-887: reads the doc first and never updates a missing one. The rules
/// answer an update on a missing doc with permission-denied (not not-found),
/// so the old "update and catch not-found" turned a rejection that had
/// already succeeded into «فشل رفض الطلب» and skipped the supervisor
/// notification and the receipt release. Any other error is still thrown, so a
/// refused update on an existing pending doc is not hidden.
Future<bool> markRejectedDelegateDocIfExists({
  required FirebaseFirestore firestore,
  required String organizationUID,
  required String companyUID,
  required String docId,
  required String reason,
}) async {
  final org = organizationUID.trim();
  final co = companyUID.trim();
  final id = docId.trim();
  if (org.isEmpty || co.isEmpty || id.isEmpty) return false;
  final ref = firestore
      .collection('organizations')
      .doc(org)
      .collection('companies')
      .doc(co)
      .collection('delegates')
      .doc(id);
  // From the server: an empty cache must not stand in for a missing doc.
  final snap = await ref.get(const GetOptions(source: Source.server));
  if (!snap.exists) return false;
  try {
    await ref.update({
      'status': 'rejected',
      'statusReason': reason,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  } on FirebaseException catch (e) {
    // Deleted between the read and the update (e.g. the copy was cancelled).
    if (e.code == 'not-found') return false;
    rethrow;
  }
  return true;
}

/// TAS-331: top-level Storage path fields copied from a request (only the
/// ones it has, so an approval of an older request writes no path keys).
@visibleForTesting
Map<String, dynamic> requestPathFields(DelegateSubscriptionRequest r) => {
  if (r.profileImagePath.isNotEmpty) 'profileImagePath': r.profileImagePath,
  if (r.nationalIdFrontPath.isNotEmpty)
    'nationalIdFrontPath': r.nationalIdFrontPath,
  if (r.nationalIdBackPath.isNotEmpty)
    'nationalIdBackPath': r.nationalIdBackPath,
  if (r.receiptImagePath.isNotEmpty) 'receiptImagePath': r.receiptImagePath,
};

/// The approved `documents` list an approval writes from [r]: the request's
/// URLs and (TAS-331) Storage paths, an entry per document that has either.
@visibleForTesting
List<Map<String, dynamic>> approvedDocumentsFromRequest(
  DelegateSubscriptionRequest r,
  DateTime now,
) {
  final receiptUrl = r.receiptImageUrl ?? '';
  return [
    if (r.profileImageUrl.isNotEmpty || r.profileImagePath.isNotEmpty)
      {
        'documentKey': 'personalPhoto',
        'documentStatus': 'approved',
        'documentURL': r.profileImageUrl,
        if (r.profileImagePath.isNotEmpty) 'documentPath': r.profileImagePath,
        'uploadedAt': now.toIso8601String(),
      },
    if (r.nationalIdFrontUrl.isNotEmpty ||
        r.nationalIdBackUrl.isNotEmpty ||
        r.nationalIdFrontPath.isNotEmpty ||
        r.nationalIdBackPath.isNotEmpty)
      {
        'documentKey': 'nationalityId',
        'documentStatus': 'approved',
        'documentURL': r.nationalIdFrontUrl,
        'secondaryURL': r.nationalIdBackUrl,
        if (r.nationalIdFrontPath.isNotEmpty)
          'documentPath': r.nationalIdFrontPath,
        if (r.nationalIdBackPath.isNotEmpty)
          'secondaryPath': r.nationalIdBackPath,
        'uploadedAt': now.toIso8601String(),
      },
    if (receiptUrl.isNotEmpty || r.receiptImagePath.isNotEmpty)
      {
        'documentKey': 'paymentReceipt',
        'documentStatus': 'approved',
        'documentURL': receiptUrl,
        if (r.receiptImagePath.isNotEmpty) 'documentPath': r.receiptImagePath,
        'receiptCode': r.receiptCode,
        'uploadedAt': now.toIso8601String(),
      },
  ];
}

/// TAS-331: an existing delegate's photo / national ID references, URL and
/// path apart (a request copies both). A URL that replaced the path
/// ([StorageMediaRef.pickFresh]) drops the stale path.
@visibleForTesting
({
  String profileUrl,
  String profilePath,
  String frontUrl,
  String frontPath,
  String backUrl,
  String backPath,
})
existingDelegateDocumentRefs(Delegate d) {
  String freshPath(String? path, String? url) {
    final p = (path ?? '').trim();
    if (p.isEmpty) return '';
    return StorageMediaRef.pickFresh(path: p, url: url) == p ? p : '';
  }

  var profileUrl = '', profilePath = '';
  var frontUrl = '', frontPath = '', backUrl = '', backPath = '';
  for (final doc in d.documents) {
    if (doc.documentKey == DocumentKey.personalPhoto &&
        profileUrl.isEmpty &&
        profilePath.isEmpty &&
        doc.displayUrl.isNotEmpty) {
      profileUrl = doc.documentURL.trim();
      profilePath = freshPath(doc.documentPath, doc.documentURL);
    } else if (doc.documentKey == DocumentKey.nationalityId &&
        frontUrl.isEmpty &&
        frontPath.isEmpty) {
      frontUrl = doc.documentURL.trim();
      frontPath = freshPath(doc.documentPath, doc.documentURL);
      backUrl = (doc.secondaryURL ?? '').trim();
      backPath = freshPath(doc.secondaryPath, doc.secondaryURL);
    }
  }
  return (
    profileUrl: profileUrl,
    profilePath: profilePath,
    frontUrl: frontUrl,
    frontPath: frontPath,
    backUrl: backUrl,
    backPath: backPath,
  );
}
