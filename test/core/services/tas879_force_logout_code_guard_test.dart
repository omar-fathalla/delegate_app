// TAS-879: a stale forceLogoutCode (left on the doc when a later sign-out
// wrote its own reason without clearing it) must not show «your ID card
// changed»; and the reason text comes with the kind.
import 'dart:io';

import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:flutter_test/flutter_test.dart';

typedef S = SessionManagementService;

void main() {
  test(
    'code + the server sentence: the ID card case, reason = the sentence',
    () {
      final m = S.forcedSignOutMessage({
        'forceLogoutCode': 'id_card_changed',
        'forceLogoutReason': S.idCardChangedLogoutMessage,
      });
      expect(m.kind, DelegateMessage.idCardChanged);
      expect(m.adminReason, isNull);
      expect(m.reason, S.idCardChangedLogoutMessage);
    },
  );

  test(
    'stale code + another admin reason (1.15.1 forceLogoutDelegate): the admin reason',
    () {
      final m = S.forcedSignOutMessage({
        'forceLogoutCode': 'id_card_changed',
        'forceLogoutReason': 'تحديث بيانات الشركة',
      });
      expect(m.kind, DelegateMessage.signInAgain);
      expect(m.adminReason, 'تحديث بيانات الشركة');
      expect(m.reason, 'تحديث بيانات الشركة');
    },
  );

  test(
    'stale code on a company doc (1.15.1 forceLogoutCompany default text)',
    () {
      const oldDefault = 'تم إنهاء جلسات المناديب من الإدارة';
      final m = S.forcedSignOutMessage({
        'forceLogoutCode': 'id_card_changed',
        'forceLogoutReason': oldDefault,
      }, defaultReason: S.companyWideLogoutDefaultReason);
      expect(m.kind, DelegateMessage.signInAgain);
      expect(m.reason, oldDefault);
    },
  );

  test('stale code and no reason: the default body for the doc kind', () {
    final m = S.forcedSignOutMessage({'forceLogoutCode': 'id_card_changed'});
    expect(m.kind, DelegateMessage.signInAgain);
    expect(m.adminReason, isNull);
    expect(m.reason, S.companyLogoutDefaultReason);
    final c = S.forcedSignOutMessage({
      'forceLogoutCode': 'id_card_changed',
    }, defaultReason: S.companyWideLogoutDefaultReason);
    expect(c.reason, S.companyWideLogoutDefaultReason);
  });

  test('a code-shaped reason falls back to the default body in reason', () {
    final m = S.forcedSignOutMessage({'forceLogoutReason': 'id_card_changed'});
    expect(m.adminReason, isNull);
    expect(m.reason, S.companyLogoutDefaultReason);
  });

  test(
    'the app sentence equals ID_CARD_CHANGED_LOGOUT_MESSAGE on the server',
    () {
      final src = File(
        'functions/src/force_logout_logic.ts',
      ).readAsStringSync();
      final match = RegExp(
        r'''export const ID_CARD_CHANGED_LOGOUT_MESSAGE =\s*(["'])(.*?)\1''',
      ).firstMatch(src);
      expect(
        match,
        isNotNull,
        reason: 'constant not found in force_logout_logic.ts',
      );
      expect(match!.group(2), S.idCardChangedLogoutMessage);
    },
  );
}
