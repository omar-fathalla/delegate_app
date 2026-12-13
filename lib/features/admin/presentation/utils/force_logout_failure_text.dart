import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// The person's-language text for a failed force sign-out (TAS-871). Both
/// screens that call `forceLogoutDelegatePerson` show this and nothing else.
/// Only a real network failure says «check the internet»; anything unknown
/// gets the general failure text.
String forceLogoutFailureText(
  AppLocalizations l10n,
  ForceLogoutFailure failure,
) {
  switch (failure) {
    case ForceLogoutFailure.delegateNotFound:
      return l10n.supDelForceLogoutNotFound;
    case ForceLogoutFailure.notAllowed:
      return l10n.supDelForceLogoutNotAllowed;
    case ForceLogoutFailure.signInRequired:
      return l10n.supDelForceLogoutSignIn;
    case ForceLogoutFailure.invalidTarget:
      return l10n.supDelForceLogoutMissingData;
    case ForceLogoutFailure.serverRetry:
      return l10n.supDelForceLogoutRetry;
    case ForceLogoutFailure.network:
      return l10n.supDelForceLogoutNetwork;
    case ForceLogoutFailure.serviceMissing:
      return l10n.supDelForceLogoutServiceMissing;
    case ForceLogoutFailure.unknown:
      return l10n.supDelForceLogoutFailed;
  }
}
