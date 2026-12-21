import 'dart:async';

import 'package:delegate_app/features/profile/data/phone_change/phone_change_otp_client.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _FakeCredential extends Fake implements PhoneAuthCredential {}

class _MockUserCredential extends Mock implements UserCredential {}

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

  // TAS-928 / TAS-929.
  group('send result and one apply per client', () {
    late _MockUser user;
    late List<PhoneAuthCredential> linked;

    setUp(() {
      user = _MockUser();
      linked = [];
      when(() => auth.currentUser).thenReturn(user);
      when(() => user.providerData).thenReturn(const []);
      when(() => user.linkWithCredential(any())).thenAnswer((inv) async {
        linked.add(inv.positionalArguments.first as PhoneAuthCredential);
        return _FakeUserCredential();
      });
    });

    test(
      'codeSent ends the send as sent, verificationFailed as failed',
      () async {
        stubVerify((cb) async => cb.sent('id-a', 1));
        expect(
          await client.sendCode(
            e164Phone: '+201000000002',
            onAutoVerified: () {},
            onFailed: (_) {},
          ),
          PhoneChangeSendResult.sent,
        );
        stubVerify(
          (cb) async =>
              cb.failed(FirebaseAuthException(code: 'too-many-requests')),
        );
        expect(
          await client.sendCode(
            e164Phone: '+201000000002',
            resend: true,
            onAutoVerified: () {},
            onFailed: (_) {},
          ),
          PhoneChangeSendResult.failed,
        );
      },
    );

    test(
      'a failed resend keeps the id of the send that reached codeSent',
      () async {
        stubVerify((cb) async => cb.sent('id-a', 1));
        await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () {},
          onFailed: (_) {},
        );
        stubVerify(
          (cb) async =>
              cb.failed(FirebaseAuthException(code: 'too-many-requests')),
        );
        await client.sendCode(
          e164Phone: '+201000000002',
          resend: true,
          onAutoVerified: () {},
          onFailed: (_) {},
        );

        await client.confirmCode('123456');
        expect(linked.single.verificationId, 'id-a');
        expect(linked.single.smsCode, '123456');
      },
    );

    test(
      'a late failure after codeSent does not turn the send into failed',
      () async {
        when(
          () => user.linkWithCredential(any()),
        ).thenThrow(FirebaseAuthException(code: 'session-expired'));
        final failures = <String>[];
        stubVerify((cb) async {
          cb.sent('id-a', 1);
          cb.completed(_FakeCredential());
        });
        final result = await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () {},
          onFailed: failures.add,
        );
        await Future<void>.delayed(Duration.zero);
        expect(result, PhoneChangeSendResult.sent);
        expect(failures, ['session-expired']);
      },
    );

    test(
      'instant verification twice links once and reports verified',
      () async {
        var autoVerified = 0;
        stubVerify((cb) async {
          cb.completed(_FakeCredential());
        });
        final first = await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () => autoVerified++,
          onFailed: (_) {},
        );
        final second = await client.sendCode(
          e164Phone: '+201000000002',
          resend: true,
          onAutoVerified: () => autoVerified++,
          onFailed: (_) {},
        );
        expect(first, PhoneChangeSendResult.verified);
        expect(second, PhoneChangeSendResult.verified);
        expect(linked, hasLength(1));
        expect(autoVerified, 2, reason: 'the sheet single-flights the confirm');
        // A typed code after that does not link again.
        await client.confirmCode('123456');
        expect(linked, hasLength(1));
      },
    );

    test(
      'an instant verification while one is applying does not link again',
      () async {
        final link = Completer<UserCredential>();
        when(() => user.linkWithCredential(any())).thenAnswer((inv) {
          linked.add(inv.positionalArguments.first as PhoneAuthCredential);
          return link.future;
        });
        late PhoneVerificationCompleted completed;
        stubVerify((cb) async => completed = cb.completed);
        var autoVerified = 0;
        unawaited(
          client.sendCode(
            e164Phone: '+201000000002',
            onAutoVerified: () => autoVerified++,
            onFailed: (_) {},
          ),
        );
        await Future<void>.delayed(Duration.zero);
        completed(_FakeCredential());
        completed(_FakeCredential());
        await Future<void>.delayed(Duration.zero);
        link.complete(_FakeUserCredential());
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(linked, hasLength(1));
        // Both report verified; the sheet's single-flight confirm runs once.
        expect(autoVerified, 2);
      },
    );

    test('a typed code while an instant verification is applying waits for it '
        'and does not link again', () async {
      final link = Completer<UserCredential>();
      when(() => user.linkWithCredential(any())).thenAnswer((inv) {
        linked.add(inv.positionalArguments.first as PhoneAuthCredential);
        return link.future;
      });
      late PhoneVerificationCompleted completed;
      stubVerify((cb) async {
        completed = cb.completed;
        cb.sent('id-a', 1);
      });
      await client.sendCode(
        e164Phone: '+201000000002',
        onAutoVerified: () {},
        onFailed: (_) {},
      );
      completed(_FakeCredential());
      await Future<void>.delayed(Duration.zero);
      var confirmed = false;
      final typed = client.confirmCode('123456').then((_) => confirmed = true);
      await Future<void>.delayed(Duration.zero);
      expect(confirmed, isFalse);
      link.complete(_FakeUserCredential());
      await typed;
      expect(linked, hasLength(1));
    });

    test('an instant verification that arrives while a wrong typed code is '
        'applying is used after the typed one fails', () async {
      final typedLink = Completer<UserCredential>();
      var calls = 0;
      when(() => user.linkWithCredential(any())).thenAnswer((inv) {
        linked.add(inv.positionalArguments.first as PhoneAuthCredential);
        calls++;
        return calls == 1
            ? typedLink.future
            : Future.value(_FakeUserCredential());
      });
      late PhoneVerificationCompleted completed;
      stubVerify((cb) async {
        completed = cb.completed;
        cb.sent('id-a', 1);
      });
      var autoVerified = 0;
      await client.sendCode(
        e164Phone: '+201000000002',
        onAutoVerified: () => autoVerified++,
        onFailed: (_) {},
      );
      final typed = client.confirmCode('000000');
      await Future<void>.delayed(Duration.zero);
      completed(_FakeCredential());
      await Future<void>.delayed(Duration.zero);
      typedLink.completeError(
        FirebaseAuthException(code: 'invalid-verification-code'),
      );
      await expectLater(typed, throwsA(isA<FirebaseAuthException>()));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(linked, hasLength(2));
      expect(autoVerified, 1);
    });

    test('closing the sheet while an instant verification is linking still '
        'reports it, so the server confirm runs', () async {
      final link = Completer<UserCredential>();
      when(() => user.linkWithCredential(any())).thenAnswer((inv) {
        linked.add(inv.positionalArguments.first as PhoneAuthCredential);
        return link.future;
      });
      stubVerify((cb) async => cb.completed(_FakeCredential()));
      var autoVerified = 0;
      final send = client.sendCode(
        e164Phone: '+201000000002',
        onAutoVerified: () => autoVerified++,
        onFailed: (_) {},
      );
      await Future<void>.delayed(Duration.zero);
      client.cancel();
      link.complete(_FakeUserCredential());
      expect(await send, PhoneChangeSendResult.verified);
      expect(autoVerified, 1);
    });

    test(
      'after cancel() an instant verification links nothing and calls nothing',
      () async {
        late PhoneVerificationCompleted completed;
        late PhoneVerificationFailed failed;
        stubVerify((cb) async {
          completed = cb.completed;
          failed = cb.failed;
          cb.sent('id-a', 1);
        });
        var autoVerified = false;
        final failures = <String>[];
        await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () => autoVerified = true,
          onFailed: failures.add,
        );
        client.cancel();
        completed(_FakeCredential());
        failed(FirebaseAuthException(code: 'session-expired'));
        await Future<void>.delayed(Duration.zero);
        expect(linked, isEmpty);
        expect(autoVerified, isFalse);
        expect(failures, isEmpty);
      },
    );

    // TAS-928 (Grok round 3): after an `expired` confirm the sheet goes back
    // to the form with the same client. «Applied» belongs to number A only.
    test(
      'a typed code for a new number B after A was applied puts B on Auth',
      () async {
        stubVerify((cb) async => cb.sent('id-a', 1));
        await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () {},
          onFailed: (_) {},
        );
        await client.confirmCode('111111');
        expect(client.isApplied, isTrue);

        stubVerify((cb) async => cb.sent('id-b', 2));
        await client.sendCode(
          e164Phone: '+201000000003',
          onAutoVerified: () {},
          onFailed: (_) {},
        );
        expect(client.isApplied, isFalse);
        await client.confirmCode('222222');
        expect(linked, hasLength(2));
        expect(linked.last.verificationId, 'id-b');
        expect(linked.last.smsCode, '222222');
        expect(client.isApplied, isTrue);
      },
    );

    test('an instant verification for a new number B after A was applied puts '
        'B on Auth', () async {
      stubVerify((cb) async => cb.completed(_FakeCredential()));
      var autoVerified = 0;
      await client.sendCode(
        e164Phone: '+201000000002',
        onAutoVerified: () => autoVerified++,
        onFailed: (_) {},
      );
      expect(linked, hasLength(1));

      final result = await client.sendCode(
        e164Phone: '+201000000003',
        onAutoVerified: () => autoVerified++,
        onFailed: (_) {},
      );
      expect(result, PhoneChangeSendResult.verified);
      expect(linked, hasLength(2));
      expect(autoVerified, 2);
    });

    test(
      'a send to a new number does not reuse the old id or resend token',
      () async {
        stubVerify((cb) async => cb.sent('id-a', 1));
        await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () {},
          onFailed: (_) {},
        );
        stubVerify(
          (cb) async =>
              cb.failed(FirebaseAuthException(code: 'too-many-requests')),
        );
        await client.sendCode(
          e164Phone: '+201000000003',
          onAutoVerified: () {},
          onFailed: (_) {},
        );
        await expectLater(
          client.confirmCode('123456'),
          throwsA(
            isA<FirebaseAuthException>().having(
              (e) => e.code,
              'code',
              'missing-verification-id',
            ),
          ),
        );
        expect(linked, isEmpty);
      },
    );

    test(
      'a late callback of the old number A does nothing after a send to B',
      () async {
        late PhoneVerificationCompleted completedA;
        late PhoneCodeSent sentA;
        stubVerify((cb) async {
          completedA = cb.completed;
          sentA = cb.sent;
          cb.sent('id-a', 1);
        });
        await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () {},
          onFailed: (_) {},
        );
        stubVerify((cb) async => cb.sent('id-b', 2));
        await client.sendCode(
          e164Phone: '+201000000003',
          onAutoVerified: () {},
          onFailed: (_) {},
        );

        sentA('id-a-late', 3);
        completedA(_FakeCredential());
        await Future<void>.delayed(Duration.zero);
        expect(
          linked,
          isEmpty,
          reason: 'A must not go on Auth while B is pending',
        );
        await client.confirmCode('222222');
        expect(linked.single.verificationId, 'id-b');
      },
    );

    test('an instant verification of A that finishes after a send to B does '
        'not report verified', () async {
      final link = Completer<UserCredential>();
      when(() => user.linkWithCredential(any())).thenAnswer((inv) {
        linked.add(inv.positionalArguments.first as PhoneAuthCredential);
        return link.future;
      });
      stubVerify((cb) async => cb.completed(_FakeCredential()));
      var autoVerified = 0;
      final sendA = client.sendCode(
        e164Phone: '+201000000002',
        onAutoVerified: () => autoVerified++,
        onFailed: (_) {},
      );
      await Future<void>.delayed(Duration.zero);
      stubVerify((cb) async => cb.sent('id-b', 2));
      await client.sendCode(
        e164Phone: '+201000000003',
        onAutoVerified: () {},
        onFailed: (_) {},
      );
      link.complete(_FakeUserCredential());
      expect(await sendA, PhoneChangeSendResult.sent);
      expect(autoVerified, 0);
      expect(client.isApplied, isFalse, reason: 'B is not on Auth yet');
    });
  });

  // TAS-1005: the new number is proved on the probe app, never on the
  // delegate's own user.
  group('probe app (TAS-1005)', () {
    late _MockAuth probe;
    late _MockUser delegate;
    late _MockUser probeUser;

    setUp(() {
      probe = _MockAuth();
      delegate = _MockUser();
      probeUser = _MockUser();
      when(() => auth.currentUser).thenReturn(delegate);
      client = PhoneChangeOtpClient(auth, probeAuth: () async => probe);
    });

    test(
      'sends on the probe app, signs in there, keeps its token, signs out',
      () async {
        when(
          () => probe.verifyPhoneNumber(
            phoneNumber: any(named: 'phoneNumber'),
            timeout: any(named: 'timeout'),
            forceResendingToken: any(named: 'forceResendingToken'),
            verificationCompleted: any(named: 'verificationCompleted'),
            verificationFailed: any(named: 'verificationFailed'),
            codeSent: any(named: 'codeSent'),
            codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
          ),
        ).thenAnswer((invocation) async {
          final sent = invocation.namedArguments[#codeSent] as PhoneCodeSent;
          sent('vid', 7);
        });
        final cred = _MockUserCredential();
        when(() => cred.user).thenReturn(probeUser);
        when(
          () => probeUser.getIdToken(),
        ).thenAnswer((_) async => 'probe-token');
        when(
          () => probe.signInWithCredential(any()),
        ).thenAnswer((_) async => cred);
        when(() => probe.signOut()).thenAnswer((_) async {});

        expect(client.usesProbe, isTrue);
        final result = await client.sendCode(
          e164Phone: '+201000000002',
          onAutoVerified: () {},
          onFailed: (_) {},
        );
        expect(result, PhoneChangeSendResult.sent);
        await client.confirmCode('123456');

        expect(client.probeIdToken, 'probe-token');
        verify(() => probe.signOut()).called(1);
        verifyNever(
          () => auth.verifyPhoneNumber(
            phoneNumber: any(named: 'phoneNumber'),
            timeout: any(named: 'timeout'),
            forceResendingToken: any(named: 'forceResendingToken'),
            verificationCompleted: any(named: 'verificationCompleted'),
            verificationFailed: any(named: 'verificationFailed'),
            codeSent: any(named: 'codeSent'),
            codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
          ),
        );
        verifyNever(() => delegate.updatePhoneNumber(any()));
        verifyNever(() => delegate.linkWithCredential(any()));
      },
    );

    test('a wrong code keeps no token and still signs nothing in', () async {
      when(
        () => probe.verifyPhoneNumber(
          phoneNumber: any(named: 'phoneNumber'),
          timeout: any(named: 'timeout'),
          forceResendingToken: any(named: 'forceResendingToken'),
          verificationCompleted: any(named: 'verificationCompleted'),
          verificationFailed: any(named: 'verificationFailed'),
          codeSent: any(named: 'codeSent'),
          codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
        ),
      ).thenAnswer((invocation) async {
        (invocation.namedArguments[#codeSent] as PhoneCodeSent)('vid', 7);
      });
      when(
        () => probe.signInWithCredential(any()),
      ).thenThrow(FirebaseAuthException(code: 'invalid-verification-code'));

      await client.sendCode(
        e164Phone: '+201000000002',
        onAutoVerified: () {},
        onFailed: (_) {},
      );
      await expectLater(
        client.confirmCode('000000'),
        throwsA(isA<FirebaseAuthException>()),
      );
      expect(client.probeIdToken, isNull);
      expect(client.isApplied, isFalse);
    });
  });
}

class _FakeUserCredential extends Fake implements UserCredential {}
