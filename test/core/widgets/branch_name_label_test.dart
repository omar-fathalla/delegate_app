import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/features/admin/presentation/utils/anti_fraud_audit_display.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-951: an empty branch (and the stored «غير محدد» placeholder) follows
/// the app language; real branch names are unchanged.
void main() {
  setUp(() => BranchDisplayCache.instance.debugReset());
  tearDown(() => BranchDisplayCache.instance.debugReset());

  Future<void> pump(WidgetTester tester, Locale locale, Widget child) {
    return tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
  }

  for (final empty in <String?>[null, '', '   ']) {
    testWidgets('empty branch "$empty" shows Unspecified in English', (
      tester,
    ) async {
      await pump(
        tester,
        const Locale('en'),
        BranchNameLabel(branchName: empty),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unspecified'), findsOneWidget);
      expect(find.text('غير محدد'), findsNothing);
    });

    testWidgets('empty branch "$empty" shows «غير محدد» in Arabic', (
      tester,
    ) async {
      await pump(
        tester,
        const Locale('ar'),
        BranchNameLabel(branchName: empty),
      );
      await tester.pumpAndSettle();
      expect(find.text('غير محدد'), findsOneWidget);
    });
  }

  testWidgets('the stored «غير محدد» placeholder is translated for display', (
    tester,
  ) async {
    await pump(
      tester,
      const Locale('en'),
      const BranchNameLabel(
        branchName: kUnspecifiedBranchPlaceholder,
        prefix: 'Branch: ',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Branch: Unspecified'), findsOneWidget);
  });

  testWidgets('an explicit fallback still wins', (tester) async {
    await pump(
      tester,
      const Locale('en'),
      const BranchNameLabel(branchName: '', fallback: '—'),
    );
    await tester.pumpAndSettle();
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('a real branch name is shown as its display name', (
    tester,
  ) async {
    BranchDisplayCache.instance.registerFromMap({
      'branchName': 'maadi-1',
      'displayNameAr': 'فرع المعادي',
    });
    await pump(
      tester,
      const Locale('en'),
      const BranchNameLabel(branchName: 'maadi-1'),
    );
    await tester.pumpAndSettle();
    expect(find.text('فرع المعادي'), findsOneWidget);
  });

  testWidgets('the placeholder is translated even with a fallback', (
    tester,
  ) async {
    await pump(
      tester,
      const Locale('en'),
      const BranchNameLabel(
        branchName: kUnspecifiedBranchPlaceholder,
        fallback: '—',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unspecified'), findsOneWidget);
  });

  test('the placeholder value itself stays Arabic (compared in code)', () {
    expect(kUnspecifiedBranchPlaceholder, 'غير محدد');
    expect(kUnknownAuditBranch, kUnspecifiedBranchPlaceholder);
  });
}
