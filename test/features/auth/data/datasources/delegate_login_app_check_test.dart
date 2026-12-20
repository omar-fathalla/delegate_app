// TAS-1035: firebase-functions refuses an App Check failure with
// `unauthenticated` and no details. Our delegateLoginV2 always sends a
// reason with `unauthenticated` (bad_credentials), so the two must give
// different reasons: app_check vs bad_credentials.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

Future<String> _reasonFor(
  FirebaseFunctionsException error, {
  bool sessionOk = true,
}) async {
  final functions = _MockFunctions();
  final callable = _MockCallable();
  when(() => functions.httpsCallable('delegateLoginV2')).thenReturn(callable);
  when(() => callable.call<dynamic>(any())).thenThrow(error);
  try {
    await FirebaseDelegateLoginApi(
      functions,
      authTokenCheck: () async => sessionOk,
    ).login(phone: '01000000000', nationalId: '1', deviceId: 'aid_x');
  } on DelegateLoginException catch (e) {
    return e.reason;
  }
  fail('login did not throw');
}

void main() {
  test('unauthenticated without details is an App Check refusal', () async {
    expect(
      await _reasonFor(
        FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Unauthenticated',
        ),
      ),
      'app_check',
    );
    expect(
      await _reasonFor(
        FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Unauthenticated',
          details: const <String, dynamic>{},
        ),
      ),
      'app_check',
    );
  });

  // A refused Firebase Auth ID token gives the same bare answer: when the
  // signed-in session no longer refreshes it is not App Check.
  test('a broken session is not App Check (try again)', () async {
    expect(
      await _reasonFor(
        FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Unauthenticated',
        ),
        sessionOk: false,
      ),
      'unavailable',
    );
  });

  test('unauthenticated + bad_credentials stays bad credentials', () async {
    expect(
      await _reasonFor(
        FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Phone or national ID is incorrect.',
          details: const {'reason': 'bad_credentials', 'field': 'phone'},
        ),
      ),
      'bad_credentials',
    );
  });

  test('other codes keep their reasons', () async {
    final cases = {
      'not-found': 'not_found',
      'permission-denied': 'account_inactive',
      'resource-exhausted': 'rate_limited',
      'unavailable': 'no_network',
      'deadline-exceeded': 'slow_network',
      'internal': 'unavailable',
    };
    for (final c in cases.entries) {
      expect(
        await _reasonFor(FirebaseFunctionsException(code: c.key, message: 'x')),
        c.value,
        reason: c.key,
      );
    }
  });
}
