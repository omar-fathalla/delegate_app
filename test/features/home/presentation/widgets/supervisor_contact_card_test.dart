import 'dart:io';

import 'package:delegate_app/core/design/app_localizations.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/features/home/presentation/widgets/supervisor_contact_card.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-524 (user decision 2026-12-07, «أيوه، رقم المشرف»): the delegate's
/// company contact is the supervisor's number only.
Widget _app(Widget child) => MaterialApp(
  theme: TashilTheme.light(),
  locale: TashilLocale.arabic,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('shows the supervisor number with call and WhatsApp', (
    tester,
  ) async {
    String? called;
    String? chatted;
    await tester.pumpWidget(
      _app(
        SupervisorContactCard(
          displayName: 'مشرف وهمي',
          subtitle: 'مشرف – شركة وهمية',
          phone: ' 01500000099 ',
          onCall: (p) => called = p,
          onWhatsApp: (p) => chatted = p,
        ),
      ),
    );

    expect(find.text('01500000099'), findsOneWidget);
    expect(find.text('لا يوجد رقم'), findsNothing);
    await tester.tap(find.byTooltip('اتصال'));
    await tester.tap(find.byTooltip('واتساب'));
    expect(called, '01500000099');
    expect(chatted, '01500000099');
  });

  testWidgets(
    'says «لا يوجد رقم» and hides the buttons when the supervisor has no number',
    (tester) async {
      await tester.pumpWidget(
        _app(
          SupervisorContactCard(
            displayName: 'مشرف وهمي',
            subtitle: 'مشرف – شركة وهمية',
            phone: '  ',
            onCall: (_) => fail('no call without a number'),
            onWhatsApp: (_) => fail('no WhatsApp without a number'),
          ),
        ),
      );

      expect(find.text('لا يوجد رقم'), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
    },
  );

  test('the delegate home never reads phone / email from the company doc', () {
    final src = File(
      'lib/features/home/presentation/pages/delegate_home_screen.dart',
    ).readAsStringSync();
    for (final key in ['phone', 'phoneNumber', 'email', 'emailAddress']) {
      expect(src, isNot(contains("compData['$key']")), reason: key);
    }
    expect(src, contains('SupervisorContactCard('));
  });
}
