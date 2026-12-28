import 'dart:async';
import 'package:delegate_app/features/photo_permission/domain/photo_permission_failures.dart';
import 'package:delegate_app/core/messages/delegate_problem.dart';
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/storage/storage_media.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart'
    show UserRole;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/services/firestore_resilience_helper.dart';
import '../models/photo_permission_model.dart';
import '../../domain/entities/photo_permission_list.dart';
import '../models/captured_photo_model.dart';

abstract class PhotoPermissionRemoteDataSource {
  Future<PhotoPermissionModel> requestPermission({
    required String organizationUID,
    required String companyUID,
    required String companyName,
    int? companyCode,
    required List<String> branchIds,
    required List<String> branchNames,
    required DateTime startDate,
    required DateTime endDate,
    required String requestedBy,
    String? department,
  });

  Future<PhotoPermissionModel> approvePermission({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required String status,
    required String approvedBy,
  });

  Future<PhotoPermissionModel> togglePermissionBySupervisor({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required bool isEnabled,
  });

  Future<List<PhotoPermissionModel>> getPermissions({
    required String organizationUID,
    required String companyUID,
  });

  Stream<List<PhotoPermissionModel>> streamPermissions({
    required String organizationUID,
    required String companyUID,
  });

  Future<List<PhotoPermissionModel>> getOngoingPermissions({
    required String organizationUID,
  });

  Future<void> updatePermissionBranches({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required List<String> branchIds,
    required List<String> branchNames,
  });

  Future<void> updatePermissionDates({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required DateTime startDate,
    required DateTime endDate,
  });

  Future<void> deletePermission({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
  });

  /// TAS-643 review: true while this isolate is still uploading [photoId]
  /// (a sync timed out on it and its put keeps running).
  bool isUploading(String photoId);

  Future<CapturedPhotoModel> uploadPhoto({
    required String organizationUID,
    required String companyUID,
    String companyName = '',
    int? companyCode,
    required String permissionId,
    required String branchId,
    required String branchName,
    required String delegateUID,
    required String delegateName,
    required File imageFile,
    required String comment,
    required double latitude,
    required double longitude,
    required DateTime capturedAt,
    required bool timeTrusted,
    required bool watermarkFailed,
    required String photoId,
    double? altitude,
    double? locationAccuracy,
    bool locationMocked = false,
  });

  Future<List<CapturedPhotoModel>> getCapturedPhotos({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
  });

  Future<List<CapturedPhotoModel>> getDelegateCapturedPhotos({
    required String delegateUID,
  });

  Future<List<CapturedPhotoModel>> getCompanyCapturedPhotos({
    required String companyUID,
    String? organizationUID,
    String? branchName,
    int? limit,
  });

  Future<void> deleteCapturedPhoto({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required String photoId,
    required String photoUrl,
  });
}

/// One call of the `requestPhotoPermission` callable; returns its data.
typedef PhotoPermissionRequestCall =
    Future<Object?> Function(Map<String, dynamic> request);

