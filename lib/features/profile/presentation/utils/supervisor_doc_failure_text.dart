import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/profile/data/datasources/supervisor_delegate_doc_reupload_remote.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// The person's-language text for a document replace / review failure on
/// the delegate profile (TAS-882, same pattern as TAS-826's
/// `delegateHoldFailureText`). [error] is whatever the replace path threw: a
/// [SupervisorDocReuploadException], or a raw Storage / Functions / other
/// error, which [supervisorDocFailure] turns into a reason first (errors with
/// no known reason go to Crashlytics with a problem number). A raw code is
/// never shown.
String supervisorDocFailureText(
  AppLocalizations l10n,
  Object error, [
  StackTrace? stack,
]) {
  final failure = supervisorDocFailure(error, stack);
  switch (failure.reason) {
    case 'caller_not_staff':
    case 'caller_not_supervisor':
    // TAS-902: the privileged callable's names for the same refusal.
    case 'caller_not_privileged_staff':
    case 'caller_not_found':
      return l10n.docReplaceErrNotAllowed;
    case 'out_of_scope':
      return l10n.docReplaceErrOutOfScope;
    case 'delegate_not_found':
      return l10n.docReplaceErrDelegateNotFound;
    case 'sign_in_required':
      return l10n.docReplaceErrSignInAgain;
    case 'missing_fields':
      return l10n.docReplaceErrMissingFields;
    // TAS-902: the Storage reasons, grouped like the server's sentences.
    case 'invalid_storage_path':
    case 'path_traversal':
    case 'wrong_delegate_folder':
    case 'url_path_mismatch':
      return l10n.docReplaceErrInvalidPath;
    case 'missing_url':
    case 'invalid_image_url':
    case 'invalid_storage_url':
      return l10n.docReplaceErrInvalidLink;
    case 'wrong_bucket':
      return l10n.docReplaceErrOtherBucket;
    case 'object_not_found':
      return l10n.docReplaceErrFileMissing;
    case 'delegate_not_editable':
      return l10n.docReplaceErrDelegateNotEditable;
    case 'rejection_reason_required':
      return l10n.docReplaceErrRejectionReasonRequired;
    case 'doc_not_found':
      return l10n.docReplaceErrDocNotFound;
    case 'already_approved':
      return l10n.docReplaceErrAlreadyApproved;
    case 'not_pending':
      return l10n.docReplaceErrStateChanged;
    case 'unknown_doc_type':
      return l10n.docReplaceErrUnknownDocType;
    case 'delegate_not_active':
      return l10n.docReplaceErrDelegateNotActive;
    case 'self':
      return l10n.docReplaceErrSelf;
    case kDocReplaceServerUpdateFailed:
      return l10n.docReplaceErrServerUpdate;
    case kDocReplaceReviewUpdateFailed:
      return l10n.docReplaceErrReviewUpdate;
    case kDocReplaceStorageCanceled:
      return l10n.docReplaceErrUploadCanceled;
    case kDocReplaceStorageNetwork:
      return l10n.docReplaceErrUploadNetwork;
    case kIntentFolderRequired:
      return l10n.docReplaceErrFolderRequired;
    case kIntentCompanyRequired:
      return l10n.docReplaceErrCompanyRequired;
    case kIntentOtherCompany:
      return l10n.docReplaceErrOtherCompanyFolder;
    case kIntentSignIn:
      return l10n.docReplaceErrSignInFirst;
    case kIntentTaskNotAllowed:
      return l10n.docReplaceErrTaskNotAllowed;
    case kIntentNoPermission:
      return l10n.docReplaceErrFolderNoPermission;
    case kIntentFailed:
      return l10n.docReplaceErrFolderFailed;
    case kDocReplaceServerText:
      return _serverText(l10n, failure, error, stack);
    case kDocReplaceUnexpected:
      final code = failure.problemCode;
      if (code != null) return l10n.docReplaceErrProblem(code);
  }
  // A reason this app version does not know (e.g. a newer server reason):
  // a problem number, never the reason itself.
  return l10n.docReplaceErrProblem(
    reportProblemCode(
      failure,
      stack ?? StackTrace.current,
      'supervisorDocFailureText',
    ),
  );
}

/// An Arabic sentence from `privilegedReuploadDelegateDocument` with no
/// reason this app knows (an older server, or a newer reason, TAS-902):
/// shown as is in Arabic; in English a general text for its Functions code,
/// else a problem number.
String _serverText(
  AppLocalizations l10n,
  SupervisorDocReuploadException failure,
  Object error,
  StackTrace? stack,
) {
  final text = failure.serverText ?? '';
  if (l10n.localeName.startsWith('ar') && text.isNotEmpty) return text;
  // The same code covers several server sentences (e.g. not-found is a
  // missing delegate or a missing document), so the texts stay neutral.
  switch (failure.functionsCode) {
    case 'permission-denied':
      return l10n.docReplaceErrServerDenied;
    case 'not-found':
      return l10n.docReplaceErrNotFound;
    case 'invalid-argument':
      return l10n.docReplaceErrInvalidInput;
    case 'failed-precondition':
      // Already reviewed, or no longer reviewable: an ordinary outcome
      // when two staff review the same document, not a problem number.
      return l10n.docReplaceErrStateChanged;
    case 'unauthenticated':
      return l10n.docReplaceErrSignInAgain;
  }
  return l10n.docReplaceErrProblem(
    reportProblemCode(
      error,
      stack ?? StackTrace.current,
      'supervisorDocReupload',
    ),
  );
}
