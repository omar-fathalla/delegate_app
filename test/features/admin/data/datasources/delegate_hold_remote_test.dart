// TAS-826: a rejected setDelegateHold call carries a stable reason code, never
// display text, so the screen can show it in the person's language.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/admin/data/datasources/delegate_hold_remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

void main() {
  late _MockFunctions functions;
  late _MockCallable callable;

  setUp(() {
    functions = _MockFunctions();
    callable = _MockCallable();
    when(() => functions.httpsCallable('setDelegateHold')).thenReturn(callable);
  });

  Future<String> reasonFor(Object error) async {
    when(() => callable.call<dynamic>(any())).thenThrow(error);
    try {
      await DelegateHoldRemote(functions: functions).setDelegateHold(
        uid: 'd1',
        organizationUID: 'o1',
        companyUID: 'c1',
        op: 'add',
      );
    } on DelegateHoldException catch (e) {
      return e.reason;
    }
    fail('setDelegateHold did not throw DelegateHoldException');
  }

  test('server details.reason wins over the code and the message', () async {
    expect(
      await reasonFor(
        FirebaseFunctionsException(
          code: 'permission-denied',
          message: 'out_of_scope',
          details: {'reason': 'out_of_scope'},
        ),
      ),
      'out_of_scope',
    );
  });

  test('no details: the SDK code, never the SDK message text', () async {
    expect(
      await reasonFor(
        FirebaseFunctionsException(
          code: 'unavailable',
          message: 'Unable to resolve host "us-central1-x.cloudfunctions.net"',
        ),
      ),
      'unavailable',
    );
  });

  test('an empty reason in details falls back to the code', () async {
    expect(
      await reasonFor(
        FirebaseFunctionsException(
          code: 'deadline-exceeded',
          message: 'timeout',
          details: {'reason': '  '},
        ),
      ),
      'deadline-exceeded',
    );
  });

  test('any other error becomes the unknown reason', () async {
    expect(await reasonFor(StateError('boom')), delegateHoldUnknownReason);
  });

  test('the exception text is the code, not Arabic copy', () {
    final e = DelegateHoldException('caller_inactive');
    expect(e.reason, 'caller_inactive');
    expect(e.toString(), isNot(matches(RegExp(r'[؀-ۿ]'))));
  });
}
