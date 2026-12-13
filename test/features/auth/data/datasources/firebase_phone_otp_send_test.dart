import 'dart:async';

import 'package:delegate_app/features/auth/data/datasources/firebase_phone_otp.dart';
import 'package:delegate_app/features/auth/domain/phone_otp.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _FakeCredential extends Fake implements PhoneAuthCredential {}

/// TAS-897: `sendCode` must end the send when `verifyPhoneNumber` itself
/// fails, and must report a failure only once.
void main() {
  late _MockAuth auth;
  late FirebaseDelegatePhoneOtpClient client;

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
    client = FirebaseDelegatePhoneOtpClient(auth);
  });

  void stubVerify(
    Future<void> Function(
      PhoneVerificationFailed verificationFailed,
      PhoneVerificationCompleted verificationCompleted,
    )
    body,
  ) {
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
      final failed =
          invocation.namedArguments[#verificationFailed]
              as PhoneVerificationFailed;
      final completed =
          invocation.namedArguments[#verificationCompleted]
              as PhoneVerificationCompleted;
      return body(failed, completed);
    });
  }

  Future<List<PhoneOtpLinkException>> send() async {
    final failures = <PhoneOtpLinkException>[];
    var codeSent = false;
    await client
        .sendCode(
          e164Phone: '+201000000000',
          onCodeSent: (_) => codeSent = true,
          onAutoVerified: () {},
          onFailed: failures.add,
        )
        .timeout(const Duration(seconds: 2));
    expect(codeSent, isFalse);
    return failures;
  }

  test('a verifyPhoneNumber error before any callback ends the send '
      'with one failure', () async {
    stubVerify((_, _) => Future<void>.error(StateError('platform channel')));

    final failures = await send();

    expect(failures, hasLength(1));
    expect(failures.single.failure, PhoneOtpLinkFailure.other);
  });

  test('a verifyPhoneNumber error after verificationFailed does not report '
      'a second failure', () async {
    stubVerify((verificationFailed, _) async {
      verificationFailed(FirebaseAuthException(code: 'too-many-requests'));
      throw StateError('late platform error');
    });

    final failures = await send();
    // Let the late error reach catchError.
    await Future<void>.delayed(Duration.zero);

    expect(failures, hasLength(1));
  });

  test('a verifyPhoneNumber error while instant verification is still '
      'linking does not report a failure', () async {
    final user = _MockUser();
    final link = Completer<UserCredential>();
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.linkWithCredential(any())).thenAnswer((_) => link.future);
    stubVerify((_, verificationCompleted) async {
      verificationCompleted(_FakeCredential());
      throw StateError('late platform error');
    });

    final failures = <PhoneOtpLinkException>[];
    var autoVerified = false;
    unawaited(
      client.sendCode(
        e164Phone: '+201000000000',
        onCodeSent: (_) {},
        onAutoVerified: () => autoVerified = true,
        onFailed: failures.add,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(failures, isEmpty);
    expect(autoVerified, isFalse);
  });
}
