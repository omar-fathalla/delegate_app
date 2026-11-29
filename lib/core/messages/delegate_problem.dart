import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:flutter/foundation.dart';

/// A refusal the delegate can act on, with its message (TAS-451).
///
/// Still a [ServerFailure] with the old Arabic [message], so every existing
/// `is ServerFailure` / message path keeps working; screens that know the
/// delegate messages show [problem] with [args] instead.
class DelegateProblemFailure extends ServerFailure {
  const DelegateProblemFailure(
    super.message,
    this.problem, {
    this.args = const {},
  });

  final DelegateMessage problem;

  /// Values for the message placeholders (`branch`, `code`).
  final Map<String, String> args;

  @override
  List<Object> get props => [message, problem, args];
}

/// 3.19 (TAS-451): an attendance error the delegate cannot fix. The raw
/// error goes to Crashlytics with a short problem number; the delegate sees
/// «الحضور ماتسجلش» with that number. [message] stays the old Arabic text.
DelegateProblemFailure attendanceUnexpected(
  Object error,
  StackTrace stack,
  String message,
) {
  final code = newProblemCode();
  debugPrint('[attendance] problem $code: $error');
  CrashlyticsService.recordError(
    error,
    stack,
    reason: 'attendance (problem $code)',
  ).ignore();
  return DelegateProblemFailure(
    message,
    DelegateMessage.attendanceFailed,
    args: {'code': code},
  );
}

/// Codes [throwFirestoreFailure] already turns into a clear message
/// (permissions, no network, slow network). Any other code would show the
/// raw `[رمز الخطأ: …]` text, so attendance gives a problem number instead
/// (TAS-451 review, Codex 1).
const _classifiedFirestoreCodes = {
  'permission-denied',
  'unavailable',
  'network-request-failed',
  'deadline-exceeded',
};

/// True when [code] has its own message in throwFirestoreFailure.
bool isClassifiedFirestoreCode(String code) =>
    _classifiedFirestoreCodes.contains(code);
