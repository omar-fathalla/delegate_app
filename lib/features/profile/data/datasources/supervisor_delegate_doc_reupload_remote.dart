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

/// A document replace / review failure (TAS-882): a fixed [reason], never
/// display text. The screen turns it into the app language with
/// `supervisorDocFailureText` (presentation/utils).
///
/// Reasons: a known callable reason ([kSupervisorDocCallableReasons], or
/// [kPrivilegedDocCallableReasons] from `details.reason`, TAS-902), an
/// intent reason (`intent_*` from `ensureStorageUploadIntentReason`),
/// [kDocReplaceStorageCanceled], [kDocReplaceStorageNetwork],
/// [kDocReplaceServerUpdateFailed], [kDocReplaceReviewUpdateFailed],
/// [kDocReplaceServerText] (an Arabic sentence from the server, in
/// [serverText], with its [functionsCode]) or [kDocReplaceUnexpected] (with
/// the [problemCode] already sent to Crashlytics).
class SupervisorDocReuploadException implements Exception {
  SupervisorDocReuploadException(
    this.reason, {
    this.problemCode,
    this.serverText,
    this.functionsCode,
  });

  final String reason;
  final String? problemCode;
  final String? serverText;
  final String? functionsCode;

  /// For logs and Crashlytics only (includes the server's sentence so a
  /// problem number can be traced), never shown to the person.
  @override
  String toString() =>
      'SupervisorDocReuploadException($reason'
      '${problemCode == null ? '' : ', problem $problemCode'}'
      '${functionsCode == null ? '' : ', $functionsCode'}'
      '${serverText == null ? '' : ', server: $serverText'})';
}

const kDocReplaceStorageCanceled = 'storage_canceled';
const kDocReplaceStorageNetwork = 'storage_network';
const kDocReplaceServerUpdateFailed = 'server_update_failed';
const kDocReplaceReviewUpdateFailed = 'review_update_failed';
const kDocReplaceServerText = 'server_text';
const kDocReplaceUnexpected = 'unexpected';

/// Reasons the reupload / review callables send as their message
/// (TAS-451 review; decideSupervisorDocReupload reasons included).
const kSupervisorDocCallableReasons = {
  'caller_not_staff',
  'out_of_scope',
  'delegate_not_found',
  'sign_in_required',
  'missing_fields',
  'invalid_storage_path',
  'unknown_doc_type',
  'caller_not_supervisor',
  'delegate_not_active',
  'self',
};

/// Any error of the replace path as a [SupervisorDocReuploadException]
/// (TAS-882). Errors with no known reason go to Crashlytics with a problem
/// number ([reportProblemCode]); the raw text is never kept for display.
SupervisorDocReuploadException supervisorDocFailure(
  Object error, [
  StackTrace? stack,
]) {
  if (error is SupervisorDocReuploadException) return error;
  if (error is FirebaseFunctionsException) {
    return supervisorDocCallableFailure(error, stack);
  }
  if (error is FirebaseException && error.plugin == 'firebase_storage') {
    return storageUploadFailure(error, stack);
  }
  return SupervisorDocReuploadException(
    kDocReplaceUnexpected,
    problemCode: reportProblemCode(
      error,
      stack ?? StackTrace.current,
      'supervisorDocReplace',
    ),
  );
}

final _arabic = RegExp(r'[\u0600-\u06FF]');

/// `details.reason` codes `privilegedReuploadDelegateDocument` sends next to
/// its Arabic sentence (TAS-902). Names shared with the supervisor callable
/// ([kSupervisorDocCallableReasons]) mean the same thing.
const kPrivilegedDocCallableReasons = {
  'caller_not_found',
  'caller_not_privileged_staff',
  'delegate_not_editable',
  'rejection_reason_required',
  'doc_not_found',
  'already_approved',
  'not_pending',
  'object_not_found',
  // TAS-913: Storage could not be checked (temporary), "try again".
  'storage_check_failed',
  'missing_url',
  'invalid_image_url',
  'invalid_storage_url',
  'wrong_bucket',
  'path_traversal',
  'wrong_delegate_folder',
  'url_path_mismatch',
};

/// The `details.reason` of a callable error, when this app version knows it.
String? _knownDetailsReason(Object? details) {
  if (details is! Map) return null;
  final reason = details['reason'];
  if (reason is! String) return null;
  return kSupervisorDocCallableReasons.contains(reason) ||
          kPrivilegedDocCallableReasons.contains(reason)
      ? reason
      : null;
}

