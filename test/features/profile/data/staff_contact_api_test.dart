// TAS-49: helpers for the staff phone / email change.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/profile/data/staff_contact_api.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('staffEmailNeedsSync', () {
    test('a confirmed new Auth email needs a sync', () {
      expect(
        staffEmailNeedsSync('new@example.test', 'old@example.test'),
        isTrue,
      );
      expect(staffEmailNeedsSync('New@Example.test', null), isTrue);
    });
    test('same email (any case / spaces) or no Auth email does not', () {
      expect(
        staffEmailNeedsSync('a@example.test', ' A@Example.TEST '),
        isFalse,
      );
      expect(staffEmailNeedsSync(null, 'a@example.test'), isFalse);
      expect(staffEmailNeedsSync('', 'a@example.test'), isFalse);
    });
  });

  group('staffContactErrorMessage', () {
    FirebaseFunctionsException err(String code, [String? reason]) =>
        FirebaseFunctionsException(
          code: code,
          message: 'x',
          details: reason == null ? null : {'reason': reason},
        );
    test(
      'maps server reasons to the Arabic ARB texts (same words as before)',
      () {
        final ar = lookupAppLocalizations(const Locale('ar'));
        expect(
          staffContactErrorMessage(err('already-exists', 'phone_taken'), ar),
          'الرقم ده مسجل على حساب تاني.',
        );
        expect(
          staffContactErrorMessage(err('invalid-argument', 'bad_phone'), ar),
          'اكتب رقم موبايل مصري صحيح.',
        );
        expect(
          staffContactErrorMessage(err('permission-denied', 'not_staff'), ar),
          'تغيير الرقم من هنا للموظفين بس.',
        );
        expect(
          staffContactErrorMessage(
            err('permission-denied', 'delegate_token'),
            ar,
          ),
          'تغيير الرقم من هنا للموظفين بس.',
        );
        expect(
          staffContactErrorMessage(err('unavailable'), ar),
          'مفيش اتصال بالسيرفر، جرّب تاني.',
        );
        expect(
          staffContactErrorMessage(
            err('resource-exhausted', 'rate_limited'),
            ar,
          ),
          'محاولات كتير. جرّب تاني بعد ساعة.',
        );
        expect(
          staffContactErrorMessage(Exception('x'), ar),
          'حصل خطأ أثناء التحديث، جرّب تاني.',
        );
      },
    );
    test('English texts are English', () {
      final en = lookupAppLocalizations(const Locale('en'));
      expect(
        staffContactErrorMessage(err('already-exists', 'phone_taken'), en),
        'This number is registered to another account.',
      );
      expect(
        staffContactErrorMessage(Exception('x'), en),
        isNot(matches(RegExp(r'[\u0600-\u06FF]'))),
      );
    });
  });

  group('staffEmailAuthErrorMessage (TAS-510)', () {
    final ar = lookupAppLocalizations(const Locale('ar'));
    const signInAgain = 'لأمان حسابك، اخرج وادخل من جديد، وبعدين جرّب تاني.';
    test('known Auth codes get their own text', () {
      expect(
        staffEmailAuthErrorMessage('network-request-failed', ar),
        'مفيش اتصال بالسيرفر، جرّب تاني.',
      );
      expect(
        staffEmailAuthErrorMessage('too-many-requests', ar),
        'محاولات كتير. استنى شوية وجرّب تاني.',
      );
      for (final c in [
        'requires-recent-login',
        'user-token-expired',
        'user-disabled',
        'user-not-found',
        'no-current-user',
      ]) {
        expect(staffEmailAuthErrorMessage(c, ar), signInAgain, reason: c);
      }
      expect(
        staffEmailAuthErrorMessage('email-already-in-use', ar),
        'الإيميل ده مستعمل في حساب تاني.',
      );
      expect(staffEmailAuthErrorMessage('invalid-email', ar), ar.invalidEmail2);
    });
    test('an unknown code is null (the caller shows a problem number)', () {
      expect(staffEmailAuthErrorMessage('internal-error', ar), isNull);
    });
    test('English texts are English', () {
      final en = lookupAppLocalizations(const Locale('en'));
      for (final c in [
        'too-many-requests',
        'requires-recent-login',
        'email-already-in-use',
      ]) {
        expect(
          staffEmailAuthErrorMessage(c, en),
          isNot(matches(RegExp(r'[\u0600-\u06FF]'))),
          reason: c,
        );
      }
      expect(
        en.staffEmailLinkSentIfFree,
        isNot(matches(RegExp(r'[\u0600-\u06FF]'))),
      );
    });
  });
}
