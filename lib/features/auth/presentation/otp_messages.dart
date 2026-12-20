import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/data/datasources/totp_mfa.dart';
import 'package:delegate_app/features/auth/domain/phone_otp.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-746: phone OTP and TOTP errors in the app language.
///
/// The data layer keeps its Arabic messages as a fallback; the screens show
/// these localized texts, picked by the stable failure kind or code.

/// Text for a [PhoneOtpLinkFailure]. [sending] is true while the SMS is
/// being sent: an unknown failure then means the code was not sent.
String localizedPhoneOtpFailure(
  AppLocalizations l10n,
  PhoneOtpLinkFailure failure, {
  bool sending = false,
}) {
  switch (failure) {
    case PhoneOtpLinkFailure.invalidCode:
      return l10n.phoneOtpInvalidCode;
    case PhoneOtpLinkFailure.expired:
      return l10n.phoneOtpExpired;
    case PhoneOtpLinkFailure.credentialAlreadyInUse:
      return l10n.phoneOtpAlreadyInUse;
    case PhoneOtpLinkFailure.notSignedIn:
      return l10n.phoneOtpNotSignedIn;
    case PhoneOtpLinkFailure.retrySignIn:
      return l10n.phoneOtpRetrySignIn;
    case PhoneOtpLinkFailure.other:
      return sending ? l10n.phoneOtpSendFailed : l10n.phoneOtpGeneric;
  }
}

/// Text for a TOTP check or enrollment failure, shared by [TotpCodeForm]
/// and the profile enrollment panel. Codes come from `totpErrorCode`.
/// Unknown codes show the generic text: the repository message is Arabic
/// only, so it would leak into the English app.
String localizedTotpError(AppLocalizations l10n, Failure? failure) {
  if (failure == null) return l10n.totpGenericError;
  if (failure is AuthFailure) {
    switch (failure.code) {
      case 'invalid_mfa_code':
        return l10n.totpInvalidCode;
      case 'mfa_session_expired':
        return l10n.totpSessionExpired;
      case 'requires_recent_login':
        return l10n.totpRecentLogin;
      case mfaUnsupportedCode:
        return l10n.mfaUnsupported;
      case totpUnverifiedEmailCode:
        return l10n.totpEmailUnverified;
      case 'verification_email_failed':
      case 'verification_email_throttled':
        return l10n.totpVerificationEmailFailed;
      case 'mfa_failed':
        return l10n.totpGenericError;
    }
  }
  return l10n.totpGenericError;
}