/// A reupload / review callable error: a known reason, the server's Arabic
/// sentence (shown as is in Arabic only), or a problem number.
///
/// TAS-902: a known `details.reason` comes first, in both languages. An
/// unknown one (a newer server) falls through to the message, so the Arabic
/// sentence and the per-code English text still apply; no `details` (an
/// older server) is the same path as before.
SupervisorDocReuploadException supervisorDocCallableFailure(
  FirebaseFunctionsException e, [
  StackTrace? stack,
]) {
  final serverText = (e.message ?? '').trim();
  final detailsReason = _knownDetailsReason(e.details);
  if (detailsReason != null) {
    return SupervisorDocReuploadException(
      detailsReason,
      functionsCode: e.code,
      serverText: serverText.isEmpty ? null : serverText,
    );
  }
  if (kSupervisorDocCallableReasons.contains(serverText)) {
    return SupervisorDocReuploadException(serverText, functionsCode: e.code);
  }
  if (_arabic.hasMatch(serverText)) {
    return SupervisorDocReuploadException(
      kDocReplaceServerText,
      serverText: serverText,
      functionsCode: e.code,
    );
  }
  return SupervisorDocReuploadException(
    kDocReplaceUnexpected,
    functionsCode: e.code,
    problemCode: reportProblemCode(
      e,
      stack ?? StackTrace.current,
      'supervisorDocReupload',
    ),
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
    // TAS-882: [ensureIntent] returns an intent reason code, not text.
    // TAS-903: the default path keeps an unknown failure's problem number.
    if (ensureIntent != null) {
      final intentReason = await ensureIntent(
        folderId: folderId,
        companyUID: companyUID,
        functions: functions,
      );
      if (intentReason != null) {
        throw SupervisorDocReuploadException(intentReason);
      }
    } else {
      final intent = await ensureStorageUploadIntentResult(
        folderId: folderId,
        companyUID: companyUID,
        functions: functions,
        where: 'docReplace',
      );
      final reason = intent.reason;
      if (reason != null) {
        throw SupervisorDocReuploadException(
          reason,
          problemCode: intent.problemCode,
        );
      }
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
    throw storageUploadFailure(e, st);
  }
}

/// A Storage upload error as a [SupervisorDocReuploadException] (TAS-882).
SupervisorDocReuploadException storageUploadFailure(
  FirebaseException e, [
  StackTrace? stack,
]) {
  if (e.plugin != 'firebase_storage') return supervisorDocFailure(e, stack);
  if (e.code == 'canceled') {
    return SupervisorDocReuploadException(kDocReplaceStorageCanceled);
  }
  // TAS-451 (9.1): only real network codes say «check the internet».
  if (_networkStorageCodes.contains(e.code)) {
    return SupervisorDocReuploadException(kDocReplaceStorageNetwork);
  }
  // TAS-451 (9.2) and any other code: our side. The code goes to
  // Crashlytics with a problem number so support can find it.
  return SupervisorDocReuploadException(
    kDocReplaceUnexpected,
    problemCode: reportProblemCode(
      e,
      stack ?? StackTrace.current,
      'storageUpload',
    ),
  );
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
  // TAS-882: [ensureIntent] returns an intent reason code, not text.
  if (ensureIntent != null) {
    final intentReason = await ensureIntent(
      folderId: folderId,
      companyUID: companyUID,
    );
    if (intentReason != null) {
      throw SupervisorDocReuploadException(intentReason);
    }
    return uploadFile(path, file);
  }
  // TAS-903: an unknown failure keeps its problem number for the screen.
  final intent = await ensureStorageUploadIntentResult(
    folderId: folderId,
    companyUID: companyUID,
    where: 'docReplace',
  );
  final reason = intent.reason;
  if (reason != null) {
    throw SupervisorDocReuploadException(
      reason,
      problemCode: intent.problemCode,
    );
  }
  return uploadFile(path, file);
}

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
      // TAS-451 review / TAS-882: a known reason, the server's Arabic
      // sentence or a problem number. Never the raw code.
      throw supervisorDocCallableFailure(e, st);
    } catch (_) {
      throw SupervisorDocReuploadException(kDocReplaceServerUpdateFailed);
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
      // TAS-451 review / TAS-882: a known reason, the server's Arabic
      // sentence or a problem number. Never the raw code.
      throw supervisorDocCallableFailure(e, st);
    } catch (_) {
      throw SupervisorDocReuploadException(kDocReplaceReviewUpdateFailed);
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
      // TAS-451 review / TAS-882: a known reason, the server's Arabic
      // sentence or a problem number. Never the raw code.
      throw supervisorDocCallableFailure(e, st);
    } catch (_) {
      throw SupervisorDocReuploadException(kDocReplaceServerUpdateFailed);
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
