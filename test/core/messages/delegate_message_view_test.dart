import 'package:delegate_app/core/design/app_localizations.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/core/messages/delegate_message_view.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/messages/supervisor_contact_cache.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    DelegateMessage m, {
    required List<Uri> launched,
    VoidCallback? onRetry,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TashilTheme.light(),
        locale: TashilLocale.arabic,
        supportedLocales: TashilLocale.supported,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...TashilLocale.delegates,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDelegateMessage(
                context,
                m,
                onRetry: onRetry,
                launch: (uri) async => launched.add(uri),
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

  testWidgets('title, body and the buttons; retry closes and retries', (
    tester,
  ) async {
    var retried = 0;
    await open(
      tester,
      DelegateMessage.noInternet,
      launched: [],
      onRetry: () => retried++,
    );
    expect(find.text('مفيش نت'), findsOneWidget);
    expect(find.textContaining('شغّل البيانات'), findsOneWidget);
    await tester.tap(find.byKey(const Key('delegate_message_retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delegate_message')), findsNothing);
    expect(retried, 1);
  });

  testWidgets('«كلّم المشرف» signed out: calls the saved supervisor', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await SupervisorContactCache.save(['01012345678', '01100000000']);
    final launched = <Uri>[];
    await open(tester, DelegateMessage.suspended, launched: launched);
    await tester.tap(
      find.byKey(const Key('delegate_message_contactSupervisor')),
    );
    await tester.pumpAndSettle();
    expect(launched.single.toString(), 'tel:01012345678');
  });

  testWidgets('«كلّم المشرف» with no saved supervisor calls support', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final launched = <Uri>[];
    await open(tester, DelegateMessage.subscriptionExpired, launched: launched);
    await tester.tap(
      find.byKey(const Key('delegate_message_contactSupervisor')),
    );
    await tester.pumpAndSettle();
    expect(launched.single.scheme, 'tel');
    expect(launched.single.path, isNotEmpty);
    expect(launched.single.path, isNot('01012345678'));
  });

  testWidgets(
    'TAS-682: wrong phone on a new phone: «كلّم المشرف» calls support',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final launched = <Uri>[];
      await open(tester, DelegateMessage.wrongPhone, launched: launched);
      expect(
        find.textContaining('رقم الموبايل ده مش متسجل عليك'),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('delegate_message_contactSupervisor')),
      );
      await tester.pumpAndSettle();
      expect(launched.single.scheme, 'tel');
      expect(launched.single.path, isNotEmpty);
    },
  );

  test('an empty supervisor list keeps the last known numbers', () async {
    SharedPreferences.setMockInitialValues({});
    await SupervisorContactCache.save(['01012345678']);
    await SupervisorContactCache.save(const []);
    await SupervisorContactCache.save(const [' ']);
    expect(await SupervisorContactCache.firstPhone(), '01012345678');
  });
}
