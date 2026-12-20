// TAS-505: messages for a failed password change, shown inside the sheet /
// dialog (a snackbar from there lands under the modal and is hidden).
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../l10n/app_localizations.dart';

/// Where the message goes: on a field, or under the fields.
enum ChangePasswordErrorField { current, next, general }

/// A known failure raised by the change-password flow itself.
enum ChangePasswordFailure { noEmail, wrongCurrent, mfaUnsupported }

class ChangePasswordException implements Exception {
  const ChangePasswordException(this.failure);
  final ChangePasswordFailure failure;

  @override
  String toString() => 'ChangePasswordException(${failure.name})';
}

typedef ChangePasswordError = ({String text, ChangePasswordErrorField field});

/// The message for [error], or null for an unknown one (the caller shows a
/// problem number then, which also goes to Crashlytics). Known person-side
/// errors (wrong password, too many tries, no network) never do.
ChangePasswordError? changePasswordErrorFor(
  Object error,
  AppLocalizations l10n,
) {
  if (error is ChangePasswordException) {
    return switch (error.failure) {
      ChangePasswordFailure.wrongCurrent => (
        text: l10n.changePasswordWrongCurrent,
        field: ChangePasswordErrorField.current,
      ),
      ChangePasswordFailure.noEmail => (
        text: l10n.changePasswordNoEmail,
        field: ChangePasswordErrorField.general,
      ),
      ChangePasswordFailure.mfaUnsupported => (
        text: l10n.changePasswordMfaUnsupported,
        field: ChangePasswordErrorField.general,
      ),
    };
  }
  if (error is FirebaseAuthException) {
    switch (error.code) {
      // With email enumeration protection a wrong password is
      // invalid-credential; older projects say wrong-password.
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-mismatch':
      case 'user-not-found':
      case 'INVALID_LOGIN_CREDENTIALS':
        return (
          text: l10n.changePasswordWrongCurrent,
          field: ChangePasswordErrorField.current,
        );
      case 'weak-password':
        return (text: l10n.passwordMin6, field: ChangePasswordErrorField.next);
      case 'too-many-requests':
        return (
          text: l10n.changePasswordTooMany,
          field: ChangePasswordErrorField.general,
        );
      case 'network-request-failed':
        return (
          text: l10n.staffContactNoConnection,
          field: ChangePasswordErrorField.general,
        );
      case 'requires-recent-login':
      case 'user-token-expired':
        return (
          text: l10n.changePasswordSignInAgain,
          field: ChangePasswordErrorField.general,
        );
    }
  }
  return null;
}
