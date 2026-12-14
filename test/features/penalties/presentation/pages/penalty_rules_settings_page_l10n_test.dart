import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_settings_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';

/// TAS-866: the super admin penalty rules page follows the app language.
/// Rule titles are stored data (Arabic in production), so the English test
/// uses English titles; everything else on the page comes from the ARB.

final _arabic = RegExp(r'[؀-ۿ]');

Delegate _superAdmin({String fullName = 'Super Admin'}) => Delegate(
  uid: 'sa-1',
  firstName: 'Super',
  middleName: 'x',
  lastName: 'Admin',
  fullName: fullName,
  nationalityID: '1',
  motherName: 'm',
  city: 'cairo',
  phoneNumber: '010',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: '',
  organizationName: '',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: 'p',
  allReceiptCodes: const [],
  createdAt: DateTime(2020),
  createdBy: 'x',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.superAdmin,
  allOrganizationNames: const [],
);

Future<FakeFirebaseFirestore> _seeded({required bool english}) async {
  final fs = FakeFirebaseFirestore();
  final now = Timestamp.fromDate(DateTime(2026));
  await fs.collection('penalty_rules').doc('r-theft').set({
    'title': english ? 'Stolen stock' : 'سرقة بضاعة',
    'defaultFine': 500,
    'repeatedFine': 1000,
    'isConfidential': true,
    'category': 'THEFT',
    'createdAt': now,
    'updatedAt': now,
    'createdBy': 'seed',
  });
  await fs.collection('penalty_rules').doc('r-late').set({
    'title': english ? 'Late arrival' : 'تأخير',
    'defaultFine': 100,
    'isConfidential': false,
    'category': 'PROTOCOL_BREACH',
    'createdAt': now,
    'updatedAt': now,
    'createdBy': 'seed',
  });
  return fs;
}

