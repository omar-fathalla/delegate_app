import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/storage/storage_media.dart';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';

/// Signed-in delegate id (TAS-28: delegateId claim, else the Auth uid), or
/// null when Firebase is not initialised (unit tests).
String? _currentUid() => DelegateIdentity.current();

/// TAS-72: Storage already lets the signed-in user write its own
/// `delegate_documents/<uid>/` folder (`request.auth.uid == folderId`).
/// `ensureStorageUploadIntent` is staff-only and answers `caller_not_staff`
/// for a delegate, so it is only called when the caller does not own the
/// folder (a supervisor uploading for a delegate).
bool callerOwnsDocumentFolder(String folderId, {String? callerUid}) {
  final uid = (callerUid ?? _currentUid())?.trim() ?? '';
  return uid.isNotEmpty && uid == folderId.trim();
}

/// TAS-72 (a), decided by the user 2026-11-22: which `delegate_documents/`
/// folder a document re-upload for [profileUid] goes to.
///
/// A delegate signs in once (one auth uid) but can hold profiles in several
/// companies; its token lists them in `delegateIds`. Storage only lets the
/// caller write `delegate_documents/<auth.uid>/`, so when a delegate edits a
/// *secondary* profile the file goes to the caller's own folder: it is the
/// same person and the same ID card. The Firestore rules only check that the
/// stored URL matches the pending `documents` entry, not the folder.
/// Anyone else (staff uploading for a delegate) keeps [profileUid].
String chooseDelegateDocumentFolder({
  required String profileUid,
  required String callerUid,
  required String callerRole,
  required List<String> callerDelegateIds,
}) {
  final caller = callerUid.trim();
  final profile = profileUid.trim();
  if (caller.isEmpty || caller == profile) return profile;
  if (callerRole.trim().toLowerCase() == 'delegate' &&
      callerDelegateIds.map((e) => e.trim()).contains(profile)) {
    return caller;
  }
  return profile;
}

/// Reads the signed-in user's uid and token claims and applies
/// [chooseDelegateDocumentFolder]. Falls back to [profileUid] on any error.
Future<String> resolveDelegateDocumentFolder(String profileUid) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid == profileUid) return profileUid;
    final claims = (await user.getIdTokenResult()).claims ?? const {};
    final ids = claims['delegateIds'];
    // TAS-28: the caller's own folder is its delegate id (claim).
    final me =
        DelegateIdentity.fromClaims(uid: user.uid, claims: claims) ?? user.uid;
    if (me == profileUid) return profileUid;
    return chooseDelegateDocumentFolder(
      profileUid: profileUid,
      callerUid: me,
      callerRole: (claims['role'] ?? '').toString(),
      callerDelegateIds: ids is List
          ? ids.map((e) => e.toString()).toList()
          : const [],
    );
  } catch (_) {
    return profileUid;
  }
}

