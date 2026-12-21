// TAS-967: the profile screen finishes a phone change whose confirm failed
// after the new number reached Auth.
import 'package:delegate_app/features/profile/data/phone_change/delegate_phone_change_api.dart';
import 'package:delegate_app/features/profile/data/phone_change/phone_change_resume.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('phoneChangeNeedsResume', () {
    test('same number in any form: nothing to do', () {
      expect(
        phoneChangeNeedsResume(
          authPhone: '+201000000001',
          profilePhone: '01000000001',
        ),
        isFalse,
      );
    });
    test('no Auth number (custom token session) or no profile number', () {
      expect(
        phoneChangeNeedsResume(authPhone: null, profilePhone: '01000000001'),
        isFalse,
      );
      expect(
        phoneChangeNeedsResume(authPhone: '+201000000002', profilePhone: ''),
        isFalse,
      );
    });
    test('Auth on another number', () {
      expect(
        phoneChangeNeedsResume(
          authPhone: '+201000000002',
          profilePhone: '01000000001',
        ),
        isTrue,
      );
    });
  });

  group('resumePendingPhoneChange', () {
    test('does not call the server when the numbers match', () async {
      var calls = 0;
      final r = await resumePendingPhoneChange(
        authPhone: '+201000000001',
        profilePhone: '01000000001',
        confirm: () async {
          calls++;
          return '01000000001';
        },
      );
      expect(r, isNull);
      expect(calls, 0);
    });

    test('returns the stored number when the server finishes it', () async {
      final r = await resumePendingPhoneChange(
        authPhone: '+201000000002',
        profilePhone: '01000000001',
        confirm: () async => '01000000002',
      );
      expect(r, '01000000002');
    });

    test('no request / not verified / expired are silent, no retry', () async {
      for (final f in [
        PhoneChangeFailure.expired,
        PhoneChangeFailure.notVerified,
        PhoneChangeFailure.noProfile,
      ]) {
        var calls = 0;
        final r = await resumePendingPhoneChange(
          authPhone: '+201000000002',
          profilePhone: '01000000001',
          retryDelay: Duration.zero,
          confirm: () async {
            calls++;
            throw PhoneChangeException(f);
          },
        );
        expect(r, isNull);
        expect(calls, 1, reason: '$f');
      }
    });

    test('a network error is retried once', () async {
      var calls = 0;
      final r = await resumePendingPhoneChange(
        authPhone: '+201000000002',
        profilePhone: '01000000001',
        retryDelay: Duration.zero,
        confirm: () async {
          calls++;
          if (calls == 1)
            throw const PhoneChangeException(PhoneChangeFailure.other);
          return '01000000002';
        },
      );
      expect(r, '01000000002');
      expect(calls, 2);
    });
  });

  test('profile_changed asks to start again', () {
    expect(
      phoneChangeFailureFor('profile_changed'),
      PhoneChangeFailure.expired,
    );
  });
}
