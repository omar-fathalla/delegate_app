import 'package:equatable/equatable.dart';

abstract class Failure extends Equatable {
  const Failure([this.message = '']);

  final String message;

  @override
  List<Object> get props => [message];
}

class ServerFailure extends Failure {
  const ServerFailure([super.message]);
}

/// TAS-903: the storage upload intent was refused. [reason] is one of the
/// `kIntent*` codes (storage_upload_intent.dart) for the screen to show in
/// the app language; [message] keeps the Arabic text.
class StorageIntentFailure extends ServerFailure {
  const StorageIntentFailure(
    super.message, {
    required this.reason,
    this.problemCode,
  });

  final String reason;
  final String? problemCode;

  @override
  List<Object> get props => [message, reason, problemCode ?? ''];
}

/// TAS-917: a delegate subscription request (`submitSubscriptionRequest`)
/// was refused before it was saved. [reason] is one of the `kSubmit*` codes
/// (`subscription_submit_failure.dart`) for the screen to show in the app
/// language; [message] keeps the Arabic text callers showed before.
/// [companyName] fills the duplicate-in-another-company text, [code] is the
/// Firestore code of a failed save, and [problemCode] the problem number of
/// an unexpected error (never the raw exception text).
class SubscriptionSubmitFailure extends ServerFailure {
  const SubscriptionSubmitFailure(
    super.message, {
    required this.reason,
    this.companyName,
    this.code,
    this.problemCode,
  });

  final String reason;
  final String? companyName;
  final String? code;
  final String? problemCode;

  @override
  List<Object> get props => [
    message,
    reason,
    companyName ?? '',
    code ?? '',
    problemCode ?? '',
  ];
}

/// TAS-554: a [ServerFailure] from a [FirebaseException] that keeps its
/// `code` (e.g. `permission-denied`), so callers such as the photo queue can
/// tell a refusal a retry will not fix from a network error. Same message
/// as before. It is still `is ServerFailure`, but not `==` to a plain
/// [ServerFailure] (Equatable compares the runtime type): compare failures
/// with `is`, not `==`.
class CodedServerFailure extends ServerFailure {
  const CodedServerFailure(super.message, this.code);

  final String code;
}

/// Attendance refused because the delegate stands outside the branch's
/// geofence (TAS-397), from the app's own check or from the server
/// (`reason: outside_branch`). Still a [ServerFailure], so every existing
/// `is ServerFailure` / message path keeps working; the screen uses the type
/// to offer «الفرع مكانه غلط؟».
class GeofenceOutsideFailure extends ServerFailure {
  const GeofenceOutsideFailure(
    super.message, {
    this.distanceMeters,
    this.allowedMeters,
    this.branchId,
    this.branchName,
  });

  final double? distanceMeters;
  final double? allowedMeters;
  final String? branchId;
  final String? branchName;

  @override
  List<Object> get props => [
    message,
    distanceMeters ?? -1,
    allowedMeters ?? -1,
    branchId ?? '',
    branchName ?? '',
  ];
}

/// TAS-467: the server could not be reached before anything was written,
/// so the attendance action is saved on the phone (TAS-363 offline queue).
/// The repository picks the queue by this type, never by comparing text.
/// Still a [ServerFailure] with the same Arabic message, so existing
/// `is ServerFailure` paths keep working.
class AttendanceOfflineFailure extends ServerFailure {
  const AttendanceOfflineFailure(super.message);
}

/// The branch read before a check-in (`resolveBranch`) could not reach the
/// server: no network answer, or it took too long. Still a [ServerFailure]
/// with the same message, so other callers are unchanged; check-in turns it
/// into [AttendanceOfflineFailure] and saves on the phone instead of
/// refusing the delegate.
class BranchUnreachableFailure extends ServerFailure {
  const BranchUnreachableFailure(super.message);
}

/// Why [ServerUnreachableFailure] did not reach the server (TAS-978).
enum ServerUnreachableReason {
  /// `unavailable` / `network-request-failed`: no network or server down.
  network,

  /// `deadline-exceeded`: the server answered too late.
  deadline,

  /// A client-side `TimeoutException` (`throwTimeoutFailure`).
  timeout,
}