class SupervisorDocReuploadException implements Exception {
  SupervisorDocReuploadException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// User-facing message for profile document replace failures (intent / Storage / callable).
String supervisorDocReplaceErrorMessage(Object error, [StackTrace? stack]) {
  if (error is SupervisorDocReuploadException) {
    return error.message; // own text: built by this file
  }
  if (error is FirebaseException && error.plugin == 'firebase_storage') {
    return storageUploadErrorMessage(error, stack);
  }
  // TAS-451 review: the server's own Arabic reason is shown; English or
  // raw text goes to Crashlytics with a problem number (10.2).
  if (error is FirebaseFunctionsException) {
    return supervisorDocCallableMessage(error, stack);
  }
  return unexpectedProblemText(
    error,
    stack ?? StackTrace.current,
    'supervisorDocReplace',
  );
}

final _arabic = RegExp(r'[\u0600-\u06FF]');

/// Reasons the reupload / review callables send, in Arabic (TAS-451 review).
const _callableReasons = {
  'caller_not_staff': 'حسابك مش مسموحله يبدّل مستندات المناديب.',
  'out_of_scope': 'المندوب ده مش في نطاق شركتك، فمش هتقدر تبدّل مستنداته.',
  'delegate_not_found': 'المندوب ده مش موجود، أو اتمسح.',
  'sign_in_required': 'محتاج تسجّل دخول تاني.',
  'missing_fields': 'فيه بيانات ناقصة في الطلب. اقفل الشاشة وجرّب تاني.',
  'invalid_storage_path': 'الصورة اترفعت في مكان غلط. صوّرها وارفعها تاني.',
  'unknown_doc_type': 'نوع المستند ده مش معروف. حدّث التطبيق وجرّب تاني.',
  // TAS-451 review: decideSupervisorDocReupload reasons (decision.reason).
  'caller_not_supervisor': 'حسابك مش مسموحله يبدّل مستندات المناديب.',
  'delegate_not_active':
      'المندوب ده مش شغال دلوقتي (مستني مراجعة أو موقوف)، فمش هتقدر تبدّل مستنداته.',
  'self': 'مش هتقدر تبدّل مستنداتك من هنا.',
};

/// The text for a reupload / review callable error: the server's Arabic
/// text, a known reason in Arabic, or a problem number.
String supervisorDocCallableMessage(
  FirebaseFunctionsException e, [
  StackTrace? stack,
]) {
  final serverText = (e.message ?? '').trim();
  final known = _callableReasons[serverText];
  if (known != null) return known;
  if (_arabic.hasMatch(serverText)) return serverText;
  return unexpectedProblemText(
    e,
    stack ?? StackTrace.current,
    'supervisorDocReupload',
  );
}

/// Storage codes that mean the network, not us (9.1).
const _networkStorageCodes = {
  'retry-limit-exceeded',
  'network-request-failed',
  'unavailable',
};

/// Storage path for a supervisor/delegate document JPEG under [delegateUid].
String delegateDocumentStoragePath({
  required String delegateUid,
  required String docType,
  int? timestampMs,
}) {
  final ts = timestampMs ?? DateTime.now().millisecondsSinceEpoch;
  return 'delegate_documents/$delegateUid/${docType}_$ts.jpg';
}

/// Ensures upload intent, then writes [file] to [storagePath]. Used before
/// client Firestore merges and before [SupervisorDelegateDocReuploadRemote.reupload].
///
/// TAS-331: [storagePath] is what gets stored (`<field>Path`). The returned
/// value is the legacy download URL, '' when `write_legacy_storage_urls` is
/// off.
Future<String> uploadDelegateDocumentFile({
  required String folderId,
  required String companyUID,
  required String storagePath,
  required File file,
  FirebaseFunctions? functions,
  FirebaseStorage? storage,
  Future<String?> Function({
    required String folderId,
    required String companyUID,
    FirebaseFunctions? functions,
  })?
  ensureIntent,
  String? callerUid,
}) async {
  if (!callerOwnsDocumentFolder(folderId, callerUid: callerUid)) {
    final intentError = await (ensureIntent ?? _defaultEnsureIntent)(
      folderId: folderId,
      companyUID: companyUID,
      functions: functions,
    );
    if (intentError != null) {
      throw SupervisorDocReuploadException(intentError);
    }
  }
  try {
    final ref = (storage ?? FirebaseStorage.instance).ref(storagePath);
    final task = await ref.putFile(
      file,
      SettableMetadata(contentType: 'image/jpeg'),
    );
    return await LegacyStorageUrls.urlFor(task.ref) ?? '';
  } on FirebaseException catch (e, st) {
    throw SupervisorDocReuploadException(storageUploadErrorMessage(e, st));
  }
}

String storageUploadErrorMessage(FirebaseException e, [StackTrace? stack]) {
  if (e.plugin != 'firebase_storage') {
    return supervisorDocReplaceErrorMessage(e, stack);
  }
  if (e.code == 'canceled') return 'تم إلغاء رفع المستند.';
  // TAS-451 (9.1): only real network codes say «check the internet».
  if (_networkStorageCodes.contains(e.code)) {
    return 'الصورة ماترفعتش. اتأكد من النت وجرّب تاني';
  }
  // TAS-451 (9.2) and any other code: our side. The code goes to
  // Crashlytics with a problem number so support can find it.
  return unexpectedProblemText(e, stack ?? StackTrace.current, 'storageUpload');
}

Future<String> _uploadAfterIntent({
  required String folderId,
  required String companyUID,
  required String path,
  required File file,
  required Future<String> Function(String path, File file) uploadFile,
  Future<String?> Function({
    required String folderId,
    required String companyUID,
    FirebaseFunctions? functions,
  })?
  ensureIntent,
}) async {
  final intentError = await (ensureIntent ?? _defaultEnsureIntent)(
    folderId: folderId,
    companyUID: companyUID,
  );
  if (intentError != null) {
    throw SupervisorDocReuploadException(intentError);
  }
  return uploadFile(path, file);
}

Future<String?> _defaultEnsureIntent({
  required String folderId,
  required String companyUID,
  FirebaseFunctions? functions,
}) => ensureStorageUploadIntent(
  folderId: folderId,
  companyUID: companyUID,
  functions: functions,
);

/// Server-side supervisor active→pending document replace (Mohamed 2026-11-15).
class SupervisorDelegateDocReuploadRemote {
  SupervisorDelegateDocReuploadRemote({
    FirebaseFunctions? functions,
    FirebaseStorage? storage,
  }) : _functions =
           functions ?? FirebaseFunctions.instanceFor(region: 'us-central1'),
       _storage = storage;

  final FirebaseFunctions _functions;
  final FirebaseStorage? _storage;

  Future<void> reupload({
    required String uid,
    required String organizationUID,
    required String companyUID,
    required String docType,
    required String newUrl,
    String? newPath,
  }) async {
    try {
      await _functions
          .httpsCallable('supervisorReuploadDelegateDocument')
          .call({
            'uid': uid,
            'organizationUID': organizationUID,
            'companyUID': companyUID,
            'docType': docType,
            'newUrl': newUrl,
            if (newPath != null && newPath.isNotEmpty) 'newPath': newPath,
          });
    } on FirebaseFunctionsException catch (e, st) {
      // TAS-451 review: known server reasons become Arabic text; anything
      // else (English) gets a problem number. Never the raw code.
      throw SupervisorDocReuploadException(
        supervisorDocCallableMessage(e, st),
      );
    } catch (_) {
      throw SupervisorDocReuploadException(
        'تعذر تحديث المستند على الخادم. حاول مرة أخرى.',
      );
    }
  }

