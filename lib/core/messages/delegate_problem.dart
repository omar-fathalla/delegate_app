import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';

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
  final code = reportProblemCode(error, stack, 'attendance');
  return DelegateProblemFailure(
    message,
    DelegateMessage.attendanceFailed,
    args: {'code': code},
  );
}

/// True when [code] has its own message in throwFirestoreFailure (the one
/// list lives next to it: [kFirestoreCodesWithMessage]).
bool isClassifiedFirestoreCode(String code) =>
    kFirestoreCodesWithMessage.contains(code);

/// Codes that mean the network, not the request (TAS-467).
bool isNetworkFirestoreCode(String code) => const {
  'unavailable',
  'network-request-failed',
  'deadline-exceeded',
}.contains(code);

/// A failed task save (TAS-451 6.3, TAS-467): a network code is «التحديث
/// ماتسجلش، اتأكد من النت» with the delegate message; anything else is
/// recorded with a problem number. One place for updateTaskStatus,
/// updateTask and the shared-task save.
Failure taskWriteFailure(Object error, StackTrace stack, String where) {
  if (error is FirebaseException && isNetworkFirestoreCode(error.code)) {
    return const DelegateProblemFailure(
      'التحديث ماتسجلش. اتأكد من النت وجرّب تاني',
      DelegateMessage.taskUpdateFailed,
    );
  }
  return unexpectedServerFailure(error, stack, where);
}
