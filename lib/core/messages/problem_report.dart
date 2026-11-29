import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:flutter/foundation.dart';

/// The one place that records an error the person cannot act on (TAS-449,
/// TAS-451, TAS-467): the raw error and its stack go to Crashlytics under a
/// short problem number, and only that number is returned for the message.
/// Every other helper here builds on it, so the log and the Crashlytics
/// reason look the same everywhere.
String reportProblemCode(Object error, StackTrace stack, String where) {
  final code = newProblemCode();
  debugPrint('[$where] problem $code: $error');
  CrashlyticsService.recordError(
    error,
    stack,
    reason: '$where (problem $code)',
  ).ignore();
  return code;
}

/// Sign-in (10.2, TAS-449): the failure's message is the number; its code
/// is `unexpected`.
AuthFailure reportUnexpected(Object error, StackTrace stack, String where) =>
    AuthFailure(reportProblemCode(error, stack, where), 'unexpected');

/// TAS-451 (10.2) outside sign-in: one Arabic line with the number.
String unexpectedProblemText(Object error, StackTrace stack, String where) {
  final code = reportProblemCode(error, stack, where);
  return 'حصلت مشكلة. جرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم $code';
}

/// [unexpectedProblemText] as a [ServerFailure] for repositories.
ServerFailure unexpectedServerFailure(
  Object error,
  StackTrace stack,
  String where,
) => ServerFailure(unexpectedProblemText(error, stack, where));