Future<void> _pump(
  WidgetTester tester,
  FakeFirebaseFirestore fs,
  Locale locale, {
  Delegate? admin,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: PenaltyRulesSettingsPage(
        adminDelegate: admin ?? _superAdmin(),
        firestore: fs,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Every rendered string and tooltip on screen.
List<String> _visibleTexts(WidgetTester tester) => [
  for (final w in tester.widgetList<RichText>(find.byType(RichText)))
    w.text.toPlainText(),
  for (final w in tester.widgetList<Tooltip>(find.byType(Tooltip)))
    w.message ?? '',
];

void _expectNoArabic(WidgetTester tester, String where) {
  final bad = _visibleTexts(tester).where(_arabic.hasMatch).toList();
  expect(bad, isEmpty, reason: '$where: $bad');
}

Future<void> _closeDialog(WidgetTester tester, String button) async {
  await tester.tap(find.widgetWithText(TextButton, button).last);
  await tester.pumpAndSettle();
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  group('penaltyRuleMatchesQuery', () {
    final rule = PenaltyRuleModel(
      id: 'r',
      title: 'Stolen stock',
      defaultFine: 1,
      category: ViolationCategory.theft,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    test('«Theft» and «سرقة» find the same item', () {
      expect(penaltyRuleMatchesQuery(rule, 'Theft', en), isTrue);
      expect(penaltyRuleMatchesQuery(rule, 'theft', en), isTrue);
      expect(penaltyRuleMatchesQuery(rule, 'سرقة', en), isTrue);
      expect(penaltyRuleMatchesQuery(rule, 'سرقة', ar), isTrue);
      expect(penaltyRuleMatchesQuery(rule, 'stolen', en), isTrue);
      expect(penaltyRuleMatchesQuery(rule, '', en), isTrue);
      expect(penaltyRuleMatchesQuery(rule, 'Late', en), isFalse);
    });
  });

  testWidgets('English: no Arabic letter on the page or in its dialogs', (
    tester,
  ) async {
    final fs = await _seeded(english: true);
    await _pump(tester, fs, const Locale('en'));

    expect(find.text(en.prsPageTitle), findsOneWidget);
    expect(find.text(en.catTheftDamage), findsOneWidget);
    expect(find.text(en.catBranchRules), findsOneWidget);
    _expectNoArabic(tester, 'page');

    // Search by the English category name.
    await tester.enterText(find.byType(TextField), 'Theft');
    await tester.pumpAndSettle();
    expect(find.text('Stolen stock'), findsOneWidget);
    expect(find.text('Late arrival'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nothing-matches');
    await tester.pumpAndSettle();
    expect(find.text(en.prsEmptyTitle), findsOneWidget);
    _expectNoArabic(tester, 'empty state');
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    // Confidentiality explanation.
    await tester.tap(find.text(en.prsConfidentialShort).last);
    await tester.pumpAndSettle();
    expect(find.text(en.prsConfidentialExplain), findsOneWidget);
    _expectNoArabic(tester, 'confidential dialog');
    await tester.tap(find.text(en.prsGotIt));
    await tester.pumpAndSettle();

    // Add dialog, with the category dropdown open.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text(en.prsAddRuleTitle), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<ViolationCategory>));
    await tester.pumpAndSettle();
    expect(find.text(en.catUnauthorizedPhoto), findsWidgets);
    _expectNoArabic(tester, 'add dialog + dropdown');
    await tester.tap(find.text(en.catOther).last);
    await tester.pumpAndSettle();
    // Validation messages.
    await tester.tap(find.widgetWithText(FilledButton, en.prsAddRuleButton));
    await tester.pumpAndSettle();
    expect(find.text(en.prsNameRequired), findsOneWidget);
    _expectNoArabic(tester, 'add dialog validation');
    await _closeDialog(tester, en.cancel);

    // Edit dialog.
    await tester.tap(find.byTooltip(en.prsEditTooltip).first);
    await tester.pumpAndSettle();
    expect(find.text(en.prsEditRuleTitle), findsOneWidget);
    _expectNoArabic(tester, 'edit dialog');
    await _closeDialog(tester, en.cancel);

    // Delete dialog.
    await tester.tap(find.byTooltip(en.delete).first);
    await tester.pumpAndSettle();
    expect(find.text(en.prsDeleteConfirmTitle), findsOneWidget);
    _expectNoArabic(tester, 'delete dialog');
    await _closeDialog(tester, en.cancel);

    // Sync dialog: the count comes from the official schedule.
    await tester.tap(find.byTooltip(en.prsSyncTitle));
    await tester.pumpAndSettle();
    expect(
      find.text(en.prsSyncBody(officialViolationsSchedule.length)),
      findsOneWidget,
    );
    _expectNoArabic(tester, 'sync dialog');
    await _closeDialog(tester, en.cancel);
  });

  testWidgets('Arabic: the same Arabic texts as before', (tester) async {
    final fs = await _seeded(english: false);
    await _pump(tester, fs, const Locale('ar'));

    expect(find.text('إعدادات ولائحة الغرامات'), findsOneWidget);
    expect(
      find.text('إدارة بنود المخالفات وضوابط السرية والظهور'),
      findsOneWidget,
    );
    expect(find.text('سرقة / تلفيات'), findsOneWidget);
    expect(find.text('مخالفة تعليمات الفرع'), findsOneWidget);
    expect(find.text('سرية ومقيدة (4 أدوار فقط)'), findsOneWidget);
    expect(find.text('إضافة غرامة'), findsOneWidget);
    expect(find.byTooltip('غرامة سرية (اضغط للتفاصيل)'), findsOneWidget);

    await tester.tap(find.byTooltip('مزامنة اللائحة الرسمية'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        // Was a fixed «28»; the schedule has officialViolationsSchedule.length.
        // TAS-880: the sync now says existing items stay as they are.
        'سيتم استيراد أي بنود مفقودة من اللائحة الرسمية المعتمدة '
        '(${officialViolationsSchedule.length} مخالفة)، ولن تتغير البنود '
        'الموجودة. هل تود المتابعة؟',
      ),
      findsOneWidget,
    );
    await _closeDialog(tester, 'إلغاء');

    await tester.tap(find.byTooltip('حذف').first);
    await tester.pumpAndSettle();
    expect(find.text('تأكيد الحذف'), findsOneWidget);
    expect(
      find.text('هل أنت متأكد من حذف بند الغرامة:\n"تأخير" من اللائحة؟'),
      findsOneWidget,
    );
    await _closeDialog(tester, 'إلغاء');
  });

  testWidgets('English: a new rule keeps the Arabic createdBy fallback', (
    tester,
  ) async {
    final fs = await _seeded(english: true);
    await _pump(
      tester,
      fs,
      const Locale('en'),
      admin: _superAdmin(fullName: ''),
    );

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, en.prsNameLabel),
      'Uniform missing',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, en.prsFirstFineLabel),
      '50',
    );
    await tester.tap(find.widgetWithText(FilledButton, en.prsAddRuleButton));
    await tester.pumpAndSettle();

    final docs = await fs
        .collection('penalty_rules')
        .where('title', isEqualTo: 'Uniform missing')
        .get();
    expect(docs.docs, hasLength(1));
    expect(docs.docs.single.data()['createdBy'], 'سوبر أدمن');
    expect(find.text(en.prsAddedSnack), findsOneWidget);
  });

  // TAS-931: a long category («Missing data / features not enabled») must
  // not push the card's buttons off the card, and the dialog's amount labels
  // must not be cut, on phone widths with the normal and a 130% font.
  Future<void> pumpPhone(
    WidgetTester tester,
    Locale locale, {
    required double width,
    required double textScale,
  }) async {
    final fs = FakeFirebaseFirestore();
    final now = Timestamp.fromDate(DateTime(2026));
    await fs.collection('penalty_rules').doc('r-data').set({
      'title': 'Missing data',
      'defaultFine': 50,
      'isConfidential': false,
      'category': 'DATA_MISSING',
      'createdAt': now,
      'updatedAt': now,
      'createdBy': 'seed',
    });
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        // The app theme, so text is measured in the real font (Cairo).
        theme: AppTheme.lightTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: PenaltyRulesSettingsPage(
          adminDelegate: _superAdmin(),
          firestore: fs,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = locale.languageCode == 'en' ? en : ar;
    for (final width in const [360.0, 411.0]) {
      for (final scale in const [1.0, 1.3]) {
        final name = '${locale.languageCode}, ${width.toInt()}dp, x$scale';

        testWidgets('rule card keeps delete reachable ($name)', (
          tester,
        ) async {
          await pumpPhone(tester, locale, width: width, textScale: scale);
          expect(tester.takeException(), isNull);
          expect(find.text(l10n.catDataMissing), findsOneWidget);
          final delete = find.byTooltip(l10n.delete);
          expect(delete.hitTestable(), findsOneWidget);
          final cardBox = tester.getRect(find.byType(Card).first);
          final deleteBox = tester.getRect(delete);
          expect(
            cardBox.left <= deleteBox.left && deleteBox.right <= cardBox.right,
            isTrue,
            reason: 'delete $deleteBox is outside the card $cardBox',
          );
          await tester.tap(delete);
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
        });
      }
    }

    for (final scale in const [1.0, 1.3]) {
      testWidgets(
        'dialog amount labels are not cut at 360dp, x$scale '
        '(${locale.languageCode})',
        (tester) async {
          await pumpPhone(tester, locale, width: 360, textScale: scale);
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final label in [
            l10n.prsFirstFineLabel,
            l10n.prsRepeatFineLabel,
          ]) {
            final paragraph = tester.renderObject<RenderParagraph>(
              find.text(label).first,
            );
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: '"$label" is cut',
            );
          }
        },
      );
    }
  }
}
