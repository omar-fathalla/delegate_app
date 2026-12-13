import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-903: the app-language text for a storage upload intent failure
/// ([reason] is one of the `kIntent*` codes). One helper for every caller:
/// the delegate profile edit, the subscription request, task images and the
/// document replace path (TAS-882). An unknown failure shows its problem
/// number when it has one; a raw code is never shown.
String storageIntentFailureText(
  AppLocalizations l10n,
  String reason, {
  String? problemCode,
}) {
  switch (reason) {
    case kIntentFolderRequired:
      return l10n.uploadIntentErrFolderRequired;
    case kIntentCompanyRequired:
      return l10n.uploadIntentErrCompanyRequired;
    case kIntentOtherCompany:
      return l10n.uploadIntentErrOtherCompany;
    case kIntentSignIn:
      return l10n.uploadIntentErrSignIn;
    // Cancelled task, not assigned, other chain, missing task: one text,
    // the callable's reasons are folded into one code (TAS-882).
    case kIntentTaskNotAllowed:
      return l10n.uploadIntentErrTaskNotAllowed;
    case kIntentNoPermission:
      return l10n.uploadIntentErrNoPermission;
    case kIntentNetwork:
      return l10n.uploadIntentErrNetwork;
  }
  final code = problemCode?.trim() ?? '';
  return code.isNotEmpty
      ? l10n.uploadIntentErrProblem(code)
      : l10n.uploadIntentErrFailed;
}

/// TAS-903: a subscription request failure as text: an upload intent
/// refusal in the app language, any other failure's message as before (the
/// other Arabic `ServerFailure`s of `submitSubscriptionRequest` are TAS-917).
String subscriptionFailureText(AppLocalizations l10n, Failure failure) =>
    failure is StorageIntentFailure
    ? storageIntentFailureText(
        l10n,
        failure.reason,
        problemCode: failure.problemCode,
      )
    : failure.message;

/// True for the `kIntent*` codes [storageIntentFailureText] knows.
bool isStorageIntentReason(String? reason) => const {
  kIntentFolderRequired,
  kIntentCompanyRequired,
  kIntentOtherCompany,
  kIntentSignIn,
  kIntentTaskNotAllowed,
  kIntentNoPermission,
  kIntentNetwork,
  kIntentFailed,
}.contains(reason);
