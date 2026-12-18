import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('every message has words in Arabic and English', () {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      test(locale.languageCode, () async {
        final l = await AppLocalizations.delegate.load(locale);
        for (final m in DelegateMessage.values) {
          final t = delegateMessageText(l, m, problemCode: 'ABC234');
          expect(t.title.trim(), isNotEmpty, reason: m.name);
          expect(t.body.trim(), isNotEmpty, reason: m.name);
          expect(t.actions, isNotEmpty, reason: m.name);
          // Short title (2-4 words) and no raw codes or English in Arabic.
          expect(
            t.title.split(' ').length,
            lessThanOrEqualTo(6),
            reason: m.name,
          );
          if (locale.languageCode == 'ar') {
            expect(
              RegExp(
                r'[A-Za-z]',
              ).hasMatch(t.title + t.body.replaceAll('ABC234', '')),
              isFalse,
              reason: m.name,
            );
          }
        }
      });
    }
  });

  test('ARB: every delegateMsg key is in both files', () {
    Set<String> keys(String f) =>
        (jsonDecode(File(f).readAsStringSync()) as Map).keys
            .cast<String>()
            .where((k) => k.startsWith('delegateMsg'))
            .toSet();
    final ar = keys('lib/l10n/app_ar.arb');
    final en = keys('lib/l10n/app_en.arb');
    expect(ar, isNotEmpty);
    expect(ar, en);
  });

  test('forced sign-out: the admin reason under the fixed title', () async {
    final l = await AppLocalizations.delegate.load(const Locale('ar'));
    final withReason = delegateMessageText(
      l,
      DelegateMessage.signInAgain,
      detail: 'تحديث بيانات الشركة',
    );
    expect(withReason.title, l.delegateMsgSignInAgainTitle);
    expect(withReason.body, 'تحديث بيانات الشركة');
    final none = delegateMessageText(
      l,
      DelegateMessage.signInAgain,
      detail: ' ',
    );
    expect(none.body, l.delegateMsgSignInAgainBody);
  });

  test('unexpected shows the problem number', () async {
    final l = await AppLocalizations.delegate.load(const Locale('ar'));
    final t = delegateMessageText(
      l,
      DelegateMessage.unexpected,
      problemCode: 'K7P2QX',
    );
    expect(t.body, contains('K7P2QX'));
  });

  test(
    'TAS-682: wrong phone / wrong national ID codes, words and buttons',
    () async {
      expect(
        delegateMessageForAuthCode('delegate_wrong_phone'),
        DelegateMessage.wrongPhone,
      );
      expect(
        delegateMessageForAuthCode('delegate_wrong_national_id'),
        DelegateMessage.wrongNationalId,
      );
      final ar = await AppLocalizations.delegate.load(const Locale('ar'));
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      final phone = delegateMessageText(ar, DelegateMessage.wrongPhone);
      expect(phone.body, contains('رقم الموبايل ده مش متسجل عليك'));
      expect(phone.body, contains('كلّم المشرف'));
      final nid = delegateMessageText(ar, DelegateMessage.wrongNationalId);
      expect(nid.body, contains('رقم البطاقة اللي كتبته غلط'));
      expect(nid.body, contains('كلّم المشرف'));
      for (final m in const [
        DelegateMessage.wrongPhone,
        DelegateMessage.wrongNationalId,
      ]) {
        expect(delegateMessageText(ar, m).actions, [
          DelegateMessageAction.contactSupervisor,
          DelegateMessageAction.retry,
        ]);
        expect(delegateMessageText(en, m).body, isNot(contains('رقم')));
      }
      // The two are not the generic message.
      expect(
        phone.body,
        isNot(delegateMessageText(ar, DelegateMessage.badCredentials).body),
      );
    },
  );

  test('auth codes map to messages; unknown codes keep their text', () {
    expect(
      delegateMessageForAuthCode('invalid_credentials'),
      DelegateMessage.badCredentials,
    );
    expect(
      delegateMessageForAuthCode('rate_limited'),
      DelegateMessage.tooManyAttempts,
    );
    expect(
      delegateMessageForAuthCode('no_network'),
      DelegateMessage.noInternet,
    );
    expect(
      delegateMessageForAuthCode('slow_network'),
      DelegateMessage.slowNetwork,
    );
    expect(
      delegateMessageForAuthCode('unavailable'),
      DelegateMessage.serverDown,
    );
    expect(
      delegateMessageForAuthCode('account_inactive'),
      DelegateMessage.accountStopped,
    );
    expect(
      delegateMessageForAuthCode('invalid_device'),
      DelegateMessage.deviceUnreadable,
    );
    expect(
      delegateMessageForAuthCode('permission_denied'),
      DelegateMessage.notAllowed,
    );
    expect(
      delegateMessageForAuthCode('unexpected'),
      DelegateMessage.unexpected,
    );
    // TAS-450: one message per inactiveReason (sections 1.4 to 1.8).
    expect(
      delegateMessageForAuthCode('account_pending'),
      DelegateMessage.pendingReview,
    );
    expect(
      delegateMessageForAuthCode('account_suspended'),
      DelegateMessage.suspended,
    );
    expect(
      delegateMessageForAuthCode('subscription_expired'),
      DelegateMessage.subscriptionExpired,
    );
    expect(
      delegateMessageForAuthCode('billing_cycle_reset'),
      DelegateMessage.billingCycleReset,
    );
    expect(
      delegateMessageForAuthCode('account_rejected'),
      DelegateMessage.rejected,
    );
    expect(delegateMessageForAuthCode('device_mismatch'), isNull);
    expect(delegateMessageForAuthCode(null), isNull);
  });

  group('held delegate document picks the message (TAS-367 data)', () {
    test('holds', () {
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'holds': {'subscription_expired': {}},
        }),
        DelegateMessage.subscriptionExpired,
      );
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'holds': {'billing_cycle_reset': {}},
        }),
        DelegateMessage.billingCycleReset,
      );
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'holds': {'admin_suspend': {}},
        }),
        DelegateMessage.suspended,
      );
    });
    test('legacy document without holds uses statusReason', () {
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'statusReason': 'subscription_expired',
        }),
        DelegateMessage.subscriptionExpired,
      );
      expect(
        heldDelegateMessage({'status': 'suspended', 'statusReason': 'suspend'}),
        DelegateMessage.suspended,
      );
    });
    test('TAS-450 review: several holds give the server\'s reason', () {
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'holds': {'subscription_expired': {}, 'admin_suspend': {}},
        }),
        DelegateMessage.suspended,
      );
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'holds': {'billing_cycle_reset': {}, 'subscription_expired': {}},
        }),
        DelegateMessage.subscriptionExpired,
      );
      // A shadow hold that differs from statusReason: the hold wins (server too).
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'statusReason': 'subscription_expired',
          'holds': {'billing_cycle_reset': {}},
        }),
        DelegateMessage.billingCycleReset,
      );
      for (final r in ['admin_suspend', 'manual', 'admin-suspend']) {
        expect(
          heldDelegateMessage({'status': 'suspended', 'statusReason': r}),
          DelegateMessage.suspended,
          reason: r,
        );
      }
    });
    test('rejected, and unknown reason', () {
      expect(
        heldDelegateMessage({'status': 'rejected'}),
        DelegateMessage.rejected,
      );
      // TAS-450 review: like the server (admin_suspend for an unknown reason).
      expect(
        heldDelegateMessage({'status': 'suspended'}),
        DelegateMessage.suspended,
      );
      expect(
        heldDelegateMessage({
          'status': 'suspended',
          'statusReason': 'activate',
        }),
        DelegateMessage.suspended,
      );
      // Rejected wins over a hold, like the server.
      expect(
        heldDelegateMessage({
          'status': 'rejected',
          'holds': {'subscription_expired': {}},
        }),
        DelegateMessage.rejected,
      );
      expect(heldDelegateMessage(null), DelegateMessage.accountStopped);
    });
  });

  test('problem code: 6 readable characters', () {
    final code = newProblemCode(Random(1));
    expect(code, matches(RegExp(r'^[A-HJ-NP-Z2-9]{6}$')));
  });

  test('TAS-451: attendance messages fill their placeholders', () async {
    final l = await AppLocalizations.delegate.load(const Locale('ar'));
    final elsewhere = delegateMessageText(
      l,
      DelegateMessage.activeElsewhere,
      args: const {'branch': 'فرع المعادي'},
    );
    expect(elsewhere.title, contains('فرع المعادي'));
    expect(elsewhere.body, contains('فرع المعادي'));
    final missing = delegateMessageText(
      l,
      DelegateMessage.branchLocationMissing,
      args: const {'branch': 'فرع الهرم'},
    );
    expect(missing.body, contains('فرع الهرم'));
    final failed = delegateMessageText(
      l,
      DelegateMessage.attendanceFailed,
      args: const {'code': 'K7P2QX'},
    );
    expect(failed.body, contains('K7P2QX'));
    expect(failed.actions, [
      DelegateMessageAction.contactSupervisor,
      DelegateMessageAction.retry,
    ]);
    expect(delegateMessageText(l, DelegateMessage.locationOff).actions, [
      DelegateMessageAction.openLocationSettings,
    ]);
    expect(delegateMessageText(l, DelegateMessage.locationDenied).actions, [
      DelegateMessageAction.openAppSettings,
    ]);
  });
}
