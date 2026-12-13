import 'dart:async';

import 'package:delegate_app/features/profile/data/phone_change/phone_change_otp_client.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _FakeCredential extends Fake implements PhoneAuthCredential {}

typedef _Callbacks = ({
  PhoneVerificationCompleted completed,
  PhoneVerificationFailed failed,
  PhoneCodeSent sent,
});

/// TAS-919: `sendCode` must end the send when `verifyPhoneNumber` itself
/// fails before any callback, and must report a failure only once.
void main() {
  late _MockAuth auth;
  late PhoneChangeOtpClient client;

  setUpAll(() {
    registerFallbackValue(Duration.zero);
    registerFallbackValue(_FakeCredential());
    void completed(PhoneAuthCredential _) {}
    void failed(FirebaseAuthException _) {}
    void sent(String _, int? _) {}
    void timeout(String _) {}
    registerFallbackValue(completed);
    registerFallbackValue(failed);
    registerFallbackValue(sent);
    registerFallbackValue(timeout);
  });

  setUp(() {
    auth = _MockAuth();
    client = PhoneChangeOtpClient(auth);
  });

  void stubVerify(Future<void> Function(_Callbacks cb) body) {
    when(
      () => auth.verifyPhoneNumber(
        phoneNumber: any(named: 'phoneNumber'),
        timeout: any(named: 'timeout'),
        forceResendingToken: any(named: 'forceResendingToken'),
        verificationCompleted: any(named: 'verificationCompleted'),
        verificationFailed: any(named: 'verificationFailed'),
        codeSent: any(named: 'codeSent'),
        codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
      ),
    ).thenAnswer((invocation) {
      final args = invocation.namedArguments;
      return body((
        completed: args[#verificationCompleted] as PhoneVerificationCompleted,
        failed: args[#verificationFailed] as PhoneVerificationFailed,
        sent: args[#codeSent] as PhoneCodeSent,
      ));
    });
  }

  Future<List<String>> send() async {
    final failures = <String>[];
    await client
        .sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () {},
          onFailed: failures.add,
        )
        .timeout(const Duration(seconds: 2));
    // Let a late error reach catchError.
    await Future<void>.delayed(Duration.zero);
    return failures;
  }

  test('a FirebaseAuthException from verifyPhoneNumber before any callback '
      'ends the send with its code', () async {
    stubVerify(
      (_) =>
          Future<void>.error(FirebaseAuthException(code: 'too-many-requests')),
    );

    expect(await send(), ['too-many-requests']);
  });

  test('any other verifyPhoneNumber error before any callback ends the send '
      'as unknown', () async {
    stubVerify((_) => Future<void>.error(StateError('platform channel')));

    expect(await send(), ['unknown']);
  });

  test('a verifyPhoneNumber error after codeSent reports no failure', () async {
    stubVerify((cb) async {
      cb.sent('verification-id', 7);
      throw StateError('late platform error');
    });

    expect(await send(), isEmpty);
  });

  test('a verifyPhoneNumber error after verificationFailed does not report '
      'a second failure', () async {
    stubVerify((cb) async {
      cb.failed(FirebaseAuthException(code: 'invalid-phone-number'));
      throw StateError('late platform error');
    });

    expect(await send(), ['invalid-phone-number']);
  });

  test('a verifyPhoneNumber error while instant verification is still '
      'applying reports no failure', () async {
    final user = _MockUser();
    final link = Completer<UserCredential>();
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.providerData).thenReturn(const []);
    when(() => user.linkWithCredential(any())).thenAnswer((_) => link.future);
    stubVerify((cb) async {
      cb.completed(_FakeCredential());
      throw StateError('late platform error');
    });

    final failures = <String>[];
    var autoVerified = false;
    var finished = false;
    unawaited(
      client
          .sendCode(
            e164Phone: '+201000000002',
            onAutoVerified: () => autoVerified = true,
            onFailed: failures.add,
          )
          .then((_) => finished = true),
    );
    await Future<void>.delayed(Duration.zero);

    expect(failures, isEmpty);
    expect(autoVerified, isFalse);
    expect(finished, isFalse);
  });
}
