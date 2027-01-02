import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/presentation/utils/storage_intent_failure_text.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// The app-language text of a failed send; reasons shared with the general
/// form keep its texts.
String fathallaFailureText(
  AppLocalizations l10n,
  SubscriptionSubmitFailure f,
) => switch (f.reason) {
  kFathallaMaintenance => l10n.fatMaintenance,
  kFathallaCompanyMissing => l10n.fatCompanyMissing,
  kFathallaUploadFailed => l10n.fatUploadFailed,
  kFathallaUnconfirmed => l10n.fatUnconfirmed,
  kFathallaOpenRequest => l10n.fatOpenRequest,
  kFathallaRequestClosed => l10n.fatRequestClosed,
  kFathallaNoAccess => l10n.fatNoAccess,
  kFathallaNothingNew => l10n.fatAlreadyChanged,
  kFathallaAlreadyThere => l10n.fatAlreadyThere,
  kFathallaNotActive => l10n.fatNotActive,
  kFathallaBadNationalId => l10n.fatBadNationalId,
  kFathallaBadPhone => l10n.fatBadPhone,
  kFathallaJustRemoved => l10n.fatJustRemoved,
  kFathallaOldAccount => l10n.fatOldAccount,
  kFathallaSentByOther => l10n.fatSentByOther,
  kFathallaFollowupUnconfirmed => l10n.fatFollowupUnconfirmed,
  // A staging upload that was not allowed.
  final r when r.startsWith('intent_') => storageIntentFailureText(
    l10n,
    r,
    problemCode: f.problemCode,
  ),
  _ => subscriptionSubmitFailureText(l10n, f),
};

/// The same on the follow-up screens, which keep no draft.
String fathallaFollowupFailureText(
  AppLocalizations l10n,
  SubscriptionSubmitFailure f,
) => f.reason == kFathallaMaintenance
    ? l10n.fatFollowupMaintenance
    : fathallaFailureText(l10n, f);
