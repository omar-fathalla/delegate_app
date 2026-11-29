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
}
