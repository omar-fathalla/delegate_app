// TAS-826: setDelegateHold failure text follows the app language. English has
// no Arabic letter; Arabic keeps the exact text the screen showed before
// (Maestro flows read it).
import 'package:delegate_app/features/admin/data/datasources/delegate_hold_remote.dart';
import 'package:delegate_app/features/admin/presentation/utils/delegate_hold_failure_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show Locale;

final _arabic = RegExp(r'[؀-ۿ]');

/// The Arabic text each reason showed before TAS-826
/// (`delegateHoldFailureMessage` on origin/dev @ 6e477369).
const _arabicBefore = <String, String>{
  'caller_not_allowed': 'ليس لديك صلاحية إيقاف أو إعادة تفعيل هذا المندوب.',
  'caller_not_staff': 'ليس لديك صلاحية إيقاف أو إعادة تفعيل هذا المندوب.',
  'permission-denied': 'ليس لديك صلاحية إيقاف أو إعادة تفعيل هذا المندوب.',
  'out_of_scope': 'هذا المندوب خارج نطاق صلاحيتك.',
  'caller_inactive': 'حسابك غير نشط.',
  'status_not_actionable': 'لا يمكن تغيير حالة هذا المندوب حالياً.',
  'hold_not_present': 'هذا الإيقاف غير موجود على حساب المندوب.',
  'hold_not_allowed': 'لا يمكنك رفع هذا الإيقاف.',
  // TAS-721 (merged with TAS-826): the text PR #907 added for this reason.
  'seeded_hold_not_allowed':
      'هذا الإيقاف قديم وسببه غير معروف، ويرفعه الدعم الفني أو مدير النظام فقط.',
  // Reasons with no text of their own, plus the SDK codes and the catch-all.
  'sign_in_required': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'invalid_target': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'invalid_hold': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'invalid_op': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'note_required': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'delegate_not_found': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'failed_precondition': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'unavailable': 'تعذر إتمام العملية. حاول مرة أخرى.',
  'deadline-exceeded': 'تعذر إتمام العملية. حاول مرة أخرى.',
  delegateHoldUnknownReason: 'تعذر إتمام العملية. حاول مرة أخرى.',
};

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  test('English: every reason has English text, no Arabic letter', () {
    for (final reason in _arabicBefore.keys) {
      final text = delegateHoldFailureText(en, reason);
      expect(text.trim(), isNotEmpty, reason: reason);
      expect(text, isNot(matches(_arabic)), reason: reason);
    }
  });

  test('English: known reasons keep their own meaning', () {
    expect(delegateHoldFailureText(en, 'out_of_scope'), en.supDelOutOfScope);
    expect(
      delegateHoldFailureText(en, 'hold_not_allowed'),
      en.supDelHoldNotAllowed,
    );
    expect(
      delegateHoldFailureText(en, 'hold_not_present'),
      en.supDelHoldMissing,
    );
    expect(
      delegateHoldFailureText(en, 'caller_inactive'),
      en.supDelHoldCallerInactive,
    );
    expect(
      delegateHoldFailureText(en, 'status_not_actionable'),
      en.supDelHoldStatusNotActionable,
    );
    expect(
      delegateHoldFailureText(en, 'permission-denied'),
      en.supDelHoldNoPermission,
    );
    expect(delegateHoldFailureText(en, 'unavailable'), en.supDelHoldFailed);
    // A permission failure must not read as the general "try again".
    expect(
      delegateHoldFailureText(en, 'caller_not_allowed'),
      isNot(en.supDelHoldFailed),
    );
  });

  test('Arabic: the text is unchanged, letter for letter', () {
    _arabicBefore.forEach((reason, before) {
      expect(delegateHoldFailureText(ar, reason), before, reason: reason);
    });
  });
}
