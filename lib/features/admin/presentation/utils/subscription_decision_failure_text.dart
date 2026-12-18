import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// The app-language text for a failed approve / reject of a subscription
/// request (TAS-838). A known [SubscriptionDecisionFailure.reason] gets its
/// own text. A server text (or any other failure) is shown as is in Arabic,
/// the language the server writes, and as [fallback] in other languages.
String subscriptionDecisionFailureText(
  AppLocalizations l10n,
  Failure failure, {
  required String fallback,
}) {
  if (failure is ApprovalFollowUpFailure) return l10n.dsrFailFollowUp;
  if (failure is SubscriptionDecisionFailure) {
    final known = _reasonText(l10n, failure.reason);
    if (known != null) return known;
  }
  return arabicServerTextOr(l10n, failure.message, fallback);
}

/// [serverText] when the app is in Arabic and the server sent one, else
/// [fallback] (TAS-838).
String arabicServerTextOr(
  AppLocalizations l10n,
  String? serverText,
  String fallback,
) {
  final text = serverText?.trim() ?? '';
  return l10n.localeName == 'ar' && text.isNotEmpty ? text : fallback;
}

String? _reasonText(AppLocalizations l10n, String reason) => switch (reason) {
      SubscriptionDecisionReason.renewalAutoApproved => l10n.dsrFailRenewalAuto,
      SubscriptionDecisionReason.paymentNotSettled =>
        l10n.dsrFailPaymentNotSettled,
      SubscriptionDecisionReason.chainUnavailable =>
        l10n.dsrFailChainUnavailable,
      SubscriptionDecisionReason.addOrgNeedsSubscription =>
        l10n.dsrFailAddOrgNeedsSubscription,
      SubscriptionDecisionReason.registerCompanyDenied =>
        l10n.dsrFailRegisterCompanyDenied,
      SubscriptionDecisionReason.approvalDenied => l10n.dsrFailApprovalDenied,
      SubscriptionDecisionReason.addOrgStaleId => l10n.dsrFailAddOrgStaleId,
      SubscriptionDecisionReason.followUpRetryFailed =>
        l10n.dsrFailFollowUpRetry,
      SubscriptionDecisionReason.approveFailed => l10n.dsrFailApprove,
      SubscriptionDecisionReason.rejectFailed => l10n.dsrFailReject,
      SubscriptionDecisionReason.companyDeductionFailed =>
        l10n.dsrFailCompanyDeduction,
      SubscriptionDecisionReason.deleteFailed => l10n.dsrFailDelete,
      SubscriptionDecisionReason.deleteRejectFailed =>
        l10n.dsrFailDeleteReject,
      SubscriptionDecisionReason.receiptCodeTaken =>
        l10n.subFailReceiptCodeUsed,
      SubscriptionDecisionReason.receiptCheckFailed =>
        l10n.subFailReceiptCheckFailed,
      _ => null,
    };
