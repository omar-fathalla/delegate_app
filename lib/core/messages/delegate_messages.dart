import 'dart:math';

import 'package:delegate_app/l10n/app_localizations.dart';

/// Every problem a delegate can hit has one message: what happened, why, and
/// what to do now, with a button when there is a fix (TAS-385, TAS-449).
///
/// This file only maps a cause to its message keys and buttons. The words
/// live in `lib/l10n/app_*.arb` (keys `delegateMsg…`), so Arabic and English
/// stay together and the data layer never builds text for the delegate.
/// The proposal and its numbers (1.1, 10.2…) are in
/// `USER-SCENARIOS/01-delegate-messages.md`.
enum DelegateMessage {
  /// 1.1: wrong phone or national ID, the server did not say which
  /// (unknown phone and national ID, or a server older than TAS-682).
  badCredentials,

  /// TAS-682: the national ID is right but this mobile number is not
  /// registered to it.
  wrongPhone,

  /// TAS-682: the mobile number is registered but the national ID is wrong.
  wrongNationalId,

  /// 1.2: too many wrong attempts.
  tooManyAttempts,

  /// 1.3: no internet while signing in.
  noInternet,

  /// 3.18: the server did not answer.
  serverDown,

  /// 10.3: timeout.
  slowNetwork,

  /// 1.4: the registration is still being reviewed (`pending`).
  pendingReview,

  /// 1.5: suspended by the administration (`admin_suspend`).
  suspended,

  /// 1.6: the company's subscription ended (`subscription_expired`).
  subscriptionExpired,

  /// 1.7: a new billing period started (`billing_cycle_reset`).
  billingCycleReset,

  /// 1.8: the registration was rejected.
  rejected,

  /// The account is not active and the reason is not known (old app data,
  /// or the server did not send one).
  accountStopped,

  /// TAS-1037: the delegate's account was deleted from every chain (no live
  /// copy is left on the server) while this session was open.
  removed,

  /// 1.10: the administration signed delegates out. An admin reason, when
  /// there is one, shows under the fixed title.
  signInAgain,

  /// TAS-875: a supervisor replaced the ID card, so the session closed and
  /// the card waits for the administration's review (server code
  /// `forceLogoutCode: id_card_changed`).
  idCardChanged,

  /// 2.4: the app could not read this phone's id.
  deviceUnreadable,

  /// 10.1: `permission-denied` anywhere.
  notAllowed,

  /// 10.2: anything else. Shows a short problem number that is also sent to
  /// Crashlytics with the raw error.
  unexpected,

  // TAS-451: attendance (section 3), tasks (6.3), profile (9).

  /// 3.3: location is off on the phone.
  locationOff,

  /// 3.4: the app may not read the location.
  locationDenied,

  /// 3.5: a fake-location app is running (the attempt is logged).
  fakeLocation,

  /// 3.8: still checked in at another branch (`branch`).
  activeElsewhere,

  /// 3.9: the same branch twice in one day.
  sameBranchToday,

  /// 3.10: already checked in at this branch.
  alreadyCheckedIn,

  /// 3.11: the scanned code is not a branch code.
  notBranchCode,

  /// 3.14: the branch (`branch`) has no location saved.
  branchLocationMissing,

  /// TAS-589: no network, and this branch's location is not saved on the
  /// phone yet (open the attendance screen once online).
  offlineBranchUnknown,

  /// TAS-589: a check-in saved on the phone (no network) is still open.
  offlineOpenSession,

  /// 3.19: attendance failed for an unknown reason (`code`: problem number).
  attendanceFailed,

  /// 6.3: a task update was not saved.
  taskUpdateFailed,

  /// 9.1: a document photo did not upload.
  docUploadFailed,

  /// 9.2: storage refused the document (our side).
  docStorageDenied,

  /// 5.4 (TAS-467): the camera's photos were neither uploaded nor saved.
  photoUploadFailed,
}

enum DelegateMessageAction {
  retry,
  contactSupervisor,
  contactSupport,
  signInAgain,
  ok,

  /// TAS-451: the phone's location switch (3.3).
  openLocationSettings,

  /// TAS-451: this app's permissions (3.4).
  openAppSettings,
}

class DelegateMessageText {
  const DelegateMessageText({
    required this.title,
    required this.body,
    required this.actions,
  });

  final String title;
  final String body;

