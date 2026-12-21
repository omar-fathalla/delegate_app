import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/auth/data/staff_password_reset_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StaffPasswordResetApi (TAS-20)', () {
    test('sends the trimmed phone to the callable', () async {
      String? sent;
      final api = StaffPasswordResetApi(call: (p) async => sent = p);
      expect(await api.request(' 01012345678 '), StaffResetOutcome.sent);
      expect(sent, '01012345678');
    });

    test('empty phone never calls the server', () async {
      var called = false;
      final api = StaffPasswordResetApi(call: (_) async => called = true);
      expect(await api.request('   '), StaffResetOutcome.invalidPhone);
      expect(called, isFalse);
    });

    test('invalid-argument means fall back to the email dialog', () async {
      final api = StaffPasswordResetApi(
        call: (_) async => throw FirebaseFunctionsException(
          code: 'invalid-argument',
          message: 'Phone is required.',
        ),
      );
      expect(await api.request('12'), StaffResetOutcome.invalidPhone);
    });

    // TAS-1035: the callable never throws unauthenticated itself, so one
    // without a reason is App Check refusing the request.
    test('unauthenticated without a reason is an App Check refusal', () async {
      for (final details in [null, const <String, dynamic>{}]) {
        final api = StaffPasswordResetApi(
          call: (_) async => throw FirebaseFunctionsException(
            code: 'unauthenticated',
            message: 'Unauthenticated',
            details: details,
          ),
          authTokenCheck: () async => true,
        );
        expect(await api.request('01012345678'), StaffResetOutcome.appCheck);
      }
    });

    test('a broken signed-in session stays failed, not App Check', () async {
      final api = StaffPasswordResetApi(
        call: (_) async => throw FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Unauthenticated',
        ),
        authTokenCheck: () async => false,
      );
      expect(await api.request('01012345678'), StaffResetOutcome.failed);
    });

    test('unauthenticated with a server reason stays failed', () async {
      final api = StaffPasswordResetApi(
        call: (_) async => throw FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Sign in required.',
          details: const {'reason': 'sign_in_required'},
        ),
      );
      expect(await api.request('01012345678'), StaffResetOutcome.failed);
    });

    test('other errors are reported as failed', () async {
      final api = StaffPasswordResetApi(
        call: (_) async => throw FirebaseFunctionsException(
          code: 'unavailable',
          message: 'down',
        ),
      );
      expect(await api.request('01012345678'), StaffResetOutcome.failed);
      final api2 = StaffPasswordResetApi(
        call: (_) async => throw StateError('x'),
      );
      expect(await api2.request('01012345678'), StaffResetOutcome.failed);
    });
  });
}
