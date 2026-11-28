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
