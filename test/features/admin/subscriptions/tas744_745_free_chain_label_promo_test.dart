import 'dart:async';

import 'package:delegate_app/core/services/subscription_promo_config.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

DelegateSubscriptionRequest _req(String method, String status) =>
    DelegateSubscriptionRequest.fromMap({
      'requestType': 'new_delegate',
      'paymentMethod': method,
      'paymentStatus': status,
    }, 'r1');

void main() {
  group('TAS-744: payment label of a free-chain request', () {
    test('waived + free_chain says the base chain', () {
      expect(
        _req('free_chain', 'waived').paymentStatusLabel,
        'مجاني (السلسلة الأساسية)',
      );
    });

    test('waived free promotion keeps «سجل 2026»', () {
      expect(
        _req('free_promotion', 'waived').paymentStatusLabel,
        'مجاني (سجل 2026)',
      );
    });

    test('other states keep the status label', () {
      expect(_req('company_deduction', 'paid').paymentStatusLabel, 'مدفوع');
      expect(_req('free_chain', 'pending').paymentStatusLabel, 'بانتظار الدفع');
    });
  });

  group('TAS-745: promo config re-read on sign-in', () {
    tearDown(SubscriptionCycleHelper.applyConfig);

    test('a sign-in event re-reads config/subscriptions', () async {
      final db = FakeFirebaseFirestore();
      final config = SubscriptionPromoConfig(firestore: db);
      final auth = StreamController<Object?>();
      final sub = config.refreshOnSignIn(auth.stream);

      // Before login the read fails in the app; the compiled date is used.
      SubscriptionCycleHelper.applyConfig();
      await db.doc('config/subscriptions').set({
        'freePromotionLastDay': '2026-01-15',
      });

      auth.add(null); // signed out: nothing read
      await pumpEventQueue();
      expect(
        SubscriptionCycleHelper.freePromotionLastDayIso,
        SubscriptionCycleHelper.defaultFreePromotionLastDayIso,
      );

      auth.add(Object()); // signed in
      await pumpEventQueue();
      expect(SubscriptionCycleHelper.freePromotionLastDayIso, '2026-01-15');

      await sub.cancel();
      await auth.close();
    });
  });
}
