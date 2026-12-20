// TAS-958: the clear button in the branch picker's search field is an
// icon-only button, so it carries a tooltip (C-02 / C-33), read from l10n.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester t, Locale locale) async {
  t.view.physicalSize = const Size(800, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BranchPickerBottomSheet(
          userId: 'seed-fake-tas958-user',
          organizationId: 'org-x',
          currentFavorites: const [],
          onBranchSelected: (_) {},
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  setUp(() {
    BranchesSessionCache.invalidate();
    if (sl.isRegistered<FirebaseFirestore>()) {
      sl.unregister<FirebaseFirestore>();
    }
  });

  for (final (locale, label) in [
    (const Locale('en'), 'Clear search'),
    (const Locale('ar'), 'مسح البحث'),
  ]) {
    testWidgets('${locale.languageCode}: clear search has a tooltip', (
      t,
    ) async {
      await _pump(t, locale);
      // Hidden while the field is empty.
      expect(find.byTooltip(label), findsNothing);

      await t.enterText(find.byType(TextField), 'abc');
      await t.pump();
      expect(find.byTooltip(label), findsOneWidget);

      await t.tap(find.byTooltip(label));
      await t.pump();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.byTooltip(label), findsNothing);
    });
  }
}
