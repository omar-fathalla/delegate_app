import 'package:delegate_app/core/storage/storage_media.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';

/// The text to show for an edit result or error: the app-language string
/// for this file's own texts ([issue] set), else the server [message], else
/// [fallback] (TAS-754).
String delegateProfileEditText({
  required DelegateProfileEditIssue? issue,
  required String? message,
  required String fallback,
  required String imageUnreadable,
  required String imagesFailed,
  required String noChanges,
  required String textSavedImagesFailed,
}) {
  switch (issue) {
    case DelegateProfileEditIssue.imageUnreadable:
      return imageUnreadable;
    case DelegateProfileEditIssue.imagesFailed:
      return imagesFailed;
    case DelegateProfileEditIssue.noChanges:
      return noChanges;
    case DelegateProfileEditIssue.textSavedImagesFailed:
      return textSavedImagesFailed;
    case DelegateProfileEditIssue.failed:
      return fallback;
    case null:
      final text = message?.trim() ?? '';
      return text.isNotEmpty ? text : fallback;
  }
}

/// What went wrong (or right) in a delegate profile edit, for the screen to
/// show in the app language (TAS-754). [message] keeps the Arabic text for
/// callers that still show it as is.
enum DelegateProfileEditIssue {
  /// The picked photo had no bytes.
  imageUnreadable,

  /// A photo upload failed for a reason the server did not explain.
  imagesFailed,

  /// Nothing changed after the uploads failed.
  noChanges,

  /// Name or mobile saved, photos failed.
  textSavedImagesFailed,

  /// A call failed with no server message.
  failed,
}

class DelegateProfileEditException implements Exception {
  DelegateProfileEditException(this.message, {this.issue});
  final String message;

  /// Set when [message] is one of this file's own texts, null when it came
  /// from the server.
  final DelegateProfileEditIssue? issue;

  @override
  String toString() => message;
}

/// Strips raw HTTP / callable-code suffixes such as " [409]" from a message.
@visibleForTesting
String stripCallableErrorSuffix(String message) {
  return message
      .trim()
      .replaceAll(
        RegExp(r'\s*\[(?:\d{3}|[a-z][a-z0-9-]+)\]\s*$', caseSensitive: false),
        '',
      )
      .trim();
}

@visibleForTesting
String callableErrorMessage(
  FirebaseFunctionsException e, {
  String fallback = 'تعذر إتمام العملية. حاول مرة أخرى.',
}) {
  final message = stripCallableErrorSuffix(e.message ?? '');
  return message.isNotEmpty ? message : fallback;
}

class DelegateProfileSaveResult {
  const DelegateProfileSaveResult({
    required this.saved,
    this.imagesFailed = false,
    this.message,
    this.issue,
    this.intentReason,
    this.problemCode,
  });

  final bool saved;
  final bool imagesFailed;
  final String? message;

  /// Set when [message] is one of this file's own texts (TAS-754).
  final DelegateProfileEditIssue? issue;

  /// TAS-903: the upload intent was refused (one of the `kIntent*` codes);
  /// the screen shows it in the app language. [message] keeps the Arabic
  /// text for callers that still show it as is.
  final String? intentReason;

  /// The problem number of an unknown intent failure, if any.
  final String? problemCode;
}

