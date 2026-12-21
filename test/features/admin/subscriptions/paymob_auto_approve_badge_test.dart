// TAS-586: a paid Paymob new_delegate the server left for review shows why.
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/widgets/subscription_request_status_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

DelegateSubscriptionRequest _req(Map<String, dynamic> over) =>
    DelegateSubscriptionRequest.fromMap({
      'requestType': 'new_delegate',
      'status': 'pending',
      'paymentMethod': 'paymob',
      'paymentStatus': 'paid',
      'fullName': 'مندوب تجريبي',
      ...over,
    }, 'r1');

Future<void> _pump(WidgetTester tester, DelegateSubscriptionRequest r) =>
    tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SubscriptionRequestStatusBadge(request: r)),
      ),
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

  testWidgets(
    'paid, pending, blocked by the server: needs review with the reason',
    (tester) async {
      await _pump(
        tester,
        _req({
          'autoApproveBlockedText':
              'يوجد مندوب نشط بنفس الرقم القومي من طلب آخر.',
        }),
      );
      expect(
        find.text(
          'مدفوع — يحتاج مراجعة: يوجد مندوب نشط بنفس الرقم القومي من طلب آخر.',
        ),
        findsOneWidget,
      );
    },
  );

  test(
    'refunded / voided parse with Arabic labels and are not settled (Grok review 4)',
    () {
      final r = _req({'paymentStatus': 'refunded'});
      expect(r.paymentStatus, SubscriptionPaymentStatus.refunded);
      expect(r.paymentStatus.arabicLabel, 'تم استرداد الدفع');
      expect(r.isPaymentSettled, isFalse);
      expect(
        _req({'paymentStatus': 'voided'}).paymentStatus.arabicLabel,
        'تم إلغاء الدفع',
      );
    },
  );

  testWidgets(
    'a refunded Paymob request shows the refund, not "waiting for payment"',
    (tester) async {
      await _pump(tester, _req({'paymentStatus': 'refunded'}));
      expect(find.text('تم استرداد الدفع'), findsOneWidget);
    },
  );

  test(
    'TAS-609: the company may (re)start the Paymob payment only while it is not paid',
    () {
      for (final pay in [
        'pending',
        'failed',
        'expired',
        'refunded',
        'voided',
      ]) {
        expect(
          _req({'paymentStatus': pay}).canStartPaymobPayment,
          isTrue,
          reason: pay,
        );
      }
      expect(_req({'paymentStatus': 'paid'}).canStartPaymobPayment, isFalse);
      expect(
        _req({
          'paymentStatus': 'refunded',
          'status': 'approved',
        }).canStartPaymobPayment,
        isFalse,
      );
      expect(
        _req({'paymentMethod': 'company_deduction'}).canStartPaymobPayment,
        isFalse,
      );
      expect(_req({'requestType': 'renewal'}).canStartPaymobPayment, isFalse);
    },
  );

  test(
    'Grok review 6 point 3: no new checkout while one opened less than an hour ago',
    () {
      final now = DateTime(2027, 2, 10, 12);
      final open = _req({
        'paymentStatus': 'pending',
        'paymobCheckout': {'createdAt': '2027-02-10T11:30:00'},
      });
      expect(open.canStartPaymobPaymentAt(now), isFalse);
      expect(
        open.canStartPaymobPaymentAt(now.add(const Duration(minutes: 31))),
        isTrue,
      );
      // A refunded / failed request is not waiting on an open page.
      final refunded = _req({
        'paymentStatus': 'refunded',
        'paymobCheckout': {'createdAt': '2027-02-10T11:30:00'},
      });
      expect(refunded.canStartPaymobPaymentAt(now), isTrue);
    },
  );

  for (final role in UserRole.values) {
    testWidgets('pay-now button for ${role.name}', (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: RequestPayNowButton(
              request: _req({'paymentStatus': 'refunded'}),
              role: role,
              onPay: () async {
                calls++;
                await Future<void>.delayed(const Duration(milliseconds: 50));
              },
            ),
          ),
        ),
      );
      final shown = const {
        UserRole.admin,
        UserRole.hr,
        UserRole.organizationAdmin,
      }.contains(role);
      expect(find.text('ادفع الآن'), shown ? findsOneWidget : findsNothing);
      if (!shown) return;
      await tester.tap(find.text('ادفع الآن'));
      await tester.pump();
      // Busy: a second tap does nothing.
      await tester.tap(find.text('ادفع الآن'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, 1);
    });
  }

  test(
    'TAS-616: openCheckoutUntil is the hour after the checkout, only while pending',
    () {
      final now = DateTime(2027, 2, 10, 12);
      final open = _req({
        'paymentStatus': 'pending',
        'paymobCheckout': {'createdAt': '2027-02-10T11:30:00'},
      });
      expect(open.openCheckoutUntil(now), DateTime(2027, 2, 10, 12, 30));
      expect(open.openCheckoutUntil(DateTime(2027, 2, 10, 12, 31)), isNull);
      expect(
        _req({
          'paymentStatus': 'failed',
          'paymobCheckout': {'createdAt': '2027-02-10T11:30:00'},
        }).openCheckoutUntil(now),
        isNull,
      );
    },
  );

  testWidgets(
    'TAS-616: while a checkout is open the button is shown disabled with the time to retry',
    (tester) async {
      final opened = DateTime.now().subtract(const Duration(minutes: 10));
      final until = opened.add(const Duration(minutes: 60));
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: RequestPayNowButton(
              request: _req({
                'paymentStatus': 'pending',
                'paymobCheckout': {'createdAt': opened.toIso8601String()},
              }),
              role: UserRole.admin,
              onPay: () async => calls++,
            ),
          ),
        ),
      );
      expect(find.text('ادفع الآن'), findsOneWidget);
      final hhmm =
          '${until.hour.toString().padLeft(2, '0')}:${until.minute.toString().padLeft(2, '0')}';
      expect(find.textContaining(hhmm), findsOneWidget);
      await tester.tap(find.text('ادفع الآن'));
      await tester.pump();
      expect(calls, 0);
    },
  );

  testWidgets('TAS-616: the disabled button opens by itself when the wait ends', (
    tester,
  ) async {
    var now = DateTime(2027, 2, 10, 13, 0);
    final opened = now.subtract(const Duration(minutes: 55));
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: RequestPayNowButton(
            request: _req({
              'paymentStatus': 'pending',
              'paymobCheckout': {'createdAt': opened.toIso8601String()},
            }),
            role: UserRole.admin,
            onPay: () async => calls++,
            now: () => now,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('request_pay_wait_r1')), findsOneWidget);
    // Five minutes later (the server's checkout TTL is over) with no rebuild from outside.
    now = now.add(const Duration(minutes: 5, seconds: 1));
    await tester.pump(const Duration(minutes: 5, seconds: 1));
    expect(find.byKey(const Key('request_pay_wait_r1')), findsNothing);
    await tester.tap(find.text('ادفع الآن'));
    await tester.pump();
    expect(calls, 1);
  });
}
