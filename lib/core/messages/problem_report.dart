import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:flutter/foundation.dart';

/// An error the delegate cannot do anything about (10.2, TAS-449): the raw
/// error goes to Crashlytics with a short problem number, and the delegate
/// only sees «حصلت مشكلة» with that number for support. The failure's
/// message is the number; its code is `unexpected`.
AuthFailure reportUnexpected(Object error, StackTrace stack, String where) {
  final code = newProblemCode();
  debugPrint('[$where] problem $code: $error');
  CrashlyticsService.recordError(
    error,
    stack,
    reason: '$where (problem $code)',
  ).ignore();
  return AuthFailure(code, 'unexpected');
}

/// TAS-451 (10.2) outside sign-in: the raw error goes to Crashlytics with a
/// short problem number, and the person sees one Arabic line with that number.
String unexpectedProblemText(Object error, StackTrace stack, String where) {
  final code = newProblemCode();
  debugPrint('[$where] problem $code: $error');
  CrashlyticsService.recordError(
    error,
    stack,
    reason: '$where (problem $code)',
  ).ignore();
  return 'حصلت مشكلة. جرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم $code';
}

/// [unexpectedProblemText] as a [ServerFailure] for repositories.
ServerFailure unexpectedServerFailure(
  Object error,
  StackTrace stack,
  String where,
) => ServerFailure(unexpectedProblemText(error, stack, where));

/// TAS-467: for an ARB message that takes a placeholder (`photoSaveFailed`,
/// `cameraOpenFailed`…): the raw error goes to Crashlytics and the message
/// gets only the short problem number, never the exception text.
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
