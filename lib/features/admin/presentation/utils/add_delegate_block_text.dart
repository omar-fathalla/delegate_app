import 'package:delegate_app/features/admin/data/chain_duplicate_lookup.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-963: the app-language text that stops «إضافة مندوب» for a person
/// already known to the company. The Arabic ARB values are the old
/// `kDelegateRequestPendingMessage` / `kDelegateAlreadyInCompanyMessage`
/// texts, so Arabic does not change.
String addDelegateBlockText(
  AppLocalizations l10n,
  AddDelegateBlockReason reason,
) {
  return switch (reason) {
    AddDelegateBlockReason.pendingRequest => l10n.adfBlockPendingRequest,
    AddDelegateBlockReason.alreadyInCompany => l10n.adfBlockAlreadyInCompany,
  };
}

/// TAS-963: the app-language text for a failed duplicate check. Only
/// [DuplicateLookupFailure.lookupFailed] asks for a retry; identity
/// conflicts ask to review the national ID and phone, or to call support.
/// The Arabic ARB values are the old [DuplicateChainLookupException.message]
/// texts.
String duplicateLookupFailureText(
  AppLocalizations l10n,
  DuplicateLookupFailure reason,
) {
  return switch (reason) {
    DuplicateLookupFailure.lookupFailed => l10n.adfLookupFailed,
    DuplicateLookupFailure.multipleIdentities =>
      l10n.adfLookupMultipleIdentities,
    DuplicateLookupFailure.phoneWithoutNationalId =>
      l10n.adfLookupPhoneWithoutNationalId,
    DuplicateLookupFailure.phoneNationalIdMismatch =>
      l10n.adfLookupPhoneNationalIdMismatch,
  };
}
