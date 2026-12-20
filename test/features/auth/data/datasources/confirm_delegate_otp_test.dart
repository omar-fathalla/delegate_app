import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:delegate_app/features/auth/data/datasources/firebase_phone_otp.dart';
import 'package:delegate_app/features/auth/domain/phone_otp.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _MockConfirmApi extends Mock implements ConfirmDelegateOtpApi {}

class _MockIdTokenResult extends Mock implements IdTokenResult {}

class _MockUserCredential extends Mock implements UserCredential {}

class _FakeCredential extends Fake implements PhoneAuthCredential {}

void main() {
  late _MockAuth auth;
  late _MockUser user;
  late _MockConfirmApi confirmApi;
  late _MockUserCredential userCredential;
  late FirebaseDelegatePhoneOtpClient client;

  setUpAll(() {
    registerFallbackValue(_FakeCredential());
  });

  setUp(() {
    auth = _MockAuth();
    user = _MockUser();
    confirmApi = _MockConfirmApi();
    userCredential = _MockUserCredential();
    client = FirebaseDelegatePhoneOtpClient(auth, confirmOtpApi: confirmApi);
    when(() => auth.currentUser).thenReturn(user);
    when(
      () => user.linkWithCredential(any()),
    ).thenAnswer((_) async => userCredential);
  });

  void stubToken({required bool otpRequired}) {
    final token = _MockIdTokenResult();
    when(() => token.claims).thenReturn({'otp_required': otpRequired});
    when(() => user.getIdTokenResult()).thenAnswer((_) async => token);
    when(() => user.getIdToken(any())).thenAnswer((_) async => 'refreshed');
  }

  test('after link, confirms possession and refreshes the ID token', () async {
    stubToken(otpRequired: true);
    when(() => confirmApi.confirm()).thenAnswer((_) async {});

    await client.confirmCode(verificationId: 'vid', smsCode: '123456');

    verify(() => confirmApi.confirm()).called(1);
    verify(() => user.getIdToken(true)).called(1);
  });

  test('when otp is not required, an unavailable confirm is ignored', () async {
    stubToken(otpRequired: false);
    when(
      () => confirmApi.confirm(),
    ).thenThrow(const ConfirmDelegateOtpException('unavailable'));

    await client.confirmCode(verificationId: 'vid', smsCode: '123456');

    verify(() => confirmApi.confirm()).called(1);
    verifyNever(() => user.getIdToken(true));
  });

  test('when otp is required, an unavailable confirm fails the link', () async {
    stubToken(otpRequired: true);
    when(
      () => confirmApi.confirm(),
    ).thenThrow(const ConfirmDelegateOtpException('unavailable'));

    await expectLater(
      client.confirmCode(verificationId: 'vid', smsCode: '123456'),
      throwsA(
        isA<PhoneOtpLinkException>().having(
          (e) => e.failure,
          'failure',
          PhoneOtpLinkFailure.other,
        ),
      ),
    );
  });

  test('phone mismatch from confirm surfaces as a link failure', () async {
    stubToken(otpRequired: true);
    when(
      () => confirmApi.confirm(),
    ).thenThrow(const ConfirmDelegateOtpException('phone_mismatch'));

    await expectLater(
      client.confirmCode(verificationId: 'vid', smsCode: '123456'),
      throwsA(
        isA<PhoneOtpLinkException>().having(
          (e) => e.message,
          'message',
          phoneOtpAlreadyInUseMessage,
        ),
      ),
    );
  });

  // TAS-746: the OTP screen words errors from the failure kind.
  for (final entry in const {
    'phone_mismatch': PhoneOtpLinkFailure.credentialAlreadyInUse,
    'not_signed_in': PhoneOtpLinkFailure.notSignedIn,
    'phone_not_linked': PhoneOtpLinkFailure.other,
  }.entries) {
    test('confirm reason ${entry.key} maps to ${entry.value.name}', () async {
      stubToken(otpRequired: true);
      when(
        () => confirmApi.confirm(),
      ).thenThrow(ConfirmDelegateOtpException(entry.key));

      await expectLater(
        client.confirmCode(verificationId: 'vid', smsCode: '123456'),
        throwsA(
          isA<PhoneOtpLinkException>()
              .having((e) => e.failure, 'failure', entry.value)
              .having(
                (e) => e.message,
                'message',
                messageForPhoneOtpFailure(entry.value),
              ),
        ),
      );
    });
  }

  // TAS-896: delegateLoginV2 links the login phone before the OTP step.
  group('server-linked phone (TAS-896)', () {
    test(
      'reauthenticates instead of linking, refreshes, then confirms',
      () async {
        stubToken(otpRequired: true);
        when(() => user.phoneNumber).thenReturn('+201500000003');
        when(
          () => user.reauthenticateWithCredential(any()),
        ).thenAnswer((_) async => userCredential);
        final calls = <String>[];
        when(() => user.getIdToken(true)).thenAnswer((_) async {
          calls.add('refresh');
          return 'refreshed';
        });
        when(() => confirmApi.confirm()).thenAnswer((_) async {
          calls.add('confirm');
        });

        await client.confirmCode(verificationId: 'vid', smsCode: '123456');

        verify(() => user.reauthenticateWithCredential(any())).called(1);
        verifyNever(() => user.linkWithCredential(any()));
        expect(calls, ['refresh', 'confirm', 'refresh']);
      },
    );

    test(
      'a wrong code on reauthenticate is the invalid-code failure',
      () async {
        stubToken(otpRequired: true);
        when(() => user.phoneNumber).thenReturn('+201500000003');
        when(
          () => user.reauthenticateWithCredential(any()),
        ).thenThrow(FirebaseAuthException(code: 'invalid-verification-code'));

        await expectLater(
          client.confirmCode(verificationId: 'vid', smsCode: '000000'),
          throwsA(
            isA<PhoneOtpLinkException>().having(
              (e) => e.failure,
              'failure',
              PhoneOtpLinkFailure.invalidCode,
            ),
          ),
        );
        verifyNever(() => confirmApi.confirm());
      },
    );

    for (final reason in ['otp_session_missing', 'stale_phone_auth']) {
      test('$reason sends the delegate back to sign in', () {
        expect(
          failureForConfirmReason(reason),
          PhoneOtpLinkFailure.notSignedIn,
        );
      });
    }

    test('the code goes to the phone the server linked', () {
      expect(otpTargetPhone('+201500000003', '+201000000000'), '+201500000003');
      expect(otpTargetPhone(null, '+201000000000'), '+201000000000');
      expect(otpTargetPhone('  ', '+201000000000'), '+201000000000');
    });
  });
}
