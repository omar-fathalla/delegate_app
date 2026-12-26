import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:flutter_test/flutter_test.dart';

DelegateSubscriptionRequest _renewal(
  String method,
  String status,
  String paymentStatus,
) => DelegateSubscriptionRequest.fromMap({
  'requestType': 'renewal',
  'status': status,
  'paymentMethod': method,
  'paymentStatus': paymentStatus,
  'items': [
    {'uid': 'd1', 'fullName': 'A', 'fee': 83.33},
    {'uid': 'd2', 'fullName': 'B', 'fee': 83.33},
  ],
}, 'r1');

void main() {
  group('TAS-726: renewal card headline', () {
    test('company deduction waiting: no auto-approve wording', () {
      final t = _renewal(
        'company_deduction',
        'pending',
        'pending',
      ).renewalCardHeadline;
      expect(
        t,
        'طلب تجديد (2 مندوب) • يخصم من الشركة • بانتظار موافقة السوبر أدمن',
      );
      expect(t, isNot(contains('يُعتمد تلقائياً')));
      expect(t, isNot(contains('بانتظار الدفع')));
    });

    test('Paymob waiting for payment keeps the auto-approve wording', () {
      expect(
        _renewal('paymob', 'pending', 'pending').renewalCardHeadline,
        'طلب تجديد (2 مندوب) • بانتظار الدفع • يُعتمد تلقائياً بعد الدفع',
      );
    });

    test('closed requests show the payment state only', () {
      expect(
        _renewal('paymob', 'approved', 'paid').renewalCardHeadline,
        'طلب تجديد (2 مندوب) • مدفوع',
      );
      final cd = _renewal(
        'company_deduction',
        'approved',
        'paid',
      ).renewalCardHeadline;
      expect(cd, 'طلب تجديد (2 مندوب) • مدفوع');
      expect(
        _renewal(
          'company_deduction',
          'rejected',
          'pending',
        ).renewalCardHeadline,
        isNot(contains('يُعتمد تلقائياً')),
      );
    });
  });

  group('TAS-726: createdAt / reviewedAt in local time', () {
    final instant = DateTime.utc(2026, 12, 7, 8, 36);

    test('UTC ISO string becomes local, same instant', () {
      final r = DelegateSubscriptionRequest.fromMap({
        'createdAt': instant.toIso8601String(),
        'reviewedAt': instant.toIso8601String(),
      }, 'x');
      expect(r.createdAt.isUtc, isFalse);
      expect(r.createdAt.isAtSameMomentAs(instant), isTrue);
      expect(r.reviewedAt!.isUtc, isFalse);
      expect(r.reviewedAt!.isAtSameMomentAs(instant), isTrue);
    });

    test('Timestamp becomes local, same instant', () {
      final r = DelegateSubscriptionRequest.fromMap({
        'createdAt': Timestamp.fromDate(instant),
      }, 'x');
      expect(r.createdAt.isUtc, isFalse);
      expect(r.createdAt.isAtSameMomentAs(instant), isTrue);
    });

    test('local ISO string (no Z) does not move', () {
      final r = DelegateSubscriptionRequest.fromMap({
        'createdAt': '2026-12-07T10:36:00.000',
      }, 'x');
      expect(r.createdAt, DateTime(2026, 12, 7, 10, 36));
    });
  });
}
