import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/data/repositories/company_billing_repository.dart';
import 'package:delegate_app/features/admin/domain/entities/company_billing.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_billing_page.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/features/admin/presentation/widgets/subscription_request_status_widgets.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-711: «يخصم من الشركة» in the app: the supervisor's choice, the super
/// admin's approve button, and «مستحقات الشركات».
DelegateSubscriptionRequest request({
  SubscriptionPaymentMethod method = SubscriptionPaymentMethod.companyDeduction,
  SubscriptionPaymentStatus pay = SubscriptionPaymentStatus.pending,
  String type = 'new_delegate',
}) => DelegateSubscriptionRequest(
  id: 'r1',
  supervisorUid: 'sup',
  supervisorName: 'مشرف تجريبي',
  supervisorPhone: '01000000000',
  companyUID: 'c1',
  companyName: 'شركة تجريبية',
  organizationUID: 'o1',
  organizationName: 'Fake Chain',
  firstName: 'مندوب',
  secondName: '',
  thirdName: '',
  fullName: 'مندوب تجريبي',
  phoneNumber: '01011111111',
  nationalId: '29501010101010',
  profileImageUrl: '',
  nationalIdFrontUrl: '',
  nationalIdBackUrl: '',
  paymentMethod: method,
  subscriptionCycle: '2027_H1',
  cycleStartDate: DateTime(2027),
  cycleEndDate: DateTime(2027, 6, 30),
  status: SubscriptionRequestStatus.pending,
  createdAt: DateTime(2027, 2, 10),
  paymentStatus: pay,
  requestType: type,
);

Widget app(Widget child) => MaterialApp(
  theme: AppTheme.lightTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  group('request', () {
    test('a pending company_deduction registration or renewal waits for the super admin', () {
      expect(request().isAwaitingCompanyDeductionApproval, isTrue);
      expect(request(type: 'renewal').isAwaitingCompanyDeductionApproval, isTrue);
      expect(request().isAwaitingPaymobPayment, isFalse);
      expect(request().canStartPaymobPayment, isFalse);
      expect(
        request(pay: SubscriptionPaymentStatus.paid).isAwaitingCompanyDeductionApproval,
        isFalse,
      );
      expect(
        request(method: SubscriptionPaymentMethod.paymob).isAwaitingCompanyDeductionApproval,
        isFalse,
      );
    });
  });

  group('approve button', () {
    Future<void> pumpActions(WidgetTester t, UserRole role, DelegateSubscriptionRequest r) =>
        t.pumpWidget(app(SubscriptionRequestPendingActions(request: r, role: role, onApprove: () {})));

    testWidgets('super admin approves a company deduction (registration and renewal)', (t) async {
      await pumpActions(t, UserRole.superAdmin, request());
      expect(find.text('اعتماد الخصم من الشركة'), findsOneWidget);
      await pumpActions(t, UserRole.superAdmin, request(type: 'renewal'));
      expect(find.text('اعتماد الخصم من الشركة'), findsOneWidget);
    });

    testWidgets('technical support only waits or rejects', (t) async {
      await pumpActions(t, UserRole.technicalSupport, request());
      expect(find.text('اعتماد الخصم من الشركة'), findsNothing);
      expect(find.text('رفض الطلب'), findsOneWidget);
      expect(find.textContaining('بانتظار موافقة السوبر أدمن'), findsOneWidget);
    });

    testWidgets('an unpaid Paymob renewal still has no approve button', (t) async {
      await pumpActions(
        t,
        UserRole.superAdmin,
        request(method: SubscriptionPaymentMethod.paymob, type: 'renewal'),
      );
      expect(find.text('اعتماد وتفعيل'), findsNothing);
    });
  });

  testWidgets('the supervisor picks Paymob or «يخصم من الشركة»', (t) async {
    var picked = SubscriptionPaymentMethod.paymob;
    await t.pumpWidget(
      app(
        StatefulBuilder(
          builder: (context, setState) => AddDelegatePaymobCard(
            method: picked,
            onMethodChanged: (m) => setState(() => picked = m),
          ),
        ),
      ),
    );
    expect(find.text('الدفع إلكترونيًا عبر Paymob'), findsOneWidget);
    await t.tap(find.byKey(const Key('add_delegate_payment_company')));
    await t.pumpAndSettle();
    expect(picked, SubscriptionPaymentMethod.companyDeduction);
    expect(find.text('يخصم من حساب الشركة'), findsOneWidget);
    expect(find.textContaining('الطلب يروح للإدارة'), findsOneWidget);
  });

  group('«مستحقات الشركات»', () {
    test('months group the open entries, newest first', () {
      CompanyBillingEntry e(String id, String month, int cents) => CompanyBillingEntry(
        id: id,
        uid: id,
        fullName: id,
        amountPiastres: cents,
        month: month,
        periodCode: '2027_H1',
        requestType: 'renewal',
        cycle: 1,
      );
      final months = CompanyBillingMonth.group([
        e('a', '2027-01', 50000),
        e('b', '2027-02', 41667),
        e('c', '2027-02', 41667),
      ]);
      expect(months.map((m) => m.month), ['2027-02', '2027-01']);
      expect(months.first.delegates, 2);
      expect(months.first.amountPiastres, 83334);
      expect(companyBillingMonthTitle('2027-02'), contains('فبراير'));
    });

    testWidgets('lists the companies, owing first, and opens the monthly breakdown', (t) async {
      t.view.physicalSize = const Size(420, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = FakeFirebaseFirestore();
      await db.doc('company_billing/c1').set({
        'companyUID': 'c1', 'companyName': 'شركة ألفا', 'organizationName': 'Chain One',
        'balanceCents': 83334, 'delegatesCount': 2, 'cycle': 2,
        'totalBilledCents': 125001, 'totalSettledCents': 41667,
        'lastSettledAt': Timestamp.fromDate(DateTime(2027, 1, 31)),
      });
      await db.doc('company_billing/c2').set({
        'companyUID': 'c2', 'companyName': 'شركة بيتا', 'balanceCents': 0, 'delegatesCount': 0, 'cycle': 3,
      });
      await db.doc('company_billing/c1/entries/r1_a').set({
        'uid': 'a', 'fullName': 'مندوب أ', 'amountCents': 41667, 'month': '2027-02', 'cycle': 2,
        'requestType': 'renewal', 'periodCode': '2027_H1',
      });
      await db.doc('company_billing/c1/entries/r2_b').set({
        'uid': 'b', 'fullName': 'مندوب ب', 'amountCents': 41667, 'month': '2027-02', 'cycle': 2,
        'requestType': 'new_delegate', 'periodCode': '2027_H1',
      });
      // Settled in cycle 1: not part of the balance any more.
      await db.doc('company_billing/c1/entries/r0_z').set({
        'uid': 'z', 'fullName': 'مندوب قديم', 'amountCents': 41667, 'month': '2027-01', 'cycle': 1,
      });
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: CompanyBillingPage(repository: CompanyBillingRepository(firestore: db)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('شركة ألفا'), findsOneWidget);
      expect(find.text('شركة بيتا'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('شركة ألفا')).dy < t.getTopLeft(find.text('شركة بيتا')).dy,
        isTrue,
      );
      await t.tap(find.text('شركة ألفا'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('company_billing_month_2027-02')), findsOneWidget);
      expect(find.byKey(const Key('company_billing_month_2027-01')), findsNothing);
      expect(find.byKey(const Key('company_billing_settle')), findsOneWidget);
    });
  });
}
