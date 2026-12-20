// TAS-912: the marketing Excel export sheet follows the app language, while
// what it writes into the CSV (header, file name, share text) stays Arabic
// (decision of TAS-854).
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

final _arabic = RegExp(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');

/// Branch A has one delegate still at work, branch B two who left.
Map<String, List<Map<String, dynamic>>> _records() => {
  'Branch A': [
    {'delegateId': 'd1', 'fullName': 'Delegate One', 'branchName': 'Branch A'},
  ],
  'Branch B': [
    for (var i = 2; i <= 3; i++)
      {
        'delegateId': 'd$i',
        'fullName': 'Delegate $i',
        'branchName': 'Branch B',
        'checkOutTime': Timestamp.fromDate(DateTime(2026, 12, 13, 18)),
      },
  ],
};

Future<void> _openSheet(
  WidgetTester tester,
  Locale locale, {
  String? branch,
  bool onlyNotCheckedOut = false,
}) async {
  tester.view.physicalSize = const Size(411, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar'), Locale('en')],
      locale: locale,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => exportExcelSheetForTest(
                selectedDate: DateTime(2026, 12, 13),
                branchRecords: _records(),
                preselectedBranch: branch,
                onlyNotCheckedOut: onlyNotCheckedOut,
              ),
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

List<String> _texts(WidgetTester tester) => [
  for (final t in tester.widgetList<RichText>(find.byType(RichText)))
    t.text.toPlainText(),
];

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  tearDown(() {
    FileDownloadHelper.debugDownloadStringOverride = null;
    _saved = null;
  });

  testWidgets('English: no Arabic letter in the sheet (all branches)', (
    tester,
  ) async {
    await _openSheet(tester, const Locale('en'));
    final texts = _texts(tester);
    expect(texts.where(_arabic.hasMatch).toList(), isEmpty);
    expect(texts, contains('Export attendance sheet to Excel'));
    expect(texts, contains('Target branch:'));
    expect(texts, contains('All followed branches (2)'));
    expect(texts, contains('Export scope:'));
    expect(texts, contains('Only delegates who have not checked out'));
    expect(texts, contains('1 present'));
    expect(texts, contains('Full attendance sheet (all)'));
    expect(texts, contains('3 delegates'));
    expect(texts, contains('Export Excel'));
    expect(texts, contains('Cancel'));
  });

  testWidgets('English: counters use the singular for one', (tester) async {
    await _openSheet(tester, const Locale('en'), branch: 'Branch A');
    final texts = _texts(tester);
    expect(texts, contains('1 present'));
    expect(texts, contains('1 delegate'));
    expect(texts.where(_arabic.hasMatch).toList(), isEmpty);
  });

  testWidgets('Arabic: the same texts as before', (tester) async {
    await _openSheet(tester, const Locale('ar'));
    final texts = _texts(tester);
    for (final text in [
      'تصدير كشف الحضور إلى Excel',
      'الفرع المستهدف:',
      'جميع الفروع المتابعة (2)',
      'نطاق التصدير:',
      'المناديب الذين لم ينصرفوا فقط',
      '1 حاضر',
      'تصدير اسم الشركة، المندوب، اليوم، ورقم التليفون للمتواجدين بالفرع',
      'كشف الحضور الكامل (الكل)',
      '3 مندوب',
      'يشمل كافة المناديب الحاضرين والمنصرفين خلال اليوم',
      'تصدير Excel',
      'إلغاء',
    ]) {
      expect(texts, contains(text));
    }
  });

  testWidgets('English: the CSV and its file name stay Arabic', (tester) async {
    FileDownloadHelper.debugDownloadStringOverride =
        ({required content, required fileName, shareText}) async {
          _saved = (content, fileName, shareText);
        };
    await _openSheet(tester, const Locale('en'));
    await tester.tap(find.text('Export Excel'));
    await tester.pumpAndSettle();

    final (content, fileName, shareText) = _saved!;
    expect(content, startsWith('\uFEFFكشف متابعة حضور الفروع'));
    expect(content, contains('الفرع:,"جميع الفروع المتابعة"'));
    expect(fileName, startsWith('كشف_حضور_'));
    expect(shareText, startsWith('كشف حضور '));
    expect(
      find.text(en.mktExportSuccess('\u2068$fileName\u2069')),
      findsOneWidget,
    );
  });

  testWidgets('English: export error message', (tester) async {
    FileDownloadHelper.debugDownloadStringOverride =
        ({required content, required fileName, shareText}) async {
          throw StateError('disk full');
        };
    await _openSheet(tester, const Locale('en'));
    await tester.tap(find.text('Export Excel'));
    await tester.pumpAndSettle();
    expect(
      find.text(en.mktExportFailed('Bad state: disk full')),
      findsOneWidget,
    );
  });

  testWidgets('English: no matching records message', (tester) async {
    // Branch B has nobody left at work.
    await _openSheet(
      tester,
      const Locale('en'),
      branch: 'Branch B',
      onlyNotCheckedOut: true,
    );
    await tester.tap(find.text('Export Excel'));
    await tester.pumpAndSettle();
    expect(find.text('No records match the selected options'), findsOneWidget);
  });
}

(String, String, String?)? _saved;
