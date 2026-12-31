import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/presentation/utils/storage_intent_failure_text.dart';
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
  _ => subscriptionSubmitFailureText(l10n, f),
};
