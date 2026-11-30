import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/data/repositories/company_payment_history_repository.dart';
import 'package:delegate_app/features/admin/domain/entities/company_payment_entry.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_payment_history_page.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-591: «سجل المدفوعات» reads the company's records (not the
/// supervisor's), hides replaced attempts, never shows another company, and
/// its summary does not depend on how many pages were loaded.
void main() {
  final now = DateTime(2027, 2, 15, 12);

  Map<String, dynamic> entry({
    required String company,
    required String status,
    int cents = 41667,
    String period = '2027_H1',
    String type = 'renewal',
    int count = 1,
    String by = 'مشرف واحد',
    String reason = '',
    required DateTime created,
  }) => {
    'companyUID': company,
    'organizationUID': 'org1',
    'status': status,
    'amountCents': cents,
    'currency': 'EGP',
    'periodCode': period,
    'requestType': type,
    'delegateNames': ['مندوب ١', 'مندوب ٢'].take(count).toList(),
    'delegateCount': count,
    'initiatedBy': {'uid': 'u', 'name': by, 'role': 'supervisor'},
    'createdAt': Timestamp.fromDate(created),
    if (status == 'paid' || status == 'refunded')
      'paidAt': Timestamp.fromDate(created),
    if (status == 'paid' || status == 'refunded')
      'paymobTransactionId': '900${created.day}',
    'failureReason': reason,
    // The server writes 0 at checkout (TAS-614), so sum() always has a number.
    'refundedAmountCents': 0,
  };

  late FakeFirebaseFirestore db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    final col = db.collection(CompanyPaymentHistoryRepository.collection);
    await col.doc('paid1').set({
      ...entry(
        company: 'co1',
        status: 'paid',
        created: DateTime(2027, 2, 10),
        count: 2,
      ),
      // TAS-614: a partial refund keeps it paid.
      'refundedAmountCents': 10000,
    });
    await col
        .doc('paid2')
        .set(
          entry(
            company: 'co1',
            status: 'paid',
            created: DateTime(2027, 1, 5),
            cents: 50000,
            type: 'new_delegate',
            by: 'مشرف تاني',
          ),
        );
    await col.doc('old').set({
      ...entry(
        company: 'co1',
        status: 'paid',
        created: DateTime(2026, 12, 1),
        period: '2026_H2',
        cents: 99900,
      ),
      // TAS-635: two partial refunds that add up to the payment.
      'refundedAmountCents': 99900,
    });
    await col
        .doc('failed1')
        .set(
          entry(
            company: 'co1',
            status: 'failed',
            created: DateTime(2027, 2, 9),
            reason: 'amount_mismatch',
          ),
        );
    await col
        .doc('refund1')
        .set(
          entry(
            company: 'co1',
            status: 'refunded',
            created: DateTime(2027, 2, 8),
          ),
        );
    await col
        .doc('review1')
        .set(
          entry(
            company: 'co1',
            status: 'under_review',
            created: DateTime(2027, 2, 6),
            reason: 'amount_mismatch',
          ),
        );
    await col
        .doc('replaced1')
        .set(
          entry(
            company: 'co1',
            status: 'replaced',
            created: DateTime(2027, 2, 7),
          ),
        );
    await col
        .doc('other')
        .set(
          entry(company: 'co2', status: 'paid', created: DateTime(2027, 2, 11)),
        );
  });

  Future<void> pump(
    WidgetTester t, {
    String company = 'co1',
    CompanyPaymentHistoryRepository? repo,
  }) async {
    t.view.physicalSize = const Size(420, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: CompanyPaymentHistoryPage(
            companyUID: company,
            companyName: 'شركة تجربة',
            now: now,
            repository: repo ?? CompanyPaymentHistoryRepository(firestore: db),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'shows only this company, newest first, without replaced attempts',
    (t) async {
      await pump(t);
      for (final id in ['paid1', 'paid2', 'old', 'failed1', 'refund1']) {
        expect(
          find.byKey(Key('payment_history_entry_$id')),
          findsOneWidget,
          reason: id,
        );
      }
      expect(
        find.byKey(const Key('payment_history_entry_replaced1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('payment_history_entry_other')),
        findsNothing,
      );
      final firstY = t
          .getTopLeft(find.byKey(const Key('payment_history_entry_paid1')))
          .dy;
      final lastY = t
          .getTopLeft(find.byKey(const Key('payment_history_entry_old')))
          .dy;
      expect(firstY, lessThan(lastY));
      expect(find.text('بدأها: مشرف تاني', findRichText: true), findsNothing);
      expect(find.textContaining('بدأها: مشرف تاني'), findsOneWidget);
    },
  );

  testWidgets('summary is the current period paid total from its own query', (
    t,
  ) async {
    await pump(t);
    final summary = find.byKey(const Key('payment_history_summary'));
    // 416.67 + 500.00 in 2027_H1, minus 100.00 partly refunded; the 2026_H2
    // payment and the fully refunded one are out.
    expect(
      find.descendant(of: summary, matching: find.text('816.67 ج.م')),
      findsOneWidget,
    );
  });

  testWidgets('TAS-614: a partly refunded payment shows the refunded amount', (
    t,
  ) async {
    await pump(t);
    final card = find.byKey(const Key('payment_history_entry_paid1'));
    expect(
      find.descendant(of: card, matching: find.text('مسترد جزئياً')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('100.00 ج.م')),
      findsOneWidget,
    );
    final summary = find.byKey(const Key('payment_history_summary'));
    expect(
      find.descendant(of: summary, matching: find.text('اترجع منها')),
      findsOneWidget,
    );
  });

  testWidgets('TAS-635: partial refunds that add up show «اترجع بالكامل»', (
    t,
  ) async {
    await pump(t);
    final card = find.byKey(const Key('payment_history_entry_old'));
    expect(
      find.descendant(of: card, matching: find.text('اترجع بالكامل')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('مسترد جزئياً')),
      findsNothing,
    );
  });

  testWidgets('TAS-635: a failed summary shows «—» and the list still shows', (
    t,
  ) async {
    await pump(t, repo: _FailingSummaryRepository(db));
    final summary = find.byKey(const Key('payment_history_summary'));
    expect(
      find.descendant(of: summary, matching: find.text('—')),
      findsWidgets,
    );
    expect(
      find.descendant(of: summary, matching: find.text('تعذّر حساب المدفوع')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('payment_history_entry_paid1')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('payment_history_error')), findsNothing);
  });

  testWidgets('filters run on the loaded records', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('payment_history_filter_failed')));
    await t.pumpAndSettle();
    expect(
      find.byKey(const Key('payment_history_entry_failed1')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('payment_history_entry_paid1')), findsNothing);
    await t.tap(find.byKey(const Key('payment_history_filter_refunded')));
    await t.pumpAndSettle();
    expect(
      find.byKey(const Key('payment_history_entry_refund1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('payment_history_entry_failed1')),
      findsNothing,
    );
  });

  testWidgets(
    'details sheet shows delegates and the failure reason in Arabic',
    (t) async {
      await pump(t);
      await t.tap(find.byKey(const Key('payment_history_entry_failed1')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('payment_history_details')), findsOneWidget);
      expect(
        find.text('المبلغ المدفوع مختلف عن المطلوب، والدعم الفني هيراجعه.'),
        findsOneWidget,
      );
      expect(find.text('مندوب ١'), findsOneWidget);
    },
  );

  testWidgets('a company with no payments sees the empty state', (t) async {
    await pump(t, company: 'co-empty');
    expect(find.byKey(const Key('payment_history_empty')), findsOneWidget);
  });

  testWidgets(
    'a charged-but-mismatched payment shows under review, not in «فشل»',
    (t) async {
      await pump(t);
      final card = find.byKey(const Key('payment_history_entry_review1'));
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.text('اتدفع وتحت المراجعة')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('payment_history_filter_failed')));
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('payment_history_entry_review1')),
        findsNothing,
      );
      await t.tap(find.byKey(const Key('payment_history_filter_paid')));
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('payment_history_entry_review1')),
        findsOneWidget,
      );
    },
  );

  test('status groups and labels', () {
    expect(CompanyPaymentStatus.parse('paid').group, CompanyPaymentFilter.paid);
    expect(
      CompanyPaymentStatus.parse('voided').group,
      CompanyPaymentFilter.refunded,
    );
    expect(
      CompanyPaymentStatus.parse('expired').group,
      CompanyPaymentFilter.failed,
    );
    expect(CompanyPaymentStatus.parse('weird'), CompanyPaymentStatus.unknown);
    expect(
      CompanyPaymentStatus.parse('under_review'),
      CompanyPaymentStatus.underReview,
    );
    expect(CompanyPaymentStatus.underReview.group, CompanyPaymentFilter.paid);
    expect(
      CompanyPaymentHistoryRepository.visible(
        CompanyPaymentEntry.fromMap('x', {'status': 'replaced'}),
      ),
      isFalse,
    );
  });

  test('cache round-trip keeps the company scope', () async {
    final repo = CompanyPaymentHistoryRepository(firestore: db);
    await repo.fetchPage('co1');
    final cached = await repo.cachedFirstPage('co1');
    expect(cached.map((e) => e.id), isNot(contains('other')));
    expect(cached.map((e) => e.id), contains('paid1'));
    expect(await repo.cachedFirstPage('co2'), isEmpty);
    // No personal names in the device cache.
    final raw = (await SharedPreferences.getInstance()).getString(
      'company_payment_history_v1_co1',
    )!;
    expect(raw, isNot(contains('مندوب')));
    expect(raw, isNot(contains('مشرف')));
  });
}

class _FailingSummaryRepository extends CompanyPaymentHistoryRepository {
  _FailingSummaryRepository(FirebaseFirestore db) : super(firestore: db);

  @override
  Future<CompanyPaymentSummary> paidSummary(
    String companyUID,
    String periodCode,
  ) => Future.error(StateError('aggregate needs the network'));
}