  /// The main action last (it is drawn as the end button).
  final List<DelegateMessageAction> actions;
}

/// The words and buttons for [message] in the active locale.
///
/// [detail] replaces the body for [DelegateMessage.signInAgain] when the
/// administration wrote a reason (shown as written, under the fixed title).
/// [problemCode] is the short number in [DelegateMessage.unexpected].
DelegateMessageText delegateMessageText(
  AppLocalizations l,
  DelegateMessage message, {
  String? detail,
  String? problemCode,
  Map<String, String> args = const {},
}) {
  const retry = DelegateMessageAction.retry;
  const supervisor = DelegateMessageAction.contactSupervisor;
  const support = DelegateMessageAction.contactSupport;
  switch (message) {
    case DelegateMessage.badCredentials:
      return DelegateMessageText(
        title: l.delegateMsgBadCredentialsTitle,
        body: l.delegateMsgBadCredentialsBody,
        actions: const [support, retry],
      );
    // TAS-682: «كلّم المشرف» uses the supervisor cached on this phone, and
    // support on a new phone; the server never sends supervisor details here.
    case DelegateMessage.wrongPhone:
      return DelegateMessageText(
        title: l.delegateMsgWrongPhoneTitle,
        body: l.delegateMsgWrongPhoneBody,
        actions: const [supervisor, retry],
      );
    case DelegateMessage.wrongNationalId:
      return DelegateMessageText(
        title: l.delegateMsgWrongNationalIdTitle,
        body: l.delegateMsgWrongNationalIdBody,
        actions: const [supervisor, retry],
      );
    case DelegateMessage.tooManyAttempts:
      return DelegateMessageText(
        title: l.delegateMsgTooManyAttemptsTitle,
        body: l.delegateMsgTooManyAttemptsBody,
        actions: const [support],
      );
    case DelegateMessage.noInternet:
      return DelegateMessageText(
        title: l.delegateMsgNoInternetTitle,
        body: l.delegateMsgNoInternetBody,
        actions: const [retry],
      );
    case DelegateMessage.serverDown:
      return DelegateMessageText(
        title: l.delegateMsgServerDownTitle,
        body: l.delegateMsgServerDownBody,
        actions: const [retry],
      );
    case DelegateMessage.slowNetwork:
      return DelegateMessageText(
        title: l.delegateMsgSlowNetworkTitle,
        body: l.delegateMsgSlowNetworkBody,
        actions: const [retry],
      );
    case DelegateMessage.pendingReview:
      return DelegateMessageText(
        title: l.delegateMsgPendingReviewTitle,
        body: l.delegateMsgPendingReviewBody,
        actions: const [supervisor],
      );
    case DelegateMessage.suspended:
      return DelegateMessageText(
        title: l.delegateMsgSuspendedTitle,
        body: l.delegateMsgSuspendedBody,
        actions: const [supervisor],
      );
    case DelegateMessage.subscriptionExpired:
      return DelegateMessageText(
        title: l.delegateMsgSubscriptionExpiredTitle,
        body: l.delegateMsgSubscriptionExpiredBody,
        actions: const [supervisor],
      );
    case DelegateMessage.billingCycleReset:
      return DelegateMessageText(
        title: l.delegateMsgBillingCycleTitle,
        body: l.delegateMsgBillingCycleBody,
        actions: const [supervisor],
      );
    case DelegateMessage.rejected:
      return DelegateMessageText(
        title: l.delegateMsgRejectedTitle,
        body: l.delegateMsgRejectedBody,
        actions: const [supervisor],
      );
    case DelegateMessage.accountStopped:
      return DelegateMessageText(
        title: l.delegateMsgAccountStoppedTitle,
        body: l.delegateMsgAccountStoppedBody,
        actions: const [supervisor],
      );
    case DelegateMessage.removed:
      return DelegateMessageText(
        title: l.delegateMsgRemovedTitle,
        body: l.delegateMsgRemovedBody,
        actions: const [supervisor],
      );
    case DelegateMessage.signInAgain:
      final reason = detail?.trim() ?? '';
      return DelegateMessageText(
        title: l.delegateMsgSignInAgainTitle,
        body: reason.isEmpty ? l.delegateMsgSignInAgainBody : reason,
        actions: const [DelegateMessageAction.ok],
      );
    case DelegateMessage.idCardChanged:
      return DelegateMessageText(
        title: l.delegateMsgSignInAgainTitle,
        body: l.delegateMsgIdCardChangedBody,
        actions: const [DelegateMessageAction.ok],
      );
    case DelegateMessage.deviceUnreadable:
      return DelegateMessageText(
        title: l.delegateMsgDeviceUnreadableTitle,
        body: l.delegateMsgDeviceUnreadableBody,
        actions: const [support, retry],
      );
    case DelegateMessage.notAllowed:
      return DelegateMessageText(
        title: l.delegateMsgNotAllowedTitle,
        body: l.delegateMsgNotAllowedBody,
        actions: const [support, DelegateMessageAction.signInAgain],
      );
    case DelegateMessage.unexpected:
      return DelegateMessageText(
        title: l.delegateMsgUnexpectedTitle,
        body: l.delegateMsgUnexpectedBody(problemCode ?? '-'),
        actions: const [support, retry],
      );
    case DelegateMessage.locationOff:
      return DelegateMessageText(
        title: l.delegateMsgLocationOffTitle,
        body: l.delegateMsgLocationOffBody,
        actions: const [DelegateMessageAction.openLocationSettings],
      );
    case DelegateMessage.locationDenied:
      return DelegateMessageText(
        title: l.delegateMsgLocationDeniedTitle,
        body: l.delegateMsgLocationDeniedBody,
        actions: const [DelegateMessageAction.openAppSettings],
      );
    case DelegateMessage.fakeLocation:
      return DelegateMessageText(
        title: l.delegateMsgFakeLocationTitle,
        body: l.delegateMsgFakeLocationBody,
        actions: const [retry],
      );
    case DelegateMessage.activeElsewhere:
      final branch = args['branch'] ?? '';
      return DelegateMessageText(
        title: l.delegateMsgActiveElsewhereTitle(branch),
        body: l.delegateMsgActiveElsewhereBody(branch),
        actions: const [DelegateMessageAction.ok],
      );
    case DelegateMessage.sameBranchToday:
      return DelegateMessageText(
        title: l.delegateMsgSameBranchTodayTitle,
        body: l.delegateMsgSameBranchTodayBody,
        actions: const [supervisor],
      );
    case DelegateMessage.alreadyCheckedIn:
      return DelegateMessageText(
        title: l.delegateMsgAlreadyCheckedInTitle,
        body: l.delegateMsgAlreadyCheckedInBody,
        actions: const [DelegateMessageAction.ok],
      );
    case DelegateMessage.notBranchCode:
      return DelegateMessageText(
        title: l.delegateMsgNotBranchCodeTitle,
        body: l.delegateMsgNotBranchCodeBody,
        actions: const [retry],
      );
    case DelegateMessage.branchLocationMissing:
      return DelegateMessageText(
        title: l.delegateMsgBranchLocationMissingTitle,
        body: l.delegateMsgBranchLocationMissingBody(args['branch'] ?? ''),
        actions: const [supervisor],
      );
    case DelegateMessage.offlineBranchUnknown:
      return DelegateMessageText(
        title: l.delegateMsgOfflineBranchUnknownTitle,
        body: l.delegateMsgOfflineBranchUnknownBody,
        actions: const [supervisor],
      );
    case DelegateMessage.offlineOpenSession:
      return DelegateMessageText(
        title: l.delegateMsgOfflineOpenSessionTitle,
        body: l.delegateMsgOfflineOpenSessionBody,
        actions: const [DelegateMessageAction.ok],
      );
    case DelegateMessage.attendanceFailed:
      return DelegateMessageText(
        title: l.delegateMsgAttendanceFailedTitle,
        body: l.delegateMsgAttendanceFailedBody(
          problemCode ?? args['code'] ?? '-',
        ),
        actions: const [supervisor, retry],
      );
    case DelegateMessage.taskUpdateFailed:
      return DelegateMessageText(
        title: l.delegateMsgTaskUpdateFailedTitle,
        body: l.delegateMsgTaskUpdateFailedBody,
        actions: const [retry],
      );
    case DelegateMessage.docUploadFailed:
      return DelegateMessageText(
        title: l.delegateMsgDocUploadFailedTitle,
        body: l.delegateMsgDocUploadFailedBody,
        actions: const [retry],
      );
    case DelegateMessage.docStorageDenied:
      return DelegateMessageText(
        title: l.delegateMsgDocStorageDeniedTitle,
        body: l.delegateMsgDocStorageDeniedBody,
        actions: const [support],
      );
    case DelegateMessage.photoUploadFailed:
      return DelegateMessageText(
        title: l.delegateMsgPhotoUploadFailedTitle,
        body: l.delegateMsgPhotoUploadFailedBody(
          problemCode ?? args['code'] ?? '-',
        ),
        actions: const [support, retry],
      );
  }
}

