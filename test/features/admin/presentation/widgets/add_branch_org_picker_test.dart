import 'dart:io';

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_branch_org_picker.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// TAS-952: the super admin «Add New Branch» organization picker showed Arabic
// in English, and raw chain names instead of localizeChainName.
const _demo = 'فتح الله (تجريبي)';
const _demoMarket = 'فتح الله ماركت (تجريبي)';
const _unknown = 'سلسلة جديدة';
const _orgs = <Map<String, dynamic>>[
  {'uid': 'org-demo', 'name': _demo},
  {'uid': 'org-demo-market', 'name': _demoMarket},
  {'uid': 'org-unknown', 'name': _unknown},
];
final _arabic = RegExp(r'[\u0600-\u06FF]');

void main() {
  final en = AppLocalizationsEn();
  final ar = AppLocalizationsAr();

  group('matchesOrgQuery', () {
    test('empty query matches everything', () {
      expect(matchesOrgQuery(_demo, '  ', en), isTrue);
    });

    test('finds a known chain by its raw and its localized name', () {
      expect(matchesOrgQuery(_demoMarket, 'فتح', en), isTrue);
      expect(matchesOrgQuery(_demoMarket, 'fathalla', en), isTrue);
      expect(matchesOrgQuery(_demoMarket, 'Market', en), isTrue);
      expect(matchesOrgQuery(_demoMarket, 'تجريبي', ar), isTrue);
    });

    test('an unknown name matches only its own text', () {
      expect(matchesOrgQuery(_unknown, 'جديدة', en), isTrue);
      expect(matchesOrgQuery(_unknown, 'fathalla', en), isFalse);
    });
  });

  group('orgRawSubtitle', () {
    test('raw name shown when the localized name differs', () {
      expect(orgRawSubtitle(_demo, en), _demo);
      expect(orgRawSubtitle(' $_demoMarket ', ar), _demoMarket);
    });

    test('no subtitle when the name is already the display name', () {
      expect(orgRawSubtitle(_unknown, en), isNull);
      expect(orgRawSubtitle(ar.chainFathallaMarket, ar), isNull);
      expect(orgRawSubtitle('Carrefour', en), isNull);
      expect(orgRawSubtitle('  ', en), isNull);
    });
  });

  group('AddBranchOrgPickerSheet', () {
    late List<(String, String)> picked;

    Future<void> pump(
      WidgetTester tester, {
      required Locale locale,
      List<Map<String, dynamic>> orgs = _orgs,
      bool isLoading = false,
    }) async {
      picked = [];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: AddBranchOrgPickerSheet(
              organizations: orgs,
              isLoading: isLoading,
              selectedUid: 'org-demo',
              onSelected: (uid, name) => picked.add((uid, name)),
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Iterable<String> visibleTexts(WidgetTester tester) sync* {
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        final s = t.data ?? t.textSpan?.toPlainText() ?? '';
        if (s.isNotEmpty) yield s;
      }
      for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
        final hint = f.decoration?.hintText;
        if (hint != null) yield hint;
      }
    }

    testWidgets('English: no Arabic except the raw chain names', (
      tester,
    ) async {
      await pump(tester, locale: const Locale('en'));
      expect(find.text("Choose the branch's organization"), findsOneWidget);
      expect(find.text('Search organizations...'), findsOneWidget);
      // Both demo chains localize to the same title; the raw subtitle keeps
      // them apart.
      expect(find.text('Fathalla Market'), findsNWidgets(2));
      expect(find.text(_demo), findsOneWidget);
      expect(find.text(_demoMarket), findsOneWidget);
      const data = {_demo, _demoMarket, _unknown};
      final leaks = visibleTexts(
        tester,
      ).where((s) => _arabic.hasMatch(s) && !data.contains(s)).toList();
      expect(leaks, isEmpty);
    });

    testWidgets('English: search by the localized name, saves the raw name', (
      tester,
    ) async {
      await pump(tester, locale: const Locale('en'));
      await tester.enterText(find.byType(TextField), 'fathalla');
      await tester.pumpAndSettle();
      expect(find.text('Fathalla Market'), findsNWidgets(2));
      expect(find.text(_unknown), findsNothing);

      await tester.tap(find.text(_demoMarket));
      expect(picked, [('org-demo-market', _demoMarket)]);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No organizations match your search'), findsOneWidget);
    });

    testWidgets('English: loading text', (tester) async {
      await pump(tester, locale: const Locale('en'), orgs: [], isLoading: true);
      expect(find.text('Loading organizations...'), findsOneWidget);
    });

    testWidgets('Arabic: texts unchanged, demo chains still distinct', (
      tester,
    ) async {
      await pump(tester, locale: const Locale('ar'));
      expect(find.text('اختر المنظمة التابع لها الفرع'), findsOneWidget);
      expect(find.text('ابحث عن منظمة...'), findsOneWidget);
      expect(find.text('فتح الله ماركت'), findsNWidgets(2));
      expect(find.text(_demo), findsOneWidget);
      expect(find.text(_demoMarket), findsOneWidget);
      // Unknown chain: no duplicate subtitle.
      expect(find.text(_unknown), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('لا توجد منظمات مطابقة للبحث'), findsOneWidget);
    });

    testWidgets('Arabic: loading text', (tester) async {
      await pump(tester, locale: const Locale('ar'), orgs: [], isLoading: true);
      expect(find.text('جاري تحميل المنظمات...'), findsOneWidget);
    });
  });

  group('AddBranchOrgName', () {
    Future<void> pump(WidgetTester tester, Locale locale, String raw) =>
        tester.pumpWidget(
          MaterialApp(
            locale: locale,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: AddBranchOrgName(rawName: raw)),
          ),
        );

    testWidgets('selected demo chain: localized title + raw subtitle', (
      tester,
    ) async {
      await pump(tester, const Locale('en'), _demo);
      expect(find.text('Fathalla Market'), findsOneWidget);
      expect(find.text(_demo), findsOneWidget);

      await pump(tester, const Locale('ar'), _demoMarket);
      expect(find.text('فتح الله ماركت'), findsOneWidget);
      expect(find.text(_demoMarket), findsOneWidget);
    });

    testWidgets('unknown chain: the raw name once', (tester) async {
      await pump(tester, const Locale('en'), _unknown);
      expect(find.text(_unknown), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    });
  });

  test('add_branch_screen.dart has no hard-coded Arabic text', () {
    final src = File(
      'lib/features/admin/presentation/pages/add_branch_screen.dart',
    ).readAsStringSync();
    // The Arabic comma is a separator for splitting a place name (data).
    final leaks = src
        .split('\n')
        .where((l) => _arabic.hasMatch(l.replaceAll("'،'", '')))
        .toList();
    expect(leaks, isEmpty);
  });
}
