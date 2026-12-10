import 'package:delegate_app/core/messages/delegate_messages.dart';

/// TAS-683: every Firebase Analytics name the app sends, in one place.
///
/// Documented in `docs/analytics-events.md`. Rules (checked by
/// `test/core/services/analytics_events_test.dart`):
/// - names are snake_case, at most 40 characters, and never start with the
///   reserved prefixes `firebase_`, `google_` or `ga_`;
/// - every parameter value comes from a fixed list ([AnalyticsParams.allowed]);
///   anything else is sent as [AnalyticsValues.other]. Never a uid, phone
///   number, national ID, name, branch or any free text.
abstract final class AnalyticsEvents {
  static const String loginSuccess = 'login_success';
  static const String loginFailure = 'login_failure';
  static const String loginOtpRequired = 'login_otp_required';
  static const String loginMfaRequired = 'login_mfa_required';
  static const String checkInSuccess = 'check_in_success';
  static const String checkInFailure = 'check_in_failure';
  static const String checkOutSuccess = 'check_out_success';
  static const String checkOutFailure = 'check_out_failure';
  static const String offlineSyncDone = 'offline_sync_done';
  static const String notificationOpen = 'notification_open';
  static const String salaryViewed = 'salary_viewed';
  static const String penaltyViewed = 'penalty_viewed';
  static const String taskOpened = 'task_opened';
  static const String photoSubmitted = 'photo_submitted';
  static const String appUpdatePrompt = 'app_update_prompt';

  /// Every event above (for the name checks and the docs).
  static const List<String> all = [
    loginSuccess,
    loginFailure,
    loginOtpRequired,
    loginMfaRequired,
    checkInSuccess,
    checkInFailure,
    checkOutSuccess,
    checkOutFailure,
    offlineSyncDone,
    notificationOpen,
    salaryViewed,
    penaltyViewed,
    taskOpened,
    photoSubmitted,
    appUpdatePrompt,
  ];
}

/// User properties (set after sign-in, cleared on sign-out).
abstract final class AnalyticsUserProperties {
  /// `UserRole.name` (a fixed enum value).
  static const String role = 'role';

  /// First 16 hex characters of SHA-256(salt + companyUID). Not secret
  /// (the salt ships in the app), only for grouping; see the docs.
  static const String companyIdHash = 'company_id_hash';

  /// `true` / `false` only: the user has private-label access or not.
  static const String privateLabel = 'private_label';

  static const List<String> all = [role, companyIdHash, privateLabel];
}

/// Fixed parameter values.
abstract final class AnalyticsValues {
  static const String other = 'other';

  // login_success.method
  static const String manual = 'manual';
  static const String auto = 'auto';
  static const String phoneOtp = 'phone_otp';
  static const String mfa = 'mfa';
  static const String organizationSelect = 'organization_select';

  // check_in_* flow
  static const String normal = 'normal';
  static const String switchBranch = 'switch_branch';

  // *_failure.reason (besides the auth codes and DelegateMessage names)
  static const String outsideGeofence = 'outside_geofence';
  static const String deviceMismatch = 'device_mismatch';

  // offline_sync_done.result
  static const String success = 'success';
  static const String failure = 'failure';
  static const String rejected = 'rejected';

  // photo_submitted.mode
  static const String online = 'online';
  static const String offline = 'offline';

  // app_update_prompt.platform
  static const String android = 'android';
  static const String ios = 'ios';

  // true / false (user property private_label, task_opened.from_push)
  static const String yes = 'true';
  static const String no = 'false';
}

/// Parameter names and the only values each one may carry.
abstract final class AnalyticsParams {
  static const String method = 'method';
  static const String reason = 'reason';
  static const String flow = 'flow';
  static const String result = 'result';
  static const String type = 'type';
  static const String mode = 'mode';
  static const String platform = 'platform';
  static const String fromPush = 'from_push';

  /// Login error codes the app knows (`AuthFailure.code`).
  static const Set<String> _authCodes = {
    'invalid_phone',
    'invalid_credentials',
    'mfa_session_expired',
    'permission_denied',
    'requires_recent_login',
    'unavailable',
    'unexpected',
    AnalyticsValues.deviceMismatch,
  };

  /// Push `type` values the server sends (functions/src).
  static const Set<String> _pushTypes = {
    'task',
    'photo_permission',
    'penalty',
    'attendance',
    'attendance_missing_checkout',
    'check_in',
    'check_out',
    'manual_entry',
    'leave_approved',
    'leave_rejected',
    'leave_request_reminder',
    'subscription_approved',
    'subscription_rejected',
    'subscription_refunded',
    'device_unbound',
    'device_unbind_request',
    'device_unbind_rejected',
    'delegate_profile_edit',
    'delegate_phone_change_otp',
    'delegate_national_id_review',
    'delegate_national_id_request',
    'branch_location_report',
  };

  static Set<String>? _allowedReasons;

  static Set<String> get _reasons => _allowedReasons ??= {
    ..._authCodes,
    AnalyticsValues.outsideGeofence,
    for (final m in DelegateMessage.values) snakeCase(m.name),
  };

  /// The values each parameter may carry. A parameter that is not here is
  /// dropped; a value that is not in its set becomes [AnalyticsValues.other].
  static Map<String, Set<String>> get allowed => {
    method: const {
      AnalyticsValues.manual,
      AnalyticsValues.auto,
      AnalyticsValues.phoneOtp,
      AnalyticsValues.mfa,
      AnalyticsValues.organizationSelect,
    },
    reason: _reasons,
    flow: const {AnalyticsValues.normal, AnalyticsValues.switchBranch},
    result: const {
      AnalyticsValues.success,
      AnalyticsValues.failure,
      AnalyticsValues.rejected,
    },
    type: _pushTypes,
    mode: const {AnalyticsValues.online, AnalyticsValues.offline},
    platform: const {AnalyticsValues.android, AnalyticsValues.ios},
    fromPush: const {AnalyticsValues.yes, AnalyticsValues.no},
  };

  /// `tooManyAttempts` → `too_many_attempts`.
  static String snakeCase(String camel) => camel.replaceAllMapped(
    RegExp('[A-Z]'),
    (m) => '_${m.group(0)!.toLowerCase()}',
  );
}
