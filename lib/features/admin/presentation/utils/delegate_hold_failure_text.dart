import 'package:delegate_app/l10n/app_localizations.dart';

/// The person's-language text for a `setDelegateHold` failure [reason]
/// (TAS-826). Reasons come from `decideSetDelegateHold` /
/// `planHoldChange` in functions/src/holds.ts, `HoldApplyError` in
/// functions/src/holds_apply.ts, or a Firebase SDK error code. Any reason not
/// listed here (`invalid_target`, `note_required`, `unavailable`, `unknown`…)
/// gets the general failure text.
String delegateHoldFailureText(AppLocalizations l10n, String reason) {
  switch (reason) {
    case 'caller_not_allowed':
    case 'caller_not_staff':
    case 'permission-denied':
      return l10n.supDelHoldNoPermission;
    case 'out_of_scope':
      return l10n.supDelOutOfScope;
    case 'caller_inactive':
      return l10n.supDelHoldCallerInactive;
    case 'status_not_actionable':
      return l10n.supDelHoldStatusNotActionable;
    case 'hold_not_present':
      return l10n.supDelHoldMissing;
    case 'hold_not_allowed':
      return l10n.supDelHoldNotAllowed;
    case 'seeded_hold_not_allowed':
      // TAS-721: a legacy suspension with an unknown reason.
      return l10n.supDelHoldSeededNotAllowed;
    default:
      return l10n.supDelHoldFailed;
  }
}