/// Uploads any picked images, then saves profile fields. A failed image
/// upload does not drop name/phone changes from the same save.
///
/// TAS-331: [upload] returns the uploaded object's Storage path, and [edit]
/// receives paths (the callable stores them; the legacy URL is added by
/// [DelegateProfileEditRepository.editProfile] while the flag is on).
@visibleForTesting
Future<DelegateProfileSaveResult> saveDelegateProfileEdit({
  required Future<String> Function({
    required String delegateUid,
    required String kind,
    required XFile file,
  })
  upload,
  required Future<void> Function({
    String? fullName,
    String? phoneNumber,
    String? personalPhotoPath,
    String? nationalIdFrontPath,
    String? nationalIdBackPath,
  })
  edit,
  required String delegateUid,
  String? fullName,
  String? phoneNumber,
  XFile? personalPhoto,
  XFile? idFront,
  XFile? idBack,
}) async {
  String? imageError;
  DelegateProfileEditIssue? imageIssue;
  Future<String?> tryUpload(XFile? file, String kind) async {
    if (file == null) return null;
    try {
      return await upload(delegateUid: delegateUid, kind: kind, file: file);
    } on DelegateProfileEditException catch (e) {
      imageError = e.message;
      imageIssue = e.issue;
      return null;
    } catch (_) {
      imageError = 'تعذر رفع الصور. حاول مرة أخرى.';
      imageIssue = DelegateProfileEditIssue.imagesFailed;
      return null;
    }
  }

  final photoPath = await tryUpload(personalPhoto, 'profile');
  final frontPath = await tryUpload(idFront, 'national_id_front');
  final backPath = await tryUpload(idBack, 'national_id_back');

  final hasText =
      (fullName != null && fullName.isNotEmpty) ||
      (phoneNumber != null && phoneNumber.isNotEmpty);
  final hasImage = photoPath != null || frontPath != null || backPath != null;
  if (!hasText && !hasImage) {
    throw imageError != null
        ? DelegateProfileEditException(imageError!, issue: imageIssue)
        : DelegateProfileEditException(
            'لم يتم تغيير أي بيان.',
            issue: DelegateProfileEditIssue.noChanges,
          );
  }

  await edit(
    fullName: fullName,
    phoneNumber: phoneNumber,
    personalPhotoPath: photoPath,
    nationalIdFrontPath: frontPath,
    nationalIdBackPath: backPath,
  );

  if (imageError != null) {
    return DelegateProfileSaveResult(
      saved: true,
      imagesFailed: true,
      message: hasText
          ? 'تم حفظ الاسم ورقم الموبايل، وتعذر رفع الصور. حاول رفع الصور مرة أخرى.'
          : imageError,
      issue: hasText
          ? DelegateProfileEditIssue.textSavedImagesFailed
          : imageIssue,
    );
  }
  return const DelegateProfileSaveResult(
    saved: true,
    message: 'تم حفظ تعديلات المندوب في كل السلاسل.',
  );
}

class DelegateProfileEditRepository {
  DelegateProfileEditRepository({
    FirebaseFunctions? functions,
    FirebaseStorage? storage,
  }) : _functionsOverride = functions,
       _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFunctions? _functionsOverride;
  final FirebaseStorage _storage;

  FirebaseFunctions get _functions =>
      _functionsOverride ??
      FirebaseFunctions.instanceFor(region: 'us-central1');

  Future<String> uploadImage({
    required String delegateUid,
    required String kind,
    required XFile file,
  }) async {
    final safeKind = kind.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw DelegateProfileEditException(
        'تعذر قراءة الصورة.',
        issue: DelegateProfileEditIssue.imageUnreadable,
      );
    }
    final ref = _storage.ref(
      'delegate_documents/$delegateUid/${safeKind}_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.fullPath;
  }