/// [message] in one line (title. body), for a snackbar next to a card that
/// already has the fix button (TAS-451, the attendance location help card).
String delegateMessageLine(AppLocalizations l, DelegateMessage message) {
  final t = delegateMessageText(l, message);
  return '${t.title}. ${t.body}';
}

/// The message for a stable auth failure code (`AuthFailure.code`), or null
/// when the code is not a delegate message (the caller keeps its text).
DelegateMessage? delegateMessageForAuthCode(String? code) {
  switch (code) {
    case 'invalid_credentials':
      return DelegateMessage.badCredentials;
    case 'delegate_wrong_phone':
      return DelegateMessage.wrongPhone;
    case 'delegate_wrong_national_id':
      return DelegateMessage.wrongNationalId;
    case 'rate_limited':
      return DelegateMessage.tooManyAttempts;
    case 'no_network':
      return DelegateMessage.noInternet;
    case 'slow_network':
      return DelegateMessage.slowNetwork;
    case 'unavailable':
      return DelegateMessage.serverDown;
    case 'account_inactive':
      return DelegateMessage.accountStopped;
    // TAS-450: the reason from delegateLoginV2 (details.inactiveReason).
    case 'account_pending':
      return DelegateMessage.pendingReview;
    case 'account_suspended':
      return DelegateMessage.suspended;
    case 'subscription_expired':
      return DelegateMessage.subscriptionExpired;
    case 'billing_cycle_reset':
      return DelegateMessage.billingCycleReset;
    case 'account_rejected':
      return DelegateMessage.rejected;
    case 'invalid_device':
      return DelegateMessage.deviceUnreadable;
    case 'permission_denied':
      return DelegateMessage.notAllowed;
    case 'unexpected':
      return DelegateMessage.unexpected;
    default:
      return null;
  }
}

