// TAS-840: the supervisor home «Delegates today» sheet follows the app
// language. In English no fixed text is Arabic (the Serco demo showed
// «سجل حضور وانصراف اليوم», «جميع السلاسل (12)», «الهاتف:», «غائب»); in
// Arabic the texts stay exactly as before (Maestro and users rely on them).
// The «All chains» label is not kept in the sheet's static cache, so a
// language switch without a restart shows the new language.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_home_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _arabic = RegExp('[؀-ۿ]');

Delegate _person({
  required String uid,
  required String fullName,
  required String phone,
  UserRole role = UserRole.delegate,
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: uid,
  firstName: fullName.split(' ').first,
  middleName: '',
  lastName: fullName.split(' ').last,
  fullName: fullName,
  nationalityID: '784199012345678',
  motherName: '',
  city: '',
  phoneNumber: phone,
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: 'seed-fake-co-tas840',
  companyName: 'Fake Company TAS-840',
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
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

final _supervisor = _person(
  uid: 'seed-fake-supervisor-tas840',
  fullName: 'Khalid Rahman',
  phone: '0500000000',
  role: UserRole.admin,
  position: DelegatePosition.supervisor,
);

final _rows = [
  (
    delegate: _person(
      uid: 'd1',
      fullName: 'Present Delegate',
      phone: '0501111111',
    ),
    checkInTime: DateTime(2026, 12, 12, 9, 5) as DateTime?,
    checkOutTime: null as DateTime?,
    branchName: 'Al Barsha' as String?,
    isOnLeave: false,
  ),
  (
    delegate: _person(
      uid: 'd2',
      fullName: 'Done Delegate',
      phone: '0502222222',
    ),
    checkInTime: DateTime(2026, 12, 12, 8, 0) as DateTime?,
    checkOutTime: DateTime(2026, 12, 12, 16, 30) as DateTime?,
    branchName: 'Al Barsha' as String?,
    isOnLeave: false,
  ),
  (
    delegate: _person(
      uid: 'd3',
      fullName: 'Absent Delegate',
      phone: '0503333333',
    ),
    checkInTime: null as DateTime?,
    checkOutTime: null as DateTime?,
    branchName: null as String?,
    isOnLeave: false,
  ),
  (
    delegate: _person(
      uid: 'd4',
      fullName: 'Leave Delegate',
      phone: '0504444444',
    ),
    checkInTime: null as DateTime?,
    checkOutTime: null as DateTime?,
    branchName: null as String?,
    isOnLeave: true,
  ),
];

/// Every visible string: Text / RichText content, hints and tooltips.
List<String> _visibleStrings(WidgetTester t) {
  final out = <String>[];
  for (final w in t.widgetList<Text>(find.byType(Text))) {
    out.add(w.data ?? w.textSpan?.toPlainText() ?? '');
  }
  for (final w in t.widgetList<RichText>(find.byType(RichText))) {
    out.add(w.text.toPlainText());
  }
  for (final w in t.widgetList<TextField>(find.byType(TextField))) {
    out.add(w.decoration?.hintText ?? '');
  }
  for (final w in t.widgetList<Tooltip>(find.byType(Tooltip))) {
    out.add(w.message ?? '');
  }
  return out;
}

bool _anyContains(WidgetTester t, String s) =>
    _visibleStrings(t).any((v) => v.contains(s));

Future<void> _pumpSheet(
  WidgetTester t,
  Locale locale, {
  String initialFilter = 'all',
  Map<String, String> chains = const {'org-carrefour': 'Carrefour'},
  Map<String, ({String organizationId, String organizationName})> rowChains =
      const {},
  List<String?>? branchNames,
}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      // A new key per locale so the sheet state (and initState) runs again,
      // like reopening the sheet after a language switch.
      key: ValueKey(locale),
      theme: AppTheme.lightTheme(),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: debugAdminAttendanceSheet(
          adminDelegate: _supervisor,
          rows: branchNames == null
              ? _rows
              : [
                  for (var i = 0; i < _rows.length; i++)
                    (
                      delegate: _rows[i].delegate,
                      checkInTime: _rows[i].checkInTime,
                      checkOutTime: _rows[i].checkOutTime,
                      branchName: branchNames[i],
                      isOnLeave: _rows[i].isOnLeave,
                    ),
                ],
          chains: chains,
          rowChains: rowChains,
          initialFilter: initialFilter,
        ),
      ),
    ),
  );
  await t.pump();
}

