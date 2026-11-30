// TAS-586: a paid Paymob new_delegate the server left for review shows why.
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/widgets/subscription_request_status_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DelegateSubscriptionRequest _req(Map<String, dynamic> over) => DelegateSubscriptionRequest.fromMap({
      'requestType': 'new_delegate',
      'status': 'pending',
      'paymentMethod': 'paymob',
      'paymentStatus': 'paid',
      'fullName': 'مندوب تجريبي',
      ...over,
    }, 'r1');

Future<void> _pump(WidgetTester tester, DelegateSubscriptionRequest r) => tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SubscriptionRequestStatusBadge(request: r))),
    );

void main() {
  test('fromMap reads autoApproveBlockedText and copyWith keeps it', () {
    final r = _req({'autoApproveBlockedText': ' سبب '});
    expect(r.autoApproveBlockedText, 'سبب');
    expect(r.copyWith(fullName: 'x').autoApproveBlockedText, 'سبب');
  });

  testWidgets('paid, pending, no block: waiting for approval', (tester) async {
    await _pump(tester, _req({}));
    expect(find.text('مدفوع — بانتظار الاعتماد'), findsOneWidget);
  });

  testWidgets('paid, pending, blocked by the server: needs review with the reason', (tester) async {
    await _pump(tester, _req({'autoApproveBlockedText': 'يوجد مندوب نشط بنفس الرقم القومي من طلب آخر.'}));
    expect(find.text('مدفوع — يحتاج مراجعة: يوجد مندوب نشط بنفس الرقم القومي من طلب آخر.'), findsOneWidget);
  });

  test('refunded / voided parse with Arabic labels and are not settled (Grok review 4)', () {
    final r = _req({'paymentStatus': 'refunded'});
    expect(r.paymentStatus, SubscriptionPaymentStatus.refunded);
    expect(r.paymentStatus.arabicLabel, 'تم استرداد الدفع');
    expect(r.isPaymentSettled, isFalse);
    expect(_req({'paymentStatus': 'voided'}).paymentStatus.arabicLabel, 'تم إلغاء الدفع');
  });

  testWidgets('a refunded Paymob request shows the refund, not "waiting for payment"', (tester) async {
    await _pump(tester, _req({'paymentStatus': 'refunded'}));
    expect(find.text('تم استرداد الدفع'), findsOneWidget);
  });

  test('TAS-609: the company may (re)start the Paymob payment only while it is not paid', () {
    for (final pay in ['pending', 'failed', 'expired', 'refunded', 'voided']) {
      expect(_req({'paymentStatus': pay}).canStartPaymobPayment, isTrue, reason: pay);
    }
    expect(_req({'paymentStatus': 'paid'}).canStartPaymobPayment, isFalse);
    expect(_req({'paymentStatus': 'refunded', 'status': 'approved'}).canStartPaymobPayment, isFalse);
    expect(_req({'paymentMethod': 'company_deduction'}).canStartPaymobPayment, isFalse);
    expect(_req({'requestType': 'renewal'}).canStartPaymobPayment, isFalse);
  });
}