  /// Intent → Storage upload → supervisor callable (active→pending doc replace).
  Future<void> replaceWithFile({
    required String uid,
    required String organizationUID,
    required String companyUID,
    required String docType,
    required File file,
    Future<String?> Function({
      required String folderId,
      required String companyUID,
      FirebaseFunctions? functions,
    })?
    ensureIntent,
    Future<String> Function(String path, File file)? uploadFile,
  }) async {
    final path = delegateDocumentStoragePath(
      delegateUid: uid,
      docType: docType,
    );
    final newUrl = uploadFile != null
        ? await _uploadAfterIntent(
            folderId: uid,
            companyUID: companyUID,
            path: path,
            file: file,
            ensureIntent: ensureIntent,
            uploadFile: uploadFile,
          )
        : await uploadDelegateDocumentFile(
            folderId: uid,
            companyUID: companyUID,
            storagePath: path,
            file: file,
            functions: _functions,
            storage: _storage,
            ensureIntent: ensureIntent,
          );
    await reupload(
      uid: uid,
      organizationUID: organizationUID,
      companyUID: companyUID,
      docType: docType,
      newUrl: newUrl,
      newPath: path,
    );
  }
}

/// Server-side SA / technical support approved document replace.
class PrivilegedDelegateDocReuploadRemote {
  PrivilegedDelegateDocReuploadRemote({
    FirebaseFunctions? functions,
    FirebaseStorage? storage,
  }) : _functions =
           functions ?? FirebaseFunctions.instanceFor(region: 'us-central1'),
       _storage = storage;

  final FirebaseFunctions _functions;
  final FirebaseStorage? _storage;

  Future<void> reviewDocument({
    required String uid,
    required String organizationUID,
    required String companyUID,
    required String docType,
    required bool approve,
    String? rejectionReason,
  }) async {
    try {
      await _functions
          .httpsCallable('privilegedReuploadDelegateDocument')
          .call({
            'uid': uid,
            'organizationUID': organizationUID,
            'companyUID': companyUID,
            'docType': docType,
            'approve': approve,
            if (rejectionReason != null && rejectionReason.isNotEmpty)
              'rejectionReason': rejectionReason,
          });
    } on FirebaseFunctionsException catch (e, st) {
      // TAS-451 review: known server reasons become Arabic text; anything
      // else (English) gets a problem number. Never the raw code.
      throw SupervisorDocReuploadException(
        supervisorDocCallableMessage(e, st),
      );
    } catch (_) {
      throw SupervisorDocReuploadException(
        'تعذر تحديث حالة المستند على الخادم. حاول مرة أخرى.',
      );
    }
  }

  Future<void> reupload({
    required String uid,
    required String organizationUID,
    required String companyUID,
    required String docType,
    required String newUrl,
    String? newPath,
  }) async {
    try {
      await _functions
          .httpsCallable('privilegedReuploadDelegateDocument')
          .call({
            'uid': uid,
            'organizationUID': organizationUID,
            'companyUID': companyUID,
            'docType': docType,
            'newUrl': newUrl,
            if (newPath != null && newPath.isNotEmpty) 'newPath': newPath,
          });
    } on FirebaseFunctionsException catch (e, st) {
      // TAS-451 review: known server reasons become Arabic text; anything
      // else (English) gets a problem number. Never the raw code.
      throw SupervisorDocReuploadException(
        supervisorDocCallableMessage(e, st),
      );
    } catch (_) {
      throw SupervisorDocReuploadException(
        'تعذر تحديث المستند على الخادم. حاول مرة أخرى.',
      );
    }
  }

  Future<void> replaceWithFile({
    required String uid,
    required String organizationUID,
    required String companyUID,
    required String docType,
    required File file,
    Future<String?> Function({
      required String folderId,
      required String companyUID,
      FirebaseFunctions? functions,
    })?
    ensureIntent,
    Future<String> Function(String path, File file)? uploadFile,
  }) async {
    final path = delegateDocumentStoragePath(
      delegateUid: uid,
      docType: docType,
    );
    final newUrl = uploadFile != null
        ? await _uploadAfterIntent(
            folderId: uid,
            companyUID: companyUID,
            path: path,
            file: file,
            ensureIntent: ensureIntent,
            uploadFile: uploadFile,
          )
        : await uploadDelegateDocumentFile(
            folderId: uid,
            companyUID: companyUID,
            storagePath: path,
            file: file,
            functions: _functions,
            storage: _storage,
            ensureIntent: ensureIntent,
          );
    await reupload(
      uid: uid,
      organizationUID: organizationUID,
      companyUID: companyUID,
      docType: docType,
      newUrl: newUrl,
      newPath: path,
    );
  }
}
