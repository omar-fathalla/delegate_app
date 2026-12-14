// TAS-884: when the server cannot store the session (delegate_memberships or
// the stored claims), delegateLoginV2 fails with internal + reason
// "unavailable". Every build maps that to «try again», not to a wrong phone
// or national ID.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

void main() {
  test(
    'internal + reason unavailable is a retry, not bad credentials',
    () async {
      final functions = _MockFunctions();
      final callable = _MockCallable();
      when(
        () => functions.httpsCallable('delegateLoginV2'),
      ).thenReturn(callable);
      when(() => callable.call<dynamic>(any())).thenThrow(
        FirebaseFunctionsException(
          code: 'internal',
          message: 'Sign-in is temporarily unavailable.',
          details: {'reason': 'unavailable'},
        ),
      );
      final api = FirebaseDelegateLoginApi(functions);
      await expectLater(
        api.login(phone: '01000000000', nationalId: '1', deviceId: 'aid_x'),
        throwsA(
          isA<DelegateLoginException>().having(
            (e) => e.reason,
            'reason',
            'unavailable',
          ),
        ),
      );
    },
  );
}
