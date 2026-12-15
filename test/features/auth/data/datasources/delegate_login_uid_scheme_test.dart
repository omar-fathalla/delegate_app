// TAS-541: this build asks delegateLoginV2 for the dlg_<hash> Auth uid.
// Builds without `uidScheme` keep uid == delegate doc id on the server.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

class _MockResult extends Mock implements HttpsCallableResult<dynamic> {}

void main() {
  test('delegateLoginV2 payload carries uidScheme "dlg"', () async {
    final functions = _MockFunctions();
    final callable = _MockCallable();
    final result = _MockResult();
    when(() => functions.httpsCallable('delegateLoginV2')).thenReturn(callable);
    when(() => result.data).thenReturn({
      'token': 't',
      'delegateIds': ['d1'],
    });
    when(() => callable.call<dynamic>(any())).thenAnswer((_) async => result);

    await FirebaseDelegateLoginApi(
      functions,
    ).login(phone: '01000000000', nationalId: '1', deviceId: 'aid_x');

    final payload =
        verify(() => callable.call<dynamic>(captureAny())).captured.single
            as Map;
    expect(payload['uidScheme'], 'dlg');
    expect(delegateUidScheme, 'dlg');
  });
}
