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
      return l10n.docReplaceErrNotAllowed;
    case 'out_of_scope':
      return l10n.docReplaceErrOutOfScope;
    case 'delegate_not_found':
      return l10n.docReplaceErrDelegateNotFound;
    case 'sign_in_required':
      return l10n.docReplaceErrSignInAgain;
    case 'missing_fields':
      return l10n.docReplaceErrMissingFields;
    case 'invalid_storage_path':
      return l10n.docReplaceErrInvalidPath;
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

/// An Arabic sentence from `privilegedReuploadDelegateDocument`: shown as is
/// in Arabic; in English a general text for its Functions code (the server
/// sends no reason code there yet, TAS-882 scope), else a problem number.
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