/// TAS-978: Firestore / a callable was not reached. Still a [ServerFailure]
/// with the same Arabic [message], so callers that read the message (and
/// attendance, which treats `NetworkFailure` apart) are unchanged; screens
/// that want the app language translate [reason].
class ServerUnreachableFailure extends ServerFailure {
  const ServerUnreachableFailure(super.message, {required this.reason});

  final ServerUnreachableReason reason;

  @override
  List<Object> get props => [message, reason];
}

class CacheFailure extends Failure {
  const CacheFailure([super.message]);
}

class AuthFailure extends Failure {
  const AuthFailure([super.message = '', this.code]);

  /// Stable code the login screens translate. Null keeps [message] as-is.
  final String? code;

  @override
  List<Object> get props => <Object>[message, code ?? ''];
}

/// TAS-457: the account is bound to another phone. [supervisorName],
/// [supervisorPhone] and [requestCreatedAtMs] come from delegateLoginV2 so
/// the lock dialog can say who to call and since when (the delegate is not
/// signed in and cannot read Firestore).
class DeviceMismatchFailure extends AuthFailure {
  const DeviceMismatchFailure(
    String message, {
    this.supervisorName = '',
    this.supervisorPhone = '',
    this.requestCreatedAtMs,
  }) : super(message, 'device_mismatch');

  final String supervisorName;
  final String supervisorPhone;
  final int? requestCreatedAtMs;

  @override
  List<Object> get props => <Object>[
    message,
    supervisorName,
    supervisorPhone,
    requestCreatedAtMs ?? 0,
  ];
}

/// Phone and national ID did not match a delegate. Staff login may continue.
class DelegateCredentialsFailure extends AuthFailure {
  const DelegateCredentialsFailure([String message = ''])
    : super(message, 'invalid_credentials');

  /// TAS-682: the server said which field is wrong (`details.field`).
  /// [code] is `delegate_wrong_phone` or `delegate_wrong_national_id`.
  const DelegateCredentialsFailure.field(super.message, super.code);
}

/// TAS-682: `details.field` of a `bad_credentials` answer to a failure.
/// A missing or unknown field keeps the generic [DelegateCredentialsFailure].
DelegateCredentialsFailure delegateCredentialsFailureFor(Object? field) {
  switch (field) {
    case 'phone':
      return const DelegateCredentialsFailure.field(
        'رقم الموبايل ده مش متسجل عليك. كلّم المشرف بتاعك يتأكد من رقمك.',
        'delegate_wrong_phone',
      );
    case 'national_id':
      return const DelegateCredentialsFailure.field(
        'رقم البطاقة اللي كتبته غلط. كلّم المشرف بتاعك يتأكد منه.',
        'delegate_wrong_national_id',
      );
    default:
      return const DelegateCredentialsFailure(
        'رقم الهاتف أو الرقم القومي غير صحيح',
      );
  }
}

/// The delegate exists but is pending, blocked, suspended, or rejected.
///
/// [code] is `account_inactive` when the reason is unknown, or one of the
/// codes from [delegateInactiveCodeFor] (TAS-450).
class DelegateAccountInactiveFailure extends AuthFailure {
  const DelegateAccountInactiveFailure([
    super.message = '',
    super.code = 'account_inactive',
  ]);
}

/// TAS-450: `details.inactiveReason` from `delegateLoginV2` to a stable
/// failure code. Unknown or missing reasons keep `account_inactive`.
String delegateInactiveCodeFor(Object? inactiveReason) {
  switch (inactiveReason) {
    case 'admin_suspend':
      return 'account_suspended';
    case 'subscription_expired':
      return 'subscription_expired';
    case 'billing_cycle_reset':
      return 'billing_cycle_reset';
    case 'rejected':
      return 'account_rejected';
    case 'pending_review':
      return 'account_pending';
    default:
      return 'account_inactive';
  }
}

class DelegateRateLimitFailure extends AuthFailure {
  const DelegateRateLimitFailure([String message = ''])
    : super(message, 'rate_limited');
}

class NetworkFailure extends Failure {
  const NetworkFailure([super.message]);
}