  /// The legacy download URL for [path] while write_legacy_storage_urls is
  /// on, else null.
  Future<String?> _legacyUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    return LegacyStorageUrls.urlFor(_storage.ref(path));
  }

  Future<void> editProfile({
    required String companyUID,
    String? delegateUid,
    String? requestId,
    String? fullName,
    String? phoneNumber,
    String? personalPhotoPath,
    String? nationalIdFrontPath,
    String? nationalIdBackPath,
  }) async {
    // TAS-331: the callable stores the paths; the URLs only while the
    // legacy flag is on (older app versions read them).
    final personalPhotoURL = await _legacyUrl(personalPhotoPath);
    final nationalIdFrontUrl = await _legacyUrl(nationalIdFrontPath);
    final nationalIdBackUrl = await _legacyUrl(nationalIdBackPath);
    await _call('editDelegateProfile', {
      'companyUID': companyUID,
      if (delegateUid != null && delegateUid.isNotEmpty)
        'delegateUid': delegateUid,
      if (requestId != null && requestId.isNotEmpty) 'requestId': requestId,
      if (fullName != null && fullName.trim().isNotEmpty)
        'fullName': fullName.trim(),
      if (phoneNumber != null && phoneNumber.trim().isNotEmpty)
        'phoneNumber': phoneNumber.trim(),
      if (personalPhotoURL != null && personalPhotoURL.isNotEmpty)
        'personalPhotoURL': personalPhotoURL,
      if (nationalIdFrontUrl != null && nationalIdFrontUrl.isNotEmpty)
        'nationalIdFrontUrl': nationalIdFrontUrl,
      if (nationalIdBackUrl != null && nationalIdBackUrl.isNotEmpty)
        'nationalIdBackUrl': nationalIdBackUrl,
      if (personalPhotoPath != null && personalPhotoPath.isNotEmpty)
        'personalPhotoPath': personalPhotoPath,
      if (nationalIdFrontPath != null && nationalIdFrontPath.isNotEmpty)
        'nationalIdFrontPath': nationalIdFrontPath,
      if (nationalIdBackPath != null && nationalIdBackPath.isNotEmpty)
        'nationalIdBackPath': nationalIdBackPath,
    });
  }

  Future<DelegateProfileSaveResult> saveProfile({
    required String companyUID,
    String? delegateUid,
    String? requestId,
    String? fullName,
    String? phoneNumber,
    XFile? personalPhoto,
    XFile? idFront,
    XFile? idBack,
  }) async {
    final id = (delegateUid != null && delegateUid.isNotEmpty)
        ? delegateUid
        : (requestId ?? 'unknown');
    final hasImages =
        personalPhoto != null || idFront != null || idBack != null;
    if (hasImages && id != 'unknown') {
      final intent = await ensureStorageUploadIntentResult(
        functions: _functions,
        folderId: id,
        companyUID: companyUID,
        where: 'profileEdit',
      );
      final reason = intent.reason;
      if (reason != null) {
        return DelegateProfileSaveResult(
          saved: false,
          message: storageUploadIntentArabicText(reason),
          intentReason: reason,
          problemCode: intent.problemCode,
        );
      }
    }
    return saveDelegateProfileEdit(
      upload: uploadImage,
      edit:
          ({
            String? fullName,
            String? phoneNumber,
            String? personalPhotoPath,
            String? nationalIdFrontPath,
            String? nationalIdBackPath,
          }) {
            return editProfile(
              companyUID: companyUID,
              delegateUid: delegateUid,
              requestId: requestId,
              fullName: fullName,
              phoneNumber: phoneNumber,
              personalPhotoPath: personalPhotoPath,
              nationalIdFrontPath: nationalIdFrontPath,
              nationalIdBackPath: nationalIdBackPath,
            );
          },
      delegateUid: id,
      fullName: fullName,
      phoneNumber: phoneNumber,
      personalPhoto: personalPhoto,
      idFront: idFront,
      idBack: idBack,
    );
  }

  Future<String> submitNationalIdUpdate({
    required String companyUID,
    required String newNationalId,
    String? delegateUid,
    String? requestId,
  }) async {
    final data = await _call('submitNationalIdUpdate', {
      'companyUID': companyUID,
      'newNationalId': newNationalId.trim(),
      if (delegateUid != null && delegateUid.isNotEmpty)
        'delegateUid': delegateUid,
      if (requestId != null && requestId.isNotEmpty) 'requestId': requestId,
    });
    return (data['requestId'] ?? '').toString();
  }

  Future<void> reviewNationalIdUpdate({
    required String requestId,
    required bool approve,
    String? rejectionReason,
  }) async {
    await _call('reviewNationalIdUpdate', {
      'requestId': requestId,
      'approve': approve,
      if (rejectionReason != null && rejectionReason.trim().isNotEmpty)
        'rejectionReason': rejectionReason.trim(),
    });
  }

  /// TAS-534: approve or reject every pending document of a supervisor's
  /// `doc_reupload` request (super admin / technical support only).
  Future<void> reviewDocReuploadRequest({
    required String requestId,
    required bool approve,
    String? rejectionReason,
    String? lastUploadAt,
  }) async {
    await _call('reviewDocReuploadRequest', {
      'requestId': requestId,
      'approve': approve,
      // TAS-534 review: the server refuses when a newer file was added
      // after the reviewer opened the request.
      if (lastUploadAt != null && lastUploadAt.isNotEmpty)
        'lastUploadAt': lastUploadAt,
      if (rejectionReason != null && rejectionReason.trim().isNotEmpty)
        'rejectionReason': rejectionReason.trim(),
    });
  }

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> payload,
  ) async {
    try {
      final result = await _functions.httpsCallable(name).call(payload);
      final raw = result.data;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return {};
    } on FirebaseFunctionsException catch (e) {
      final serverText = stripCallableErrorSuffix(e.message ?? '');
      throw DelegateProfileEditException(
        callableErrorMessage(e),
        issue: serverText.isEmpty ? DelegateProfileEditIssue.failed : null,
      );
    } catch (e) {
      throw DelegateProfileEditException(
        'تعذر إتمام العملية. حاول مرة أخرى.',
        issue: DelegateProfileEditIssue.failed,
      );
    }
  }
}
