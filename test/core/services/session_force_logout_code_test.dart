// TAS-875: the delegate never sees a raw code (id_card_changed) after a
// forced sign-out; the server's forceLogoutCode picks a localized message.
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const serverText =
      'بطاقتك اتغيرت ومستنية مراجعة الإدارة. هتقدر تدخل أول ما تتراجع.';

  test(
    'forceLogoutCode id_card_changed: the app message, never the stored text',
    () {
      final m = SessionManagementService.forcedSignOutMessage({
        'forceLogoutCode': 'id_card_changed',
        'forceLogoutReason': serverText,
      });
      expect(m.kind, DelegateMessage.idCardChanged);
      expect(m.adminReason, isNull);
    },
  );

  test('an admin reason without a code shows as written', () {
    final m = SessionManagementService.forcedSignOutMessage({
      'forceLogoutReason': 'تحديث بيانات الشركة',
    });
    expect(m.kind, DelegateMessage.signInAgain);
    expect(m.adminReason, 'تحديث بيانات الشركة');
  });

  test(
    'a code-shaped reason (old server, TAS-857 on tashil-dev) falls back to the default body',
    () {
      final m = SessionManagementService.forcedSignOutMessage({
        'forceLogoutReason': 'id_card_changed',
      });
      expect(m.kind, DelegateMessage.signInAgain);
      expect(m.adminReason, isNull);
    },
  );

  test('a one-word English admin reason (no underscore) still shows', () {
    for (final reason in ['test', 'update', 'Update_now', 'id card changed']) {
      final m = SessionManagementService.forcedSignOutMessage({
        'forceLogoutReason': reason,
      });
      expect(m.adminReason, reason, reason: reason);
    }
  });

  test(
    'looksLikeCode needs at least one underscore between lower-case words',
    () {
      expect(SessionManagementService.looksLikeCode('id_card_changed'), isTrue);
      expect(SessionManagementService.looksLikeCode(' a1_b2 '), isTrue);
      expect(SessionManagementService.looksLikeCode('test'), isFalse);
      expect(SessionManagementService.looksLikeCode('_x'), isFalse);
      expect(SessionManagementService.looksLikeCode(null), isFalse);
    },
  );

  test('another code value is not treated as the ID card case', () {
    final m = SessionManagementService.forcedSignOutMessage({
      'forceLogoutCode': 'something_else',
      'forceLogoutReason': 'سبب الأدمن',
    });
    expect(m.kind, DelegateMessage.signInAgain);
    expect(m.adminReason, 'سبب الأدمن');
  });

  for (final entry in const {
    'ar': 'بطاقتك اتغيرت ومستنية مراجعة الإدارة. هتقدر تدخل أول ما تتراجع.',
    'en':
        "Your ID card was changed and is waiting for the administration's review. You can sign in once it is reviewed.",
  }.entries) {
    test(
      'idCardChanged words in ${entry.key}: title of sign-in-again, the card body',
      () async {
        final l = await AppLocalizations.delegate.load(Locale(entry.key));
        final t = delegateMessageText(l, DelegateMessage.idCardChanged);
        expect(t.title, l.delegateMsgSignInAgainTitle);
        expect(t.body, entry.value);
        expect(t.body, isNot(contains('id_card_changed')));
        expect(t.actions, const [DelegateMessageAction.ok]);
      },
    );
  }
}
