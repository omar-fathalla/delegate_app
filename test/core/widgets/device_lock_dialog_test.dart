import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/widgets/device_lock_dialog.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

Delegate _delegate() => Delegate(
  uid: 'seed-fake-tas736-d',
  firstName: 'مندوب',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مندوب تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'منظمة',
  companyUID: 'co',
  companyName: 'شركة',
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
  version: 1,
  documents: const [],
  role: UserRole.delegate,
);

Widget _app({required Widget home}) {
  return MaterialApp(
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar'), Locale('en')],
    locale: const Locale('ar'),
    home: home,
  );
}

void main() {
  testWidgets(
    'pending unbind is a mandatory button and the dialog cannot be dismissed',
    (tester) async {
      await tester.pumpWidget(
        _app(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () =>
                      DeviceLockDialog.show(context, requestAlreadyFiled: true),
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsOneWidget);
      expect(find.text('طلب فك ارتباط قيد المراجعة'), findsOneWidget);
      expect(find.text('إرسال طلب لفك الارتباط'), findsNothing);
      expect(find.text('إغلاق'), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);

      // System/back pop must not close the dialog.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsOneWidget);

      await tester.tap(find.text('طلب فك ارتباط قيد المراجعة'));
      await tester.pumpAndSettle();

      expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsNothing);
      expect(find.text('تم إرسال الطلب إلى المشرف'), findsOneWidget);
    },
  );

  testWidgets('tells the delegate the device-change request was already sent', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(home: const DeviceLockDialog(requestAlreadyFiled: true)),
    );
    await tester.pump();

    expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsOneWidget);
    expect(find.text('طلب فك ارتباط قيد المراجعة'), findsOneWidget);
    expect(find.text('إرسال طلب لفك الارتباط'), findsNothing);
    expect(find.text('إغلاق'), findsNothing);
  });

  // TAS-457: the dialog says who to call and since when, and calls them.
  Future<List<Uri>> openWith(
    WidgetTester tester,
    DeviceMismatchFailure mismatch,
  ) async {
    final calls = <Uri>[];
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: DeviceLockDialog(
            requestAlreadyFiled: true,
            mismatch: mismatch,
            launch: (uri) async => calls.add(uri),
            now: () => DateTime.fromMillisecondsSinceEpoch(5 * 3600 * 1000),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets(
    'TAS-457: supervisor name, phone and waiting hours, call button dials the supervisor',
    (tester) async {
      final calls = await openWith(
        tester,
        const DeviceMismatchFailure(
          'x',
          supervisorName: 'سارة',
          supervisorPhone: '0100 222 3333',
          requestCreatedAtMs: 2 * 3600 * 1000,
        ),
      );
      expect(find.textContaining('سارة'), findsOneWidget);
      expect(find.textContaining('0100 222 3333'), findsOneWidget);
      expect(find.text('الطلب مستني بقاله 3 ساعة'), findsOneWidget);
      expect(find.text('كلّم المشرف'), findsOneWidget);
      await tester.tap(find.byKey(const Key('device_lock_call')));
      await tester.pump();
      expect(calls.single.toString(), 'tel:01002223333');
    },
  );

  testWidgets('TAS-457: no supervisor phone calls technical support', (
    tester,
  ) async {
    final calls = await openWith(
      tester,
      const DeviceMismatchFailure('x', supervisorName: 'سارة'),
    );
    expect(find.text('كلّم الدعم الفني'), findsOneWidget);
    await tester.tap(find.byKey(const Key('device_lock_call')));
    await tester.pump();
    expect(calls.single.toString(), 'tel:01211857725');
  });

  group('TAS-736: try again after the supervisor approves', () {
    Future<void> open(
      WidgetTester tester, {
      required VoidCallback onRetry,
      bool requestAlreadyFiled = true,
      Delegate? delegate,
    }) async {
      await tester.pumpWidget(
        _app(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => DeviceLockDialog.show(
                  context,
                  requestAlreadyFiled: requestAlreadyFiled,
                  delegate: delegate,
                  onRetry: onRetry,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      '«حاول مرة أخرى» is the main action, closes and logs in again',
      (tester) async {
        var retries = 0;
        await open(tester, onRetry: () => retries++);

        expect(find.byKey(const Key('device_lock_retry_hint')), findsOneWidget);
        expect(find.byType(FilledButton), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(FilledButton),
            matching: find.text('حاول مرة أخرى'),
          ),
          findsOneWidget,
        );
        // The pending request stays visible as a secondary button.
        expect(
          find.descendant(
            of: find.byType(OutlinedButton),
            matching: find.text('طلب فك ارتباط قيد المراجعة'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('device_lock_retry')));
        await tester.pumpAndSettle();

        expect(retries, 1);
        expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsNothing);
      },
    );

    testWidgets('review 2: with a delegate (client check) both buttons show '
        'and «حاول مرة أخرى» files no request', (tester) async {
      var retries = 0;
      await open(
        tester,
        onRetry: () => retries++,
        requestAlreadyFiled: false,
        delegate: _delegate(),
      );
      // No Firebase in the test: the pending check answers «none».
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.byKey(const Key('device_lock_retry_hint')), findsOneWidget);

      await tester.tap(find.byKey(const Key('device_lock_retry')));
      await tester.pumpAndSettle();
      expect(retries, 1);
      expect(find.text('تم إرسال الطلب إلى المشرف'), findsNothing);
    });

    testWidgets('review: a request that could not be filed is never called '
        '«sent»', (tester) async {
      await open(
        tester,
        onRetry: () {},
        requestAlreadyFiled: false,
        delegate: _delegate(),
      );
      // No Firebase: the pending lookup fails, so nothing is created.
      await tester.tap(find.byType(OutlinedButton));
      await tester.pumpAndSettle();
      expect(find.text('تم إرسال الطلب إلى المشرف'), findsNothing);
      expect(
        find.text('الطلب ماوصلش للمشرف. حاول تاني بعد شوية أو كلّم المشرف.'),
        findsOneWidget,
      );
      // The dialog stays open.
      expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsOneWidget);
    });

    testWidgets('review: signed out (splash) sends to the login form, files '
        'nothing and never says «sent»', (tester) async {
      await tester.pumpWidget(
        _app(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => DeviceLockDialog.show(
                  context,
                  delegate: _delegate(),
                  signedOut: true,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('device_lock_sign_in_hint')), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text('إرسال طلب لفك الارتباط'), findsNothing);
      expect(find.text('طلب فك ارتباط قيد المراجعة'), findsNothing);
      expect(find.byKey(const Key('device_lock_retry')), findsNothing);

      await tester.tap(find.byKey(const Key('device_lock_go_to_login')));
      await tester.pumpAndSettle();
      expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsNothing);
      expect(find.text('تم إرسال الطلب إلى المشرف'), findsNothing);
    });

    testWidgets('the pending button closes without filing another request', (
      tester,
    ) async {
      var retries = 0;
      await open(tester, onRetry: () => retries++);

      await tester.tap(find.text('طلب فك ارتباط قيد المراجعة'));
      await tester.pumpAndSettle();

      expect(retries, 0);
      expect(find.text('تنبيه أمان: الحساب مقترن بجهاز آخر'), findsNothing);
      expect(find.text('تم إرسال الطلب إلى المشرف'), findsOneWidget);
    });

    testWidgets('no device model from the server: no «جهاز معتمد سابق» row', (
      tester,
    ) async {
      await open(tester, onRetry: () {});

      expect(find.text('جهاز معتمد سابق'), findsNothing);
      expect(find.text('الجهاز المعتمد للحساب:'), findsNothing);
    });
  });
}