class PhotoPermissionRemoteDataSourceImpl
    implements PhotoPermissionRemoteDataSource {
  final FirebaseFirestore firestore;
  final FirebaseStorage storage;

  PhotoPermissionRemoteDataSourceImpl({
    required this.firestore,
    required this.storage,
    PhotoPermissionRequestCall? requestCall,
  }) : _requestCall = requestCall ?? _defaultRequestCall;

  /// Calls `requestPhotoPermission` (TAS-905). Tests pass a fake.
  final PhotoPermissionRequestCall _requestCall;

  @override
  Future<PhotoPermissionModel> requestPermission({
    required String organizationUID,
    required String companyUID,
    required String companyName,
    int? companyCode,
    required List<String> branchIds,
    required List<String> branchNames,
    required DateTime startDate,
    required DateTime endDate,
    required String requestedBy,
    String? department,
  }) async {
    // TAS-905: the server checks «no active or pending permission for the
    // company» and writes the new one in one transaction (two requests at
    // the same moment used to both pass). It also builds the document:
    // status and reviewer never come from here, and [requestedBy] is kept
    // only when it names the caller.
    try {
      final data = await _requestCall({
        'organizationUID': organizationUID,
        'companyUID': companyUID,
        'branchIds': branchIds,
        'branchNames': branchNames,
        'startDateMs': startDate.millisecondsSinceEpoch,
        'endDateMs': endDate.millisecondsSinceEpoch,
        // The caller's own profile id in this chain; the server keeps it
        // only when it is one of the caller's ids, else uses the token's.
        'requestedBy': requestedBy,
        if (department != null && department.isNotEmpty)
          'department': department,
        // Display fallbacks only, when the company doc has no name / code.
        'companyName': companyName,
        'companyCode': ?companyCode,
      });
      final permission = data is Map ? data['permission'] : null;
      if (permission is! Map) {
        throw const ServerFailure('فشل في إنشاء طلب إذن التصوير.');
      }
      return PhotoPermissionModel.fromJson(
        Map<String, dynamic>.from(permission),
      );
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final reason = details is Map ? details['reason'] : null;
      if (e.code == 'already-exists' && reason == kPhotoPermissionExistsCode) {
        // TAS-856: a typed failure, not Arabic text; the screens translate.
        throw const PhotoPermissionExistsFailure();
      }
      final serverText = details is Map ? details['message'] : null;
      final busy = e.code == 'aborted' && reason == 'busy_retry';
      if ((e.code == 'invalid-argument' || busy) &&
          serverText is String &&
          serverText.isNotEmpty) {
        // The server says what is wrong (a branch of another chain, dates),
        // or (TAS-971) that another request for the company kept winning the
        // race and this one should simply be sent again.
        throw CodedServerFailure(serverText, e.code);
      }
      // Network, deadline and lost-session messages as before.
      throwFirestoreFailure(e, 'فشل في إنشاء طلب إذن التصوير.');
    }
  }

  static Future<Object?> _defaultRequestCall(
    Map<String, dynamic> request,
  ) async {
    final result = await FirebaseFunctions.instanceFor(
      region: 'us-central1',
    ).httpsCallable('requestPhotoPermission').call<Object?>(request);
    return result.data;
  }

  @override
  Future<PhotoPermissionModel> approvePermission({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required String status,
    required String approvedBy,
  }) async {
    try {
      final docRef = firestore
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .doc(companyUID)
          .collection('photo_permissions')
          .doc(permissionId);

      await docRef.update({
        'status': status,
        'approvedBy': approvedBy,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final doc = await docRef.get();
      return PhotoPermissionModel.fromFirestore(doc);
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في مراجعة إذن التصوير.');
    }
  }

  @override
  Future<PhotoPermissionModel> togglePermissionBySupervisor({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required bool isEnabled,
  }) async {
    try {
      final docRef = firestore
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .doc(companyUID)
          .collection('photo_permissions')
          .doc(permissionId);

      await docRef.update({
        'isSupervisorEnabled': isEnabled,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final doc = await docRef.get();
      return PhotoPermissionModel.fromFirestore(doc);
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في تعديل حالة إذن التصوير من قبل المشرف.');
    }
  }

  @override
  Stream<List<PhotoPermissionModel>> streamPermissions({
    required String organizationUID,
    required String companyUID,
  }) {
    if (companyUID.isEmpty && organizationUID.isEmpty) {
      return firestore
          .collectionGroup('photo_permissions')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots()
          .map((snapshot) {
            final docs = snapshot.docs
                .map((doc) => PhotoPermissionModel.fromFirestore(doc))
                .toList();
            docs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return docs;
          });
    } else if (companyUID.isEmpty) {
      return firestore
          .collectionGroup('photo_permissions')
          .where('organizationUID', isEqualTo: organizationUID)
          .snapshots()
          .handleError((Object e, StackTrace st) {
            Error.throwWithStackTrace(e, st);
          })
          .map((snapshot) {
            final docs = snapshot.docs
                .map((doc) => PhotoPermissionModel.fromFirestore(doc))
                .toList();
            docs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return docs;
          });
    } else {
      // Company is the tenant: list every chain of this company. The nested
      // path historically exceeded the 1000-expression list budget.
      return firestore
          .collectionGroup('photo_permissions')
          .where('companyUID', isEqualTo: companyUID)
          .snapshots()
          .handleError((Object e, StackTrace st) {
            Error.throwWithStackTrace(e, st);
          })
          .map((snapshot) {
            final docs = snapshot.docs
                .map((doc) => PhotoPermissionModel.fromFirestore(doc))
                .toList();
            docs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return docs;
          });
    }
  }

  @override
  Future<List<PhotoPermissionModel>> getPermissions({
    required String organizationUID,
    required String companyUID,
  }) async {
    try {
      if (companyUID.isEmpty && organizationUID.isEmpty) {
        // Global staff: latest 100 across every organization.
        final snapshot = await firestore
            .collectionGroup('photo_permissions')
            .orderBy('createdAt', descending: true)
            .limit(100)
            .getResilient();

        final docs = snapshot.docs
            .map((doc) => PhotoPermissionModel.fromFirestore(doc))
            .toList();
        docs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        // TAS-878: tell the bloc when this is a local-cache answer.
        return PhotoPermissionList(
          docs,
          isFromCache: snapshot.metadata.isFromCache,
        );
      } else if (companyUID.isEmpty) {
        // Marketing / org-admin: constrain to their organization so the
        // collection-group query is authorized (N-2 spinner).
        final snapshot = await firestore
            .collectionGroup('photo_permissions')
            .where('organizationUID', isEqualTo: organizationUID)
            .getResilient();

        final docs = snapshot.docs
            .map((doc) => PhotoPermissionModel.fromFirestore(doc))
            .toList();
        docs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        // TAS-878: tell the bloc when this is a local-cache answer.
        return PhotoPermissionList(
          docs,
          isFromCache: snapshot.metadata.isFromCache,
        );
      } else {
        // Supervisor fetching for their company across every chain.
        final snapshot = await firestore
            .collectionGroup('photo_permissions')
            .where('companyUID', isEqualTo: companyUID)
            .getResilient();

        final docs = snapshot.docs
            .map((doc) => PhotoPermissionModel.fromFirestore(doc))
            .toList();

        docs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        // TAS-878: tell the bloc when this is a local-cache answer.
        return PhotoPermissionList(
          docs,
          isFromCache: snapshot.metadata.isFromCache,
        );
      }
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في جلب طلبات إذن التصوير.');
    }
  }

  @override
  Future<List<PhotoPermissionModel>> getOngoingPermissions({
    required String organizationUID,
  }) async {
    try {
      Query query = firestore.collectionGroup('photo_permissions');

      if (organizationUID.isNotEmpty) {
        query = query.where('organizationUID', isEqualTo: organizationUID);
      }

      final snapshot = await query.getResilient();
      final models = snapshot.docs
          .map((doc) => PhotoPermissionModel.fromFirestore(doc))
          .toList();

      // TAS-878: a local-cache answer comes back unfiltered, so the bloc can
      // see a permission the supervisor closed (and drop the saved copy)
      // before it filters with [isPhotoPermissionActiveOn] itself.
      if (snapshot.metadata.isFromCache) {
        return PhotoPermissionList(models, isFromCache: true);
      }

      // التصفية محلياً في الذاكرة لجميع الأذونات الفعالة اليوم
      final now = DateTime.now();
      return PhotoPermissionList(
        models.where((p) => isPhotoPermissionActiveOn(p, now)).toList(),
        isFromCache: false,
      );
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في جلب الأذونات الجارية حالياً.');
    }
  }

  /// TAS-554 review: uploads of the same photo that are still running, by
  /// photo id. A sync that starts while an earlier try is still uploading
  /// (its 12 s timeout ended, the upload did not) waits for that try instead
  /// of starting a second upload of the same object on the same slow
  /// network. Per isolate; the background sync has its own.
  static final Map<String, Future<CapturedPhotoModel>> _inFlight = {};

  @visibleForTesting
  static int get inFlightCount => _inFlight.length;

  @override
  bool isUploading(String photoId) => _inFlight.containsKey(photoId);

  /// TAS-641: cap of the "already uploaded?" read; tests shorten it.
  @visibleForTesting
  static Duration metadataCap = kPhotoMetadataCap;

  @override
  Future<CapturedPhotoModel> uploadPhoto({
    required String organizationUID,
    required String companyUID,
    String companyName = '',
    int? companyCode,
    required String permissionId,
    required String branchId,
    required String branchName,
    required String delegateUID,
    required String delegateName,
    required File imageFile,
    required String comment,
    required double latitude,
    required double longitude,
    required DateTime capturedAt,
    required bool timeTrusted,
    required bool watermarkFailed,
    required String photoId,
    double? altitude,
    double? locationAccuracy,
    bool locationMocked = false,
  }) async {
    final running = _inFlight[photoId];
    if (running != null) return running;
    final upload = _uploadPhotoOnce(
      organizationUID: organizationUID,
      companyUID: companyUID,
      companyName: companyName,
      companyCode: companyCode,
      permissionId: permissionId,
      branchId: branchId,
      branchName: branchName,
      delegateUID: delegateUID,
      delegateName: delegateName,
      imageFile: imageFile,
      comment: comment,
      latitude: latitude,
      longitude: longitude,
      capturedAt: capturedAt,
      timeTrusted: timeTrusted,
      watermarkFailed: watermarkFailed,
      photoId: photoId,
      altitude: altitude,
      locationAccuracy: locationAccuracy,
      locationMocked: locationMocked,
    );
    _inFlight[photoId] = upload;
    try {
      return await upload;
    } finally {
      if (identical(_inFlight[photoId], upload)) _inFlight.remove(photoId);
    }
  }

  Future<CapturedPhotoModel> _uploadPhotoOnce({
    required String organizationUID,
    required String companyUID,
    String companyName = '',
    int? companyCode,
    required String permissionId,
    required String branchId,
    required String branchName,
    required String delegateUID,
    required String delegateName,
    required File imageFile,
    required String comment,
    required double latitude,
    required double longitude,
    required DateTime capturedAt,
    required bool timeTrusted,
    required bool watermarkFailed,
    required String photoId,
    double? altitude,
    double? locationAccuracy,
    bool locationMocked = false,
  }) async {
    try {
      // TAS-554: the same name on every try (storage.rules wants
      // photo_<uid>_<token> with no `_` in the token; a uuid has `-` only).
      final fileName = capturedPhotoFileName(delegateUID, photoId);
      final ref = storage.ref().child(
        'organizations/$organizationUID/companies/$companyUID/permissions/$permissionId/$fileName',
      );

      // TAS-554 review: an earlier try (timed out, or the background sync)
      // may have uploaded this object already. Uploading it again gives it a
      // new download token, which breaks the legacy photoUrl that try wrote
      // in the doc (and the doc cannot be updated). So upload only once.
      if (!await capturedPhotoObjectUploaded(
        ref,
        delegateUID,
        metadataCap: metadataCap,
      )) {
        final task = ref.putFile(
          imageFile,
          SettableMetadata(
            contentType: 'image/jpeg',
            customMetadata: {'userId': delegateUID, 'delegateUid': delegateUID},
          ),
        );
        // TAS-629: a task the SDK cancels (weak network) may never complete
        // its future; watch its state and cap it, so this try ends and
        // `_inFlight` lets the next one start again.
        await awaitUploadWithCap(
          completion: task.then((_) {}),
          states: task.snapshotEvents.map((s) => s.state),
          cancel: () => task.cancel(),
        );
      }
      // TAS-42: store the object path; the URL only for old app versions.
      final photoPath = ref.fullPath;
      final legacyUrl = await LegacyStorageUrls.urlFor(ref);

      final docRef = firestore
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .doc(companyUID)
          .collection('photo_permissions')
          .doc(permissionId)
          .collection('captured_photos')
          .doc(photoId);

      final model = CapturedPhotoModel(
        uid: docRef.id,
        permissionId: permissionId,
        organizationUID: organizationUID,
        companyUID: companyUID,
        companyName: companyName,
        companyCode: companyCode,
        branchId: branchId,
        branchName: branchName,
        delegateUID: delegateUID,
        delegateName: delegateName,
        photoUrl: photoPath,
        comment: comment,
        latitude: latitude,
        longitude: longitude,
        // TAS-537: the moment the photo was taken (camera screen, calibrated
        // clock), as a local DateTime so monthKey is computed as before.
        capturedAt: DateTime.fromMillisecondsSinceEpoch(
          capturedAt.millisecondsSinceEpoch,
        ),
      );

      // TAS-77: the stored capture time is the server's (a device clock is
      // easy to change and the photo is proof of a visit). The device time
      // is kept beside it for reference only.
      try {
        await docRef.set(
          capturedPhotoWriteData(
            model,
            legacyUrl: legacyUrl,
            timeTrusted: timeTrusted,
            watermarkFailed: watermarkFailed,
            altitude: altitude,
            locationAccuracy: locationAccuracy,
            locationMocked: locationMocked,
          ),
        );
      } on FirebaseException catch (e) {
        // TAS-554: a second write on the same id is an update, which the
        // rules refuse. If an earlier try (timed out, or a sync running at
        // the same time) already wrote this photo, that is a success.
        if (e.code != 'permission-denied' ||
            !await capturedPhotoAlreadyWritten(
              docRef,
              delegateUID: delegateUID,
              photoPath: photoPath,
            )) {
          rethrow;
        }
      }
      return model;
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في رفع الصورة وتسجيلها في النظام.');
    }
  }

  @override
  Future<List<CapturedPhotoModel>> getCapturedPhotos({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
  }) async {
    try {
      final snapshot = await firestore
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .doc(companyUID)
          .collection('photo_permissions')
          .doc(permissionId)
          .collection('captured_photos')
          // TAS-73: the rules decide a captured_photos list only through the
          // collection-group rule, which must prove the tenant from the
          // query. Company + organization equality covers company staff,
          // org-scoped staff and delegates; sort on the client so no
          // composite index is needed.
          .where('companyUID', isEqualTo: companyUID)
          .where('organizationUID', isEqualTo: organizationUID)
          .getResilient(timeout: const Duration(seconds: 6));

      final photos = snapshot.docs
          .map((doc) => CapturedPhotoModel.fromFirestore(doc))
          .toList();
      photos.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
      return photos;
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في جلب الصور المسجلة للإذن.');
    } catch (e) {
      debugPrint('Error fetching captured photos: $e');
      throw const ServerFailure('فشل في جلب الصور المسجلة للإذن.');
    }
  }

  @override
  Future<List<CapturedPhotoModel>> getDelegateCapturedPhotos({
    required String delegateUID,
  }) async {
    try {
      // TAS-73: no unfiltered collection-group fallback; the rules deny it.
      // delegateUID equality has its own collection-group single-field index.
      final snapshot = await firestore
          .collectionGroup('captured_photos')
          .where('delegateUID', isEqualTo: delegateUID)
          .getResilient();

      final docs = snapshot.docs
          .map((doc) => CapturedPhotoModel.fromFirestore(doc))
          .toList();

      docs.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
      return docs;
    } on FirebaseException catch (e, st) {
      debugPrint('Firestore Error in getDelegateCapturedPhotos: $e');
      // TAS-467: a known code gets its message, anything else a problem
      // number; never the raw `[code] message`.
      if (isClassifiedFirestoreCode(e.code)) {
        throwFirestoreFailure(e, 'فشل في جلب تقرير صور المندوب.');
      }
      throw unexpectedServerFailure(e, st, 'getDelegateCapturedPhotos');
    } catch (e, st) {
      debugPrint('Unexpected Error in getDelegateCapturedPhotos: $e');
      throw unexpectedServerFailure(e, st, 'getDelegateCapturedPhotos');
    }
  }

  @override
  Future<List<CapturedPhotoModel>> getCompanyCapturedPhotos({
    required String companyUID,
    String? organizationUID,
    String? branchName,
    int? limit,
  }) async {
    try {
      try {
        // TAS-73: company staff by company, org-scoped staff by organization,
        // global staff unfiltered (latest 200).
        Query query = capturedPhotosTenantQuery(
          firestore,
          companyUID: companyUID,
          organizationUID: organizationUID ?? '',
        );
        if (branchName != null &&
            branchName.trim().isNotEmpty &&
            branchName != 'all') {
          query = query.where('branchName', isEqualTo: branchName.trim());
        }
        final effectiveLimit = (limit != null && limit > 0)
            ? limit
            : (companyUID.isEmpty && (organizationUID ?? '').isEmpty
                  ? 200
                  : null);
        if (effectiveLimit != null) {
          query = query.limit(effectiveLimit);
        }
        final snapshot = await query.getResilient();

        final docs = snapshot.docs
            .map((doc) => CapturedPhotoModel.fromFirestore(doc))
            .toList();

        docs.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
        return docs;
      } on FirebaseException catch (e) {
        if (e.code == 'failed-precondition') {
          debugPrint(
            'Company captured photos index missing/building, fetching collectionGroup with limit and filtering locally in Dart',
          );
          // Same tenant filter as above (an unfiltered list is denied);
          // only the branch filter moves to the client.
          Query fallbackQuery = capturedPhotosTenantQuery(
            firestore,
            companyUID: companyUID,
            organizationUID: organizationUID ?? '',
          );
          if (limit != null && limit > 0) {
            fallbackQuery = fallbackQuery.limit(limit * 3);
          }
          final snapshot = await fallbackQuery.get();
          final docs = snapshot.docs
              .map((doc) => CapturedPhotoModel.fromFirestore(doc))
              .where(
                (photo) =>
                    (companyUID.isEmpty || photo.companyUID == companyUID) &&
                    (branchName == null ||
                        branchName.isEmpty ||
                        branchName == 'all' ||
                        photo.branchName.trim() == branchName.trim()),
              )
              .toList();
          docs.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
          if (limit != null && limit > 0 && docs.length > limit) {
            return docs.sublist(0, limit);
          }
          return docs;
        }
        rethrow;
      }
    } on FirebaseException catch (e, st) {
      debugPrint('Firestore Error in getCompanyCapturedPhotos: $e');
      // TAS-467: a known code gets its message, anything else a problem
      // number; never the raw `[code] message`.
      if (isClassifiedFirestoreCode(e.code)) {
        throwFirestoreFailure(e, 'فشل في جلب صور الشركة.');
      }
      throw unexpectedServerFailure(e, st, 'getCompanyCapturedPhotos');
    } catch (e, st) {
      debugPrint('Unexpected Error in getCompanyCapturedPhotos: $e');
      throw unexpectedServerFailure(e, st, 'getCompanyCapturedPhotos');
    }
  }

  @override
  Future<void> deleteCapturedPhoto({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required String photoId,
    required String photoUrl,
  }) async {
    try {
      // 1. Delete image from Storage if URL is available
      if (photoUrl.isNotEmpty) {
        try {
          await StorageMediaRef.refFor(storage, photoUrl)?.delete();
        } catch (e) {
          debugPrint('Error deleting image from storage using photoUrl: $e');
        }
      }

      // 2. Direct document deletion if path IDs are present
      bool deletedDirectly = false;
      if (organizationUID.isNotEmpty &&
          companyUID.isNotEmpty &&
          permissionId.isNotEmpty &&
          photoId.isNotEmpty) {
        try {
          final directDocRef = firestore
              .collection('organizations')
              .doc(organizationUID)
              .collection('companies')
              .doc(companyUID)
              .collection('photo_permissions')
              .doc(permissionId)
              .collection('captured_photos')
              .doc(photoId);

          final directDoc = await directDocRef.get();
          if (directDoc.exists) {
            final storedUrl = StorageMediaRef.pick(
              path: directDoc.data()?['photoPath'],
              url: directDoc.data()?['photoUrl'],
            );
            if (photoUrl.isEmpty && storedUrl.isNotEmpty) {
              try {
                await StorageMediaRef.refFor(storage, storedUrl)?.delete();
              } catch (_) {}
            }
            await directDocRef.delete();
            deletedDirectly = true;
          }
        } catch (e) {
          debugPrint('Direct doc deletion attempt: $e');
        }
      }

      // 3. Fallback: Search across collectionGroup if not deleted directly
      if (!deletedDirectly && photoId.isNotEmpty) {
        final snapshot = await firestore
            .collectionGroup('captured_photos')
            .where(FieldPath.documentId, isEqualTo: photoId)
            .get();

        for (var doc in snapshot.docs) {
          try {
            final storedUrl = StorageMediaRef.pick(
              path: doc.data()['photoPath'],
              url: doc.data()['photoUrl'] ?? doc.data()['imageUrl'],
            );
            if (storedUrl.isNotEmpty) {
              await StorageMediaRef.refFor(storage, storedUrl)?.delete();
            }
          } catch (e) {
            debugPrint('Error deleting image from storage: $e');
          }
          await doc.reference.delete();
        }

        // Also check if stored by uid field
        if (snapshot.docs.isEmpty) {
          final uidSnapshot = await firestore
              .collectionGroup('captured_photos')
              .where('uid', isEqualTo: photoId)
              .get();

          for (var doc in uidSnapshot.docs) {
            try {
              final storedUrl = StorageMediaRef.pick(
                path: doc.data()['photoPath'],
                url: doc.data()['photoUrl'] ?? doc.data()['imageUrl'],
              );
              if (storedUrl.isNotEmpty) {
                await StorageMediaRef.refFor(storage, storedUrl)?.delete();
              }
            } catch (_) {}
            await doc.reference.delete();
          }
        }
      }
    } on FirebaseException catch (e, st) {
      debugPrint('Firestore Error in deleteCapturedPhoto: $e');
      // TAS-467: a known code gets its message, anything else a problem
      // number; never the raw `[code] message`.
      if (isClassifiedFirestoreCode(e.code)) {
        throwFirestoreFailure(e, 'فشل في حذف الصورة.');
      }
      throw unexpectedServerFailure(e, st, 'deleteCapturedPhoto');
    } catch (e, st) {
      debugPrint('Unexpected Error in deleteCapturedPhoto: $e');
      throw unexpectedServerFailure(e, st, 'deleteCapturedPhoto');
    }
  }

  @override
  Future<void> deletePermission({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
  }) async {
    try {
      // 1. Delete all captured photos under this permission from Storage and Firestore
      QuerySnapshot<Map<String, dynamic>> photosSnapshot;
      if (organizationUID.isNotEmpty && companyUID.isNotEmpty) {
        photosSnapshot = await firestore
            .collection('organizations')
            .doc(organizationUID)
            .collection('companies')
            .doc(companyUID)
            .collection('photo_permissions')
            .doc(permissionId)
            .collection('captured_photos')
            .get();
      } else {
        photosSnapshot = await firestore
            .collectionGroup('captured_photos')
            .where('permissionId', isEqualTo: permissionId)
            .get();
      }

      for (var doc in photosSnapshot.docs) {
        try {
          final imageUrl = StorageMediaRef.pick(
            path: doc.data()['photoPath'],
            url: doc.data()['photoUrl'],
          );
          if (imageUrl.isNotEmpty) {
            await StorageMediaRef.refFor(storage, imageUrl)?.delete();
          }
        } catch (e) {
          debugPrint(
            'Error deleting photo image from storage during permission deletion: $e',
          );
        }
        await doc.reference.delete();
      }

      // 2. Delete the permission document
      if (organizationUID.isNotEmpty && companyUID.isNotEmpty) {
        await firestore
            .collection('organizations')
            .doc(organizationUID)
            .collection('companies')
            .doc(companyUID)
            .collection('photo_permissions')
            .doc(permissionId)
            .delete();
      } else {
        final permSnapshot = await firestore
            .collectionGroup('photo_permissions')
            .where(FieldPath.documentId, isEqualTo: permissionId)
            .get();
        for (var doc in permSnapshot.docs) {
          await doc.reference.delete();
        }
      }
    } on FirebaseException catch (e) {
      debugPrint('Firestore Error in deletePermission: $e');
      throwFirestoreFailure(e, 'فشل في حذف إذن التصوير.');
    } catch (e, st) {
      debugPrint('Unexpected Error in deletePermission: $e');
      throw unexpectedServerFailure(e, st, 'deletePermission');
    }
  }

  @override
  Future<void> updatePermissionBranches({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required List<String> branchIds,
    required List<String> branchNames,
  }) async {
    try {
      final docRef = firestore
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .doc(companyUID)
          .collection('photo_permissions')
          .doc(permissionId);

      await docRef.update({
        'branchIds': branchIds,
        'branchNames': branchNames,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في تعديل فروع إذن التصوير.');
    } catch (e, st) {
      debugPrint('Unexpected Error in updatePermissionBranches: $e');
      throw unexpectedServerFailure(e, st, 'updatePermissionBranches');
    }
  }

  @override
  Future<void> updatePermissionDates({
    required String organizationUID,
    required String companyUID,
    required String permissionId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      if (organizationUID.isNotEmpty && companyUID.isNotEmpty) {
        final docRef = firestore
            .collection('organizations')
            .doc(organizationUID)
            .collection('companies')
            .doc(companyUID)
            .collection('photo_permissions')
            .doc(permissionId);

        await docRef.update({
          'startDate': Timestamp.fromDate(startDate),
          'endDate': Timestamp.fromDate(endDate),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      // Fallback search in collectionGroup if org/company was missing
      final q = await firestore
          .collectionGroup('photo_permissions')
          .where(FieldPath.documentId, isEqualTo: permissionId)
          .limit(1)
          .get();
      if (q.docs.isNotEmpty) {
        await q.docs.first.reference.update({
          'startDate': Timestamp.fromDate(startDate),
          'endDate': Timestamp.fromDate(endDate),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } on FirebaseException catch (e) {
      throwFirestoreFailure(e, 'فشل في تعديل تاريخ صلاحية إذن التصوير.');
    } catch (e, st) {
      debugPrint('Unexpected Error in updatePermissionDates: $e');
      throw unexpectedServerFailure(e, st, 'updatePermissionDates');
    }
  }
}

/// TAS-73: the tenant filter a `captured_photos` collection-group list needs
/// so the rules can prove access from the query. Company staff filter by
/// company, org-scoped staff (no companyUID) by organization; only global
/// staff (neither) list unfiltered.
Query capturedPhotosTenantQuery(
  FirebaseFirestore firestore, {
  required String companyUID,
  required String organizationUID,
}) {
  return _tenantQuery(
    firestore.collectionGroup('captured_photos'),
    companyUID: companyUID,
    organizationUID: organizationUID,
  );
}

/// TAS-73: same as [capturedPhotosTenantQuery] for `photo_permissions`.
Query<Map<String, dynamic>> photoPermissionsTenantQuery(
  FirebaseFirestore firestore, {
  required String companyUID,
  required String organizationUID,
}) {
  return _tenantQuery(
    firestore.collectionGroup('photo_permissions'),
    companyUID: companyUID,
    organizationUID: organizationUID,
  );
}

Query<Map<String, dynamic>> _tenantQuery(
  Query<Map<String, dynamic>> query, {
  required String companyUID,
  required String organizationUID,
}) {
  final company = companyUID.trim();
  final org = organizationUID.trim();
  if (company.isNotEmpty) return query.where('companyUID', isEqualTo: company);
  if (org.isNotEmpty) return query.where('organizationUID', isEqualTo: org);
  return query;
}

/// TAS-73: the organization to filter photo lists by. Global staff (super
/// admin, technical support) list across organizations; everyone else is
/// held to their own organization.
String photoListOrgScope(UserRole role, String organizationUID) {
  if (role == UserRole.superAdmin || role == UserRole.technicalSupport) {
    return '';
  }
  return organizationUID;
}

/// TAS-554: a new fixed id for one photo, made once before its first try.
/// A uuid v4 is not guessable (a colleague cannot take the id first) and has
/// no `_`, which `storage.rules` `nameOwnedBySelf` needs after the uid.
String newCapturedPhotoId() => const Uuid().v4();

/// TAS-554: the Storage object name of a permission photo; the same on
/// every try of that photo.
String capturedPhotoFileName(String delegateUID, String photoId) =>
    'photo_${delegateUID}_$photoId.jpg';

/// TAS-629: the longest one photo's upload may take before it is cancelled
/// and the try fails (the queue then retries it). Long on purpose: a slow
/// network still finishes a photo; only a stuck task is cut.
const Duration kPhotoPutMaxDuration = Duration(minutes: 5);

/// TAS-629: waits for an upload task. Ends with an error (code `canceled`,
/// which the queue does not count) when the task reports `canceled` or an
/// error, or when [cap] passes (then the task is cancelled first). Before,
/// a task the SDK cancelled could leave the future pending for ever.
@visibleForTesting
Future<void> awaitUploadWithCap({
  required Future<void> completion,
  required Stream<TaskState> states,
  required Future<bool> Function() cancel,
  Duration cap = kPhotoPutMaxDuration,
}) async {
  final done = Completer<void>();
  FirebaseException canceled(String why) => FirebaseException(
    plugin: 'firebase_storage',
    code: 'canceled',
    message: why,
  );
  final sub = states.listen(
    (state) {
      if (state == TaskState.canceled && !done.isCompleted) {
        done.completeError(canceled('upload task canceled'));
      }
    },
    onError: (Object e) {
      if (!done.isCompleted) done.completeError(e);
    },
  );
  completion.then(
    (_) {
      if (!done.isCompleted) done.complete();
    },
    onError: (Object e) {
      if (!done.isCompleted) done.completeError(e);
    },
  );
  try {
    await done.future.timeout(cap);
  } on TimeoutException {
    try {
      await cancel();
    } catch (_) {}
    throw canceled('upload took longer than ${cap.inSeconds} s');
  } finally {
    await sub.cancel();
  }
}

/// TAS-641: the longest the "already uploaded?" metadata read may take.
const Duration kPhotoMetadataCap = Duration(seconds: 30);

/// TAS-629/641/645: how long a queued row stays held by the side uploading
/// it (`fg`: the camera's online try or the open app's sync; `bg`: the
/// Workmanager sync), written before the put by both. The other side leaves
/// the row alone until then. Longer than the slowest try (metadata read +
/// put + doc).
final Duration kPhotoOnlineClaim =
    kPhotoPutMaxDuration + const Duration(minutes: 3);

/// TAS-554 review: true when this photo's object is already in Storage and
/// was uploaded by [delegateUID] (an earlier try of the same photo);
/// `object-not-found` / `unauthorized` mean upload as usual. TAS-641: a read
/// that times out ([metadataCap]) or fails on the network ends the try with
/// `canceled` (not counted; the queue retries). It is NOT taken as "not
/// there": uploading over an object that may exist changes its token.
@visibleForTesting
Future<bool> capturedPhotoObjectUploaded(
  Reference ref,
  String delegateUID, {
  Duration metadataCap = kPhotoMetadataCap,
}) async {
  FirebaseException canceled(String why) => FirebaseException(
    plugin: 'firebase_storage',
    code: 'canceled',
    message: why,
  );
  final FullMetadata meta;
  try {
    meta = await ref.getMetadata().timeout(metadataCap);
  } on TimeoutException {
    throw canceled('metadata read took longer than ${metadataCap.inSeconds} s');
  } on FirebaseException catch (e) {
    // TAS-641 review: only a clear "not there" (or "not yours to read")
    // means upload. A network error (retry-limit-exceeded, unknown, ...)
    // may hide an existing object: end the try, the queue retries.
    if (e.code == 'object-not-found' || e.code == 'unauthorized') return false;
    debugPrint('capturedPhotoObjectUploaded: metadata read failed (${e.code})');
    throw canceled('metadata read failed');
  }
  final owner =
      meta.customMetadata?['delegateUid'] ?? meta.customMetadata?['userId'];
  return owner == delegateUID && (meta.size ?? 0) > 0;
}

/// TAS-554: after a refused write on [docRef], true when this photo was in
/// fact written before (same delegate, same object). The read comes from the
/// server; a refused read (the doc does not exist: delegates can only read
/// existing docs) means not written.
@visibleForTesting
Future<bool> capturedPhotoAlreadyWritten(
  DocumentReference<Map<String, dynamic>> docRef, {
  required String delegateUID,
  required String photoPath,
}) async {
  try {
    final snap = await docRef.get(const GetOptions(source: Source.server));
    final data = snap.data();
    return snap.exists &&
        data != null &&
        data['delegateUID'] == delegateUID &&
        data['photoPath'] == photoPath;
  } on FirebaseException {
    return false;
  }
}

/// TAS-77: what [PhotoPermissionRemoteDataSourceImpl.uploadPhoto] stores:
/// `capturedAt` is the server time, `deviceCapturedAt` the moment the photo
/// was taken (TAS-537: the model's `capturedAt`, not the upload time; the
/// rules accept a late upload only when it falls inside the permission).
/// `watermarkFailed` is written only when the stamp failed (audit only).
/// TAS-556: `timeTrusted` is always written (true or false), so a doc
/// without it was written by an older app version. It says whether
/// `deviceCapturedAt` came from the server's clock; the app writes it, so it
/// is for audit only.
/// TAS-42: [legacyUrl] is also written as `photoUrl` for app versions that
/// only read the URL (see [LegacyStorageUrls]).
Map<String, dynamic> capturedPhotoWriteData(
  CapturedPhotoModel model, {
  String? legacyUrl,
  required bool timeTrusted,
  bool watermarkFailed = false,
  double? altitude,
  double? locationAccuracy,
  bool locationMocked = false,
}) {
  final data = model.toFirestore();
  if (legacyUrl != null && legacyUrl.isNotEmpty) data['photoUrl'] = legacyUrl;
  data['deviceCapturedAt'] = data['capturedAt'];
  data['capturedAt'] = FieldValue.serverTimestamp();
  data['timeTrusted'] = timeTrusted;
  if (watermarkFailed) data['watermarkFailed'] = true;
  // TAS-1149: beside `location`, only when the phone gave them.
  if (data.containsKey('location')) {
    if (altitude != null) data['altitude'] = altitude;
    if (locationAccuracy != null) data['locationAccuracy'] = locationAccuracy;
    if (locationMocked) data['locationMocked'] = true;
  }
  return data;
}