/// Which hold message a held delegate document gets (TAS-367 rule: `status`
/// decides whether the delegate is held, the holds or the legacy
/// `statusReason` only pick the message).
DelegateMessage heldDelegateMessage(Map<String, dynamic>? data) {
  // TAS-450 review: the same decision as the server (delegateLoginV2
  // inactiveReasonForCandidate): rejected first; holds / statusReason only
  // for a suspended document; a suspended one with no known reason is an
  // admin suspension.
  final status = (data?['status'] ?? '').toString().trim().toLowerCase();
  if (status == 'rejected') return DelegateMessage.rejected;
  if (status != 'suspended') return DelegateMessage.accountStopped;
  final holds = data?['holds'];
  final keys = holds is Map ? holds.keys.map((k) => '$k').toSet() : <String>{};
  final reason = (data?['statusReason'] ?? '')
      .toString()
      .trim()
      .toLowerCase()
      .replaceAll('-', '_');
  // The holds decide when there are any, otherwise the legacy statusReason.
  final known = {
    'admin_suspend',
    'subscription_expired',
    'billing_cycle_reset',
  };
  final fromHolds = keys.intersection(known);
  final picks = fromHolds.isNotEmpty
      ? fromHolds
      : {
          if (reason == 'subscription_expired') 'subscription_expired',
          if (reason == 'billing_cycle_reset') 'billing_cycle_reset',
        };
  if (picks.contains('admin_suspend')) return DelegateMessage.suspended;
  if (picks.contains('subscription_expired')) {
    return DelegateMessage.subscriptionExpired;
  }
  if (picks.contains('billing_cycle_reset')) {
    return DelegateMessage.billingCycleReset;
  }
  return DelegateMessage.suspended;
}

/// A short problem number for [DelegateMessage.unexpected]: six characters
/// a delegate can read out on the phone (no 0/O or 1/I).
String newProblemCode([Random? random]) {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = random ?? Random.secure();
  return List.generate(6, (_) => alphabet[r.nextInt(alphabet.length)]).join();
}
