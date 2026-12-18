import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/features/auth/data/datasources/totp_mfa.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Maps stable auth failure codes to the active locale.
///
/// Unknown codes keep the message already produced by the repository, which
/// is how older Arabic-only failures still surface.
String localizedAuthError(
  AppLocalizations l10n, {
  required String message,
  String? code,
}) {
  switch (code) {
    case 'invalid_credentials':
      return l10n.invalidLoginCredentials;
    // TAS-682: which field is wrong, in the delegate message words.
    case 'delegate_wrong_phone':
      return delegateMessageLine(l10n, DelegateMessage.wrongPhone);
    case 'delegate_wrong_national_id':
      return delegateMessageLine(l10n, DelegateMessage.wrongNationalId);
    case 'account_inactive':
      return l10n.delegateAccountInactive;
    case 'rate_limited':
      return l10n.tooManyLoginAttempts;
    case 'invalid_phone':
      return l10n.invalidMobileNumber;
    case 'invalid_national_id':
      return l10n.invalidNationalId;
    case 'unavailable':
      return l10n.loginTemporarilyUnavailable;
    // TAS-1035: App Check rejected the call; not the data, not the session.
    case 'app_check':
      return l10n.appCheckRejected;
    // TAS-896: the server links the login phone before the OTP step.
    case 'phone_linked_elsewhere':
      return l10n.loginOtpPhoneLinkedElsewhere;
    case 'otp_phone_unavailable':
      return l10n.loginOtpPhoneUnavailable;
    // TAS-746: raised while resolving the sign-in, before the TOTP form.
    case mfaUnsupportedCode:
      return l10n.mfaUnsupported;
    default:
      // TAS-449: newer codes (no network, slow network, unexpected) have a
      // delegate message; staff and web show its text in one line.
      final m = delegateMessageForAuthCode(code);
      if (m == null) return message;
      final t = delegateMessageText(
        l10n,
        m,
        problemCode: code == 'unexpected' ? message : null,
      );
      return '${t.title}. ${t.body}';
  }
}
