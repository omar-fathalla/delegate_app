// TAS-505: each failure of the password change gets its own text and place.
import 'package:delegate_app/features/profile/presentation/utils/change_password_errors.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));
  ChangePasswordError? auth(String code) =>
      changePasswordErrorFor(FirebaseAuthException(code: code), ar);

  test('a wrong current password goes on the current field', () {
    for (final c in [
      'invalid-credential',
      'wrong-password',
      'user-mismatch',
      'user-not-found',
      'INVALID_LOGIN_CREDENTIALS',
    ]) {
      expect(auth(c), (
        text: 'كلمة السر الحالية غلط.',
        field: ChangePasswordErrorField.current,
      ), reason: c);
    }
    expect(
      changePasswordErrorFor(
        const ChangePasswordException(ChangePasswordFailure.wrongCurrent),
        ar,
      )?.field,
      ChangePasswordErrorField.current,
    );
  });

  test('weak-password goes on the new field', () {
    expect(auth('weak-password'), (
      text: ar.passwordMin6,
      field: ChangePasswordErrorField.next,
    ));
  });

  test('tries, network and sign-in-again go under the fields', () {
    expect(auth('too-many-requests'), (
      text: 'محاولات غلط كتير. استنى شوية وجرّب تاني.',
      field: ChangePasswordErrorField.general,
    ));
    expect(
      auth('network-request-failed')?.text,
      'مفيش اتصال بالسيرفر، جرّب تاني.',
    );
    expect(
      auth('requires-recent-login')?.text,
      'لأمان حسابك، اخرج وادخل من جديد، وبعدين جرّب تاني.',
    );
    expect(auth('user-token-expired')?.field, ChangePasswordErrorField.general);
  });

  test(
    'the flow failures that used to be Arabic Exceptions have ARB texts',
    () {
      expect(
        changePasswordErrorFor(
          const ChangePasswordException(ChangePasswordFailure.noEmail),
          ar,
        )?.field,
        ChangePasswordErrorField.general,
      );
      expect(
        changePasswordErrorFor(
          const ChangePasswordException(ChangePasswordFailure.mfaUnsupported),
          ar,
        )?.text,
        contains('تحقق بخطوتين'),
      );
    },
  );

  test('unknown errors are null (the caller shows a problem number)', () {
    expect(auth('internal-error'), isNull);
    expect(changePasswordErrorFor(StateError('x'), ar), isNull);
  });

  test('English texts are English', () {
    final en = lookupAppLocalizations(const Locale('en'));
    for (final e in [
      FirebaseAuthException(code: 'invalid-credential'),
      FirebaseAuthException(code: 'too-many-requests'),
      FirebaseAuthException(code: 'requires-recent-login'),
      const ChangePasswordException(ChangePasswordFailure.noEmail),
      const ChangePasswordException(ChangePasswordFailure.mfaUnsupported),
    ]) {
      expect(
        changePasswordErrorFor(e, en)!.text,
        isNot(matches(RegExp(r'[\u0600-\u06FF]'))),
        reason: '$e',
      );
    }
  });
}
