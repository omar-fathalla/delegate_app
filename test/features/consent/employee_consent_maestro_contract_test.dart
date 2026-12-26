// TAS-1086: maestro/subflows/accept-gps-consent.yaml ticks the three boxes
// of «خصوصيتك في العمل» by a fixed part of each title (no diacritics) and
// taps «موافقة ومتابعة». If the Arabic text or the tiles change, the delegate
// journeys stop at this screen; this test fails first.
import 'dart:io';

import 'package:delegate_app/features/consent/employee_consent_screen.dart';
import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _flow = 'maestro/subflows/accept-gps-consent.yaml';
const _fragments = [
  'سياسة الخصوصية وأفهم',
  'أثناء جلسات عملي فقط',
  'تخزين بياناتي ومعالجتها',
];

void main() {
  setUp(() => EmployeeConsentGate.debugAllowTracking = null);
  tearDown(() => EmployeeConsentGate.debugAllowTracking = true);

  test('the flow uses the fragments, and they are in the Arabic texts', () {
    final flow = File(_flow).readAsStringSync();
    final ar = AppLocalizationsAr();
    final titles = [
      ar.employeeConsentBox1,
      ar.employeeConsentBox2,
      ar.employeeConsentBox3,
    ];
    for (var i = 0; i < _fragments.length; i++) {
      expect(flow, contains(_fragments[i]));
      expect(titles[i], contains(_fragments[i]));
    }
    expect(flow, contains('tapOn: "${ar.employeeConsentAccept}"'));
  });

  testWidgets('each box is one node with its title; the accept button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: EmployeeConsentScreen(onNotNow: () {}, onAccept: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
    for (final f in _fragments) {
      await tester.scrollUntilVisible(
        find.bySemanticsLabel(RegExp(f)),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.bySemanticsLabel(RegExp(f)), findsOneWidget, reason: f);
      await tester.tap(find.bySemanticsLabel(RegExp(f)));
      await tester.pump();
    }
    // The flow taps the button by this text; enabled once the boxes are on.
    final accept = find.byKey(const Key('employee_consent_accept'));
    expect(
      find.descendant(
        of: accept,
        matching: find.text(AppLocalizationsAr().employeeConsentAccept),
      ),
      findsOneWidget,
    );
    expect(tester.widget<ButtonStyleButton>(accept).onPressed, isNotNull);
    semantics.dispose();
  });
}
