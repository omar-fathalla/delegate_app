// TAS-655: every way the staff lookup can fail becomes a reason the screen
// can name, never the silent `unavailable` that sent the app to the users
// query (denied by the rules, shown as «ضعف الاتصال»).
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

class _MockResult extends Mock implements HttpsCallableResult<dynamic> {}

void main() {
  late _MockFunctions functions;
  late _MockCallable callable;
  late FirebaseStaffPhoneLookupApi api;

  setUp(() {
    functions = _MockFunctions();
    callable = _MockCallable();
    when(
      () => functions.httpsCallable('staffPhoneLookup'),
    ).thenReturn(callable);
    api = FirebaseStaffPhoneLookupApi(functions);
  });

  void answers(Object? data) {
    final result = _MockResult();
    when(() => result.data).thenReturn(data);
    when(() => callable.call<dynamic>(any())).thenAnswer((_) async => result);
  }

  void fails(Object error) {
    when(() => callable.call<dynamic>(any())).thenThrow(error);
  }

  Future<String> reasonOf() async {
    try {
      await api.lookup('01500000001');
    } on StaffPhoneLookupException catch (e) {
      return e.reason;
    }
    return 'no error';
  }

  test('the signed-out answer (email only) is a profile', () async {
    answers({'email': 'staff@example.com'});
    final profile = await api.lookup('01500000001');
    expect(profile?.email, 'staff@example.com');
    expect(profile?.isComplete, isFalse);
  });

  test('an answer that is not a map asks to try again', () async {
    answers('oops');
    expect(await reasonOf(), 'retry');
  });

  test('an answer without a usable email asks to try again', () async {
    answers({'uid': 'x'});
    expect(await reasonOf(), 'retry');
    answers({'email': 'no-at-sign'});
    expect(await reasonOf(), 'retry');
  });

  test(
    'client-side codes without a server reason name the connection',
    () async {
      fails(FirebaseFunctionsException(code: 'unavailable', message: 'x'));
      expect(await reasonOf(), 'no_network');
      fails(
        FirebaseFunctionsException(code: 'deadline-exceeded', message: 'x'),
      );
      expect(await reasonOf(), 'slow_network');
      for (final code in [
        'internal',
        'not-found',
        'unimplemented',
        'unknown',
      ]) {
        fails(FirebaseFunctionsException(code: code, message: 'x'));
        expect(await reasonOf(), 'retry', reason: code);
      }
    },
  );

  test('a server "not found" is no staff account', () async {
    fails(
      FirebaseFunctionsException(
        code: 'not-found',
        message: 'x',
        details: {'reason': 'not_found'},
      ),
    );
    expect(await api.lookup('01500000001'), isNull);
  });

  test('exceptions that are not from Functions never escape raw', () async {
    fails(TimeoutException('slow'));
    expect(await reasonOf(), 'slow_network');
    fails(PlatformException(code: 'channel-error'));
    expect(await reasonOf(), 'retry');
    fails(StateError('boom'));
    expect(await reasonOf(), 'retry');
  });

  // TAS-1035: a reasonless unauthenticated is App Check, unless the signed-in
  // session itself is broken (then the old «try again»).
  test('unauthenticated without a reason: app_check or retry', () async {
    final refusal = FirebaseFunctionsException(
      code: 'unauthenticated',
      message: 'Unauthenticated',
    );
    fails(refusal);
    api = FirebaseStaffPhoneLookupApi(
      functions,
      authTokenCheck: () async => true,
    );
    expect(await reasonOf(), 'app_check');
    api = FirebaseStaffPhoneLookupApi(
      functions,
      authTokenCheck: () async => false,
    );
    expect(await reasonOf(), 'retry');
  });
}