/// The sheet opens on «present today»; pick another status from its menu.
Future<void> _pickStatus(WidgetTester t, String current, String next) async {
  await t.tap(find.text(current).first);
  await t.pumpAndSettle();
  await t.tap(find.text(next).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('English: no Arabic letter in the sheet', (t) async {
    await _pumpSheet(t, const Locale('en'));
    expect(find.text('Present today (2)'), findsWidgets);
    await _pickStatus(t, 'Present today (2)', 'All delegates (4)');

    final bad = _visibleStrings(t).where(_arabic.hasMatch).toSet();
    expect(bad, isEmpty, reason: 'Arabic text in the English sheet: $bad');

    expect(find.text("Today's check-in and check-out log"), findsOneWidget);
    expect(find.text('All delegates (4)'), findsWidgets);
    expect(find.text('All chains (4)'), findsWidgets);
    expect(
      find.widgetWithText(
        TextField,
        'Search by delegate name or phone number...',
      ),
      findsOneWidget,
    );
    expect(_anyContains(t, 'Phone: '), isTrue);
    expect(find.text('Present'), findsNWidgets(2));
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('On Leave'), findsOneWidget);
    expect(_anyContains(t, 'Check-in: '), isTrue);
    expect(_anyContains(t, 'Check-out: '), isTrue);
    expect(find.text('No check-out yet'), findsWidgets);
    expect(_anyContains(t, 'Branch: '), isTrue);
  });

  testWidgets('English: the status menu items and the empty state', (t) async {
    await _pumpSheet(t, const Locale('en'));

    await t.tap(find.text('Present today (2)').first);
    await t.pumpAndSettle();
    expect(find.text('All delegates (4)'), findsWidgets);
    expect(find.text('Absent today (1)'), findsWidgets);
    await t.tap(find.text('Absent today (1)').last);
    await t.pumpAndSettle();
    expect(find.text('Absent Delegate'), findsOneWidget);
    expect(find.text('Present Delegate'), findsNothing);

    await t.enterText(find.byType(TextField), 'nobody-matches');
    await t.pumpAndSettle();
    expect(find.text('No delegates match this search'), findsOneWidget);
    final bad = _visibleStrings(t).where(_arabic.hasMatch).toSet();
    expect(bad, isEmpty, reason: 'Arabic text after filtering: $bad');
  });

  testWidgets('English: the chain filter still filters', (t) async {
    await _pumpSheet(t, const Locale('en'));

    await t.tap(find.text('All chains (4)').first);
    await t.pumpAndSettle();
    expect(find.text('Carrefour (0)'), findsWidgets);
    await t.tap(find.text('Carrefour (0)').last);
    await t.pumpAndSettle();
    expect(find.text('No delegates match this search'), findsOneWidget);
  });

  testWidgets('Arabic: the texts are the same as before', (t) async {
    await _pumpSheet(t, const Locale('ar'));
    expect(find.text('الحاضرون اليوم (2)'), findsWidgets);
    await _pickStatus(t, 'الحاضرون اليوم (2)', 'إجمالي المناديب (4)');

    expect(find.text('سجل حضور وانصراف اليوم'), findsOneWidget);
    expect(find.text('إجمالي المناديب (4)'), findsWidgets);
    expect(find.text('جميع السلاسل (4)'), findsWidgets);
    expect(
      find.widgetWithText(TextField, 'ابحث باسم المندوب أو رقم الهاتف...'),
      findsOneWidget,
    );
    expect(_anyContains(t, 'الهاتف: '), isTrue);
    expect(find.text('حاضر'), findsNWidgets(2));
    expect(find.text('غائب'), findsOneWidget);
    expect(find.text('في إجازة'), findsOneWidget);
    expect(_anyContains(t, 'الحضور: '), isTrue);
    expect(_anyContains(t, 'الانصراف: '), isTrue);
    expect(find.text('لم يسجل انصراف بعد'), findsWidgets);
    expect(_anyContains(t, 'الفرع: '), isTrue);
  });

  testWidgets('switching Arabic → English without a restart', (t) async {
    await _pumpSheet(t, const Locale('ar'));
    expect(find.text('جميع السلاسل (4)'), findsWidgets);

    await _pumpSheet(t, const Locale('en'));
    expect(find.text('All chains (4)'), findsWidgets);
    expect(find.text('جميع السلاسل (4)'), findsNothing);
  });

  test('add-chains snackbar: singular and plural in English', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(
      en.adminHomeChainsRequested(1),
      startsWith('Request sent to add 1 chain to'),
    );
    expect(
      en.adminHomeChainsRequested(3),
      startsWith('Request sent to add 3 chains to'),
    );
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(
      ar.adminHomeChainsRequested(2),
      startsWith('تم إرسال طلب ضم 2 سلسلة للشركة.'),
    );
  });

  group('TAS-865: chain names from raw data follow the language', () {
    // Raw names as stored: Arabic organization names and an English branch
    // that starts with the chain name.
    const rawChains = {
      'org-carrefour': 'كارفور',
      'org-zahran': 'زهران ماركت',
      'org-fathalla': 'fathalla',
    };
    const rowChains = {
      'd1': (organizationId: 'org-carrefour', organizationName: 'كارفور'),
      'd3': (organizationId: 'org-zahran', organizationName: 'زهران ماركت'),
    };
    const branchNames = <String?>[
      'Carrefour City Centre',
      'Al Barsha',
      null,
      null,
    ];

    Future<void> pump(WidgetTester t, Locale locale) => _pumpSheet(
      t,
      locale,
      chains: rawChains,
      rowChains: rowChains,
      branchNames: branchNames,
    );

    testWidgets('English: filter and badges in English, no Arabic', (t) async {
      await pump(t, const Locale('en'));
      await _pickStatus(t, 'Present today (2)', 'All delegates (4)');

      final bad = _visibleStrings(t).where(_arabic.hasMatch).toSet();
      expect(bad, isEmpty, reason: 'Arabic text in the English sheet: $bad');
      // Badge of the present delegate (branch prefix) and the absent one.
      expect(find.text('Carrefour'), findsWidgets);
      expect(find.text('Zahran Market'), findsWidgets);

      await t.tap(find.text('All chains (4)').first);
      await t.pumpAndSettle();
      expect(find.text('Carrefour (1)'), findsWidgets);
      expect(find.text('Zahran Market (1)'), findsWidgets);
      expect(find.text('Fathalla Market (0)'), findsWidgets);
      final menuBad = _visibleStrings(t).where(_arabic.hasMatch).toSet();
      expect(menuBad, isEmpty, reason: 'Arabic in the chain menu: $menuBad');

      // The filter still filters.
      await t.tap(find.text('Carrefour (1)').last);
      await t.pumpAndSettle();
      expect(find.text('Present Delegate'), findsOneWidget);
      expect(find.text('Absent Delegate'), findsNothing);
    });

    testWidgets('Arabic: the chain names stay Arabic', (t) async {
      await pump(t, const Locale('ar'));
      await _pickStatus(t, 'الحاضرون اليوم (2)', 'إجمالي المناديب (4)');
      expect(find.text('كارفور'), findsWidgets);
      expect(find.text('زهران ماركت'), findsWidgets);

      await t.tap(find.text('جميع السلاسل (4)').first);
      await t.pumpAndSettle();
      expect(find.text('كارفور (1)'), findsWidgets);
      expect(find.text('زهران ماركت (1)'), findsWidgets);
      expect(find.text('فتح الله ماركت (0)'), findsWidgets);
      await t.tap(find.text('زهران ماركت (1)').last);
      await t.pumpAndSettle();
      expect(find.text('Absent Delegate'), findsOneWidget);
      expect(find.text('Present Delegate'), findsNothing);
    });

    testWidgets('Arabic → English from the cached sheet', (t) async {
      await pump(t, const Locale('ar'));
      expect(find.text('كارفور'), findsWidgets);

      await pump(t, const Locale('en'));
      expect(find.text('Carrefour'), findsWidgets);
      expect(find.text('كارفور'), findsNothing);
    });
  });

  testWidgets(
    'TAS-865: the chain filter matches the same chain written in the other '
    'language (cached names, raw delegate names)',
    (t) async {
      // Menu value cached in Arabic, the row's chain stored in English under
      // another id, so only the name can match.
      await _pumpSheet(
        t,
        const Locale('en'),
        chains: const {'org-carrefour': 'كارفور'},
        rowChains: const {
          'd1': (
            organizationId: 'org-carrefour-legacy',
            organizationName: 'Carrefour Egypt',
          ),
        },
      );
      await _pickStatus(t, 'Present today (2)', 'All delegates (4)');
      await t.tap(find.text('All chains (4)').first);
      await t.pumpAndSettle();
      expect(find.text('Carrefour (1)'), findsWidgets);
      await t.tap(find.text('Carrefour (1)').last);
      await t.pumpAndSettle();
      expect(find.text('Present Delegate'), findsOneWidget);
      expect(find.text('Done Delegate'), findsNothing);
    },
  );
}
