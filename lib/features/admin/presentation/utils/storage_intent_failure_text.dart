import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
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

/// TAS-903 / TAS-917: a subscription request failure as text in the app
/// language: an upload intent refusal (TAS-903) or a request refusal
/// ([SubscriptionSubmitFailure], TAS-917). Any other failure keeps its
/// message as before.
String subscriptionFailureText(AppLocalizations l10n, Failure failure) {
  if (failure is StorageIntentFailure) {
    return storageIntentFailureText(
      l10n,
      failure.reason,
      problemCode: failure.problemCode,
    );
  }
  if (failure is SubscriptionSubmitFailure) {
    return subscriptionSubmitFailureText(l10n, failure);
  }
  return failure.message;
}

/// TAS-917: the app-language text for each `kSubmit*` reason. The Arabic
/// ARB values are the repository's old texts, so Arabic does not change
/// (except an unexpected error, which shows a problem number, not `$e`).
String subscriptionSubmitFailureText(
  AppLocalizations l10n,
  SubscriptionSubmitFailure f,
) {
  final code = f.code ?? '';
  switch (f.reason) {
    case kSubmitDuplicateSameCompany:
      return l10n.subFailDuplicateSameCompany;
    case kSubmitDuplicateOtherCompany:
      final name = (f.companyName ?? '').trim();
      return name.isEmpty
          ? l10n.subFailDuplicateOtherCompany
          : l10n.subFailDuplicateOtherNamedCompany(name);
    case kSubmitDuplicatePhoneSameCompany:
      return l10n.subFailDuplicatePhoneSameCompany;
    case kSubmitDuplicatePhoneOtherCompany:
      final name = (f.companyName ?? '').trim();
      return name.isEmpty
          ? l10n.subFailDuplicatePhoneOtherCompany
          : l10n.subFailDuplicatePhoneOtherNamedCompany(name);
    case kSubmitOrgAdminNoCompany:
      return l10n.subFailOrgAdminNoCompany;
    case kSubmitNationalIdFormat:
      return l10n.subFailNationalIdFormat;
    case kSubmitNoCompany:
      return l10n.subFailNoCompany;
    case kSubmitRateLimited:
      return l10n.subFailRateLimited;
    case kSubmitDuplicateCheckFailed:
      return l10n.subFailDuplicateCheckFailed;
    case kSubmitReceiptCodeLength:
      return l10n.subFailReceiptCodeLength;
    case kSubmitReceiptImageMissing:
      return l10n.subFailReceiptImageMissing;
    case kSubmitInstaPayImageMissing:
      return l10n.subFailInstaPayImageMissing;
    case kSubmitReceiptCheckFailed:
      return l10n.subFailReceiptCheckFailed;
    case kSubmitReceiptCodeUsed:
      return l10n.subFailReceiptCodeUsed;
    case kSubmitChainUnavailable:
      return l10n.dsrFailChainUnavailable;
    case kSubmitSaveDenied:
      return l10n.subFailSaveDenied(code);
    case kSubmitSaveNetwork:
      return l10n.subFailSaveNetwork(code);
    case kSubmitSaveFailed:
      return code.isEmpty
          ? l10n.subFailSaveFailed
          : l10n.subFailSaveFailedCode(code);
    case kSubmitNetwork:
      return l10n.uploadIntentErrNetwork;
  }
  final problem = f.problemCode?.trim() ?? '';
  if (problem.isNotEmpty) return l10n.uploadIntentErrProblem(problem);
  // A reason this switch does not know yet: its own message, not a wrong one.
  return f.message;
}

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
