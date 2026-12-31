import 'package:delegate_app/l10n/app_localizations.dart';

/// Payload for the `sendStaffNotification` callable (TAS-216).
///
/// The server reads the sender's role, organization and company from
/// `users/{uid}`; this payload only says what to send and to whom. Keep the
/// target kinds in sync with `functions/src/send_staff_notification_logic.ts`.
Map<String, dynamic> buildSendStaffNotificationPayload({
  required String title,
  required String body,
  required String type,
  required String audience,
  required String role,
  required String? organizationUid,
  required String phone,
}) {
  final Map<String, dynamic> target;
  switch (audience) {
    case 'org':
      target = {'kind': 'org', 'organizationUID': organizationUid ?? ''};
      break;
    case 'role':
      target = {'kind': 'role', 'role': role};
      break;
    case 'user':
      target = {'kind': 'user', 'phone': phone.trim()};
      break;
    case 'all':
    default:
      target = {'kind': 'all'};
  }
  return {
    'title': title.trim(),
    'body': body.trim(),
    'type': type,
    'target': target,
  };
}

/// Message for a callable error `reason` (from HttpsError details), in the
/// app language.
String sendStaffNotificationErrorMessage(
  AppLocalizations l10n,
  String code,
  String? reason,
) {
  switch (reason) {
    case 'broadcast_global_only':
      return l10n.sndErrGlobalOnly;
    case 'type_not_allowed':
      return l10n.sndErrType;
    case 'out_of_scope':
      return l10n.sndErrScope;
    case 'delegate_not_allowed':
    case 'role_not_allowed':
    case 'no_scope':
    case 'no_profile':
      return l10n.sndErrRole;
    case 'not_found':
      return l10n.sndErrNotFound;
    case 'invalid_phone':
      return l10n.sndErrPhone;
    case 'too_many_recipients':
      return l10n.sndErrTooMany;
    case 'text_too_long':
      return l10n.sndErrTooLong;
  }
  if (code == 'permission-denied') return l10n.sndErrDenied;
  if (code == 'unauthenticated') return l10n.sndErrSignIn;
  return l10n.sndErrFailed;
}
