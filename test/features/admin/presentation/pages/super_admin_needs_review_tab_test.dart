// TAS-984: «محتاج مراجعة» in the super admin's subscription financial report.
// The tab and its counter are the super admin's only (the accountant keeps the
// two report tabs); each card shows only the decisions the server allows, and
// a decision is confirmed first, then sent to resolveNeedsReviewRequest and
// the card leaves the list. Fake data only, no Firebase.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/data/repositories/needs_review_repository.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_subscription_financial_report_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSubs extends Fake implements DelegateSubscriptionRepository {
  late final Stream<List<DelegateSubscriptionRequest>> _stream = Stream.value(
    const <DelegateSubscriptionRequest>[],
  ).asBroadcastStream();

  @override
  Stream<List<DelegateSubscriptionRequest>> getSubscriptionRequestsStream({
    SubscriptionRequestStatus? statusFilter,
    String? organizationUID,
    String? companyUID,
    int? limit,
  }) => _stream;
}

class _FakeReview extends NeedsReviewRepository {
  _FakeReview(this.items);

  List<NeedsReviewItem> items;
  int listCalls = 0;
  final List<(String, NeedsReviewAction)> resolved = [];
  String? failWith;

  @override
  Future<List<NeedsReviewItem>> list() async {
    listCalls++;
    return items;
  }

  @override
  Future<void> resolve({
    required String requestId,
    required NeedsReviewAction action,
    String note = '',
  }) async {
    if (failWith != null) throw NeedsReviewException(failWith!);
    resolved.add((requestId, action));
  }
}

NeedsReviewItem _item(String id, String reason, List<String> actions) =>
    NeedsReviewItem.fromMap({
      'requestId': id,
      'reason': reason,
      'actions': actions,
      'amountCents': 41667,
      'delegateNames': ['مندوب $id'],
      'delegateCount': 1,
      'companyName': 'شركة 984',
      'organizationName': 'سلسلة 984',
      'paymentMethod': 'paymob',
      'updatedAtMs': DateTime(2026, 12, 20, 10).millisecondsSinceEpoch,
    });

Delegate _staff(UserRole role) => Delegate(
  uid: 'seed-fake-tas984-${role.name}',
  firstName: 'Khalid',
  middleName: '',
  lastName: 'Rahman',
  fullName: 'Khalid Rahman',
  nationalityID: '29001011234567',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: '',
  organizationName: '',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

late _FakeReview _review;

Future<void> _pump(WidgetTester tester, UserRole role) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (sl.isRegistered<DelegateSubscriptionRepository>()) {
    sl.unregister<DelegateSubscriptionRepository>();
  }
  sl.registerSingleton<DelegateSubscriptionRepository>(_FakeSubs());
  addTearDown(() => sl.unregister<DelegateSubscriptionRepository>());
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SuperAdminSubscriptionFinancialReportScreen(
        adminDelegate: _staff(role),
        needsReviewRepository: _review,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _openTab(WidgetTester tester) async {
  await tester.tap(find.text('محتاج مراجعة'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _review = _FakeReview([
      _item('r1', 'delegate_deleted', ['refunded', 'credit']),
      _item('r2', 'reversed', ['refunded']),
      _item('r3', 'auto_approve_blocked', []),
    ]);
  });

  testWidgets('the super admin sees the tab with its counter', (tester) async {
    await _pump(tester, UserRole.superAdmin);
    expect(find.byKey(const ValueKey('needs-review-tab')), findsOneWidget);
    expect(find.text('محتاج مراجعة'), findsOneWidget);
    expect(
      find.text('3'),
      findsOneWidget,
      reason: 'the badge counts the items',
    );
    expect(_review.listCalls, 1);
  });

  testWidgets('the accountant does not see the tab or call the server', (
    tester,
  ) async {
    await _pump(tester, UserRole.accountant);
    expect(find.byKey(const ValueKey('needs-review-tab')), findsNothing);
    expect(find.byType(Tab), findsNWidgets(2));
    expect(_review.listCalls, 0);
  });

  testWidgets('each card shows only the decisions the server allows', (
    tester,
  ) async {
    await _pump(tester, UserRole.superAdmin);
    await _openTab(tester);
    expect(find.text('المندوب اتمسح بعد الدفع'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('needs-review-refunded-r1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('needs-review-credit-r1')),
      findsOneWidget,
    );
    // Refunded by Paymob already: no credit (it would pay twice).
    expect(
      find.byKey(const ValueKey('needs-review-refunded-r2')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('needs-review-credit-r2')), findsNothing);
    // A blocked auto-approval: no money decision, only the hint.
    expect(
      find.byKey(const ValueKey('needs-review-refunded-r3')),
      findsNothing,
    );
    expect(
      find.text('مفيش استرداد هنا، الطلب ده بيتعالج من شاشة الطلبات.'),
      findsOneWidget,
    );
  });

  testWidgets('«تحويل الرصيد» asks first, then records and drops the card', (
    tester,
  ) async {
    await _pump(tester, UserRole.superAdmin);
    await _openTab(tester);
    await tester.tap(find.byKey(const ValueKey('needs-review-credit-r1')));
    await tester.pumpAndSettle();
    expect(find.text('تحوّل المبلغ رصيد للشركة؟'), findsOneWidget);
    // Cancel: nothing is sent.
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(_review.resolved, isEmpty);

    await tester.tap(find.byKey(const ValueKey('needs-review-credit-r1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('تحويل الرصيد'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_review.resolved, [('r1', NeedsReviewAction.credit)]);
    expect(find.byKey(const ValueKey('needs-review-r1')), findsNothing);
    expect(find.text('اتسجّل القرار.'), findsOneWidget);
  });

  testWidgets('a refusal from the server is shown and the card stays', (
    tester,
  ) async {
    _review.failWith = 'الطلب ده اتراجع خلاص.';
    await _pump(tester, UserRole.superAdmin);
    await _openTab(tester);
    await tester.tap(find.byKey(const ValueKey('needs-review-refunded-r2')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('تم الاسترداد'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('الطلب ده اتراجع خلاص.'), findsOneWidget);
    expect(find.byKey(const ValueKey('needs-review-r2')), findsOneWidget);
  });
}
