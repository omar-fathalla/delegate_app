// TAS-145, TAS-146, TAS-163, TAS-184: the attendance pages of the web HR
// shell. The detail attendance log is an inner page with a breadcrumb, its
// «سجل تعديلات الحضور» goes to the sidebar tab filtered to the delegate, the
// reason filter is a normal dropdown, the attendance tab has no raw sizes,
// and the status badge does not overflow. TAS-186: the adjustments log
// shows an Arabic error state with retry. TAS-187: the detail log's status
// filter wraps at 360 px. Fake data only.
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_tab.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_delegate_attendance_detail_screen.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_empty_state.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
import 'package:delegate_app/web/hr_system/hr_web_header_bridge.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/min_font_size.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

Delegate _person(
  String uid,
  String name, {
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: uid,
  firstName: name,
  middleName: '',
  lastName: '',
  fullName: name,
  nationalityID: '2900000000${uid.hashCode.abs() % 10000}'.padRight(14, '0'),
  motherName: '',
  city: 'القاهرة',
  phoneNumber: '0100000${uid.hashCode.abs() % 10000}'.padRight(11, '0'),
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'o-fake',
  organizationName: 'سلسلة تجريبية',
  companyUID: 'co-alpha',
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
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

final _hr = _person('fake-hr', 'مسؤول تجريبي', role: UserRole.hr);
final _subject = _person('fake-d1', 'مندوب تجريبي أول');

void _webDesktop(WidgetTester t, {Size size = const Size(1440, 900)}) {
  WebRuntimePolicy.debugIsWebOverride = true;
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

/// One unfinished session (the longest badge label) this month.
Future<FakeFirebaseFirestore> _attendanceStore() async {
  final fs = FakeFirebaseFirestore();
  final now = DateTime.now();
  await fs.collection(kAttendanceCollection).doc('in-1').set({
    'delegateId': 'fake-d1',
    'companyId': 'co-alpha',
    'type': 'check_in',
    'timestamp': Timestamp.fromDate(DateTime(now.year, now.month, 1, 9)),
    'branchName': 'فرع تجريبي',
  });
  return fs;
}

Map<String, dynamic> _adjustment(String uid, String name, String reason) {
  final at = Timestamp.fromDate(DateTime(2026, 11, 2, 10));
  return {
    'companyUID': 'co-alpha',
    'delegateUID': uid,
    'delegateName': name,
    'branchName': 'فرع تجريبي',
    'sessionDate': at,
    'originalCheckInTime': at,
    'newCheckInTime': at,
    'adjustedAt': at,
    'reason': reason,
  };
}

Future<FakeFirebaseFirestore> _adjustmentsStore() async {
  final fs = FakeFirebaseFirestore();
  final logs = fs.collection(kAttendanceAdjustmentLogsCollection);
  await logs
      .doc('a1')
      .set(_adjustment('fake-d1', 'مندوب تجريبي أول', 'نسيان الانصراف'));
  await logs
      .doc('a2')
      .set(_adjustment('fake-d2', 'مندوب تجريبي ثان', 'خطأ في الجهاز'));
  return fs;
}

class _MockFirestore extends Mock implements FirebaseFirestore {}

class _MockCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockQuery extends Mock implements Query<Map<String, dynamic>> {}

/// Adjustments log whose first listen fails with permission-denied; later
/// listens read [data]. [listens] counts every listen.
({FirebaseFirestore db, int Function() listens}) _failingAdjustmentsDb(
  FakeFirebaseFirestore data,
) {
  final db = _MockFirestore();
  final coll = _MockCollection();
  final query = _MockQuery();
  var listens = 0;
  when(
    () => db.collection(kAttendanceAdjustmentLogsCollection),
  ).thenReturn(coll);
  when(
    () => coll.where(any(), isEqualTo: any(named: 'isEqualTo')),
  ).thenReturn(query);
  when(() => query.snapshots()).thenAnswer((_) {
    listens++;
    if (listens == 1) {
      return Stream.error(
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Missing or insufficient permissions.',
        ),
      );
    }
    return data
        .collection(kAttendanceAdjustmentLogsCollection)
        .where('companyUID', isEqualTo: 'co-alpha')
        .snapshots();
  });
  return (db: db, listens: () => listens);
}

/// The wide web shell's content area: a nested navigator with a host.
Widget _shellHost({required String parentTitle, required Widget tab}) {
  final key = GlobalKey<NavigatorState>();
  return MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Row(
        children: [
          const SizedBox(width: 260, child: Text('sidebar')),
          Expanded(
            child: HrInnerPageHost(
              navigatorKey: key,
              parentTitle: parentTitle,
              child: Navigator(
                key: key,
                pages: [MaterialPage<void>(child: Scaffold(body: tab))],
                onDidRemovePage: (_) {},
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _opener() => Builder(
  builder: (context) => Center(
    child: TextButton(
      onPressed: () => openHrDelegateAttendanceDetail(
        context,
        delegate: _subject,
        hrDelegate: _hr,
      ),
      child: const Text('open'),
    ),
  ),
);

/// TAS-443: one finished session with every warning label at once: offline
/// check-in and check-out with an untrusted time, and a check-out 1234 m
/// outside the branch.
Future<FakeFirebaseFirestore> _warningsStore() async {
  final fs = FakeFirebaseFirestore();
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, 1);
  await fs.collection(kAttendanceCollection).doc('in-w').set({
    'delegateId': 'fake-d1',
    'companyId': 'co-alpha',
    'type': 'check_in',
    'timestamp': Timestamp.fromDate(day.add(const Duration(hours: 9))),
    'checkOutTime': Timestamp.fromDate(day.add(const Duration(hours: 17))),
    'branchName': 'فرع تجريبي',
    'source': 'server',
    'offlineCheckIn': true,
    'timeTrusted': false,
    'offlineCheckOut': true,
    'checkOutTimeTrusted': false,
    'checkOutOutsideBranch': true,
    'checkOutVerifiedDistanceMeters': 1234,
    'qrCheck': 'none_on_qr_branch',
  });
  return fs;
}

/// The full text is laid out without being cut (no ellipsis, no max lines).
/// The real guard is the RenderFlex overflow error, which fails the test
/// (that is how it failed on the old label); these checks keep the label
/// free of maxLines / ellipsis.
void _expectWholeText(WidgetTester t, String text) {
  final f = find.text(text);
  expect(f, findsOneWidget, reason: text);
  final widget = t.widget<Text>(f);
  expect(widget.maxLines, isNull);
  expect(widget.overflow, isNull);
  final p = t.renderObject<RenderParagraph>(f);
  expect(p.didExceedMaxLines, isFalse);
  expect(p.size.width, lessThanOrEqualTo(p.constraints.maxWidth));
}

final _ar = lookupAppLocalizations(const Locale('ar'));

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() {
    // TAS-980: the detail screen reads the viewer's scope (HR of co-alpha).
    HRDelegateAttendanceDetailScreen.debugViewerScope = () async =>
        const AttendanceViewerScope.company('co-alpha');
  });

  tearDown(() {
    HRDelegateAttendanceDetailScreen.debugFirestore = null;
    HRDelegateAttendanceDetailScreen.debugViewerScope = null;
    HRAttendanceAdjustmentsScreen.debugFirestore = null;
    HrShellLink.debugReset();
    WebRuntimePolicy.debugReset();
  });

  group('TAS-145: detail log inside the shell', () {
    testWidgets('opens as an inner page with the breadcrumb, no app bar', (
      t,
    ) async {
      _webDesktop(t);
      final fs = await _attendanceStore();
      HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

      await t.pumpWidget(
        _shellHost(parentTitle: 'الحضور والانصراف', tab: _opener()),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();

      expect(find.text('sidebar'), findsOneWidget);
      final crumb = find.byKey(const ValueKey('hr_inner_page_breadcrumb'));
      expect(
        find.descendant(of: crumb, matching: find.text('الحضور والانصراف')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: crumb, matching: find.text('مندوب تجريبي أول')),
        findsOneWidget,
      );
      final screen = t.widget<HRDelegateAttendanceDetailScreen>(
        find.byType(HRDelegateAttendanceDetailScreen),
      );
      expect(screen.inShell, isTrue);
      expect(find.byType(AppBar), findsNothing);
      expect(
        find.byKey(const Key('hr_attendance_detail_toolbar')),
        findsOneWidget,
      );
      expect(
        t.getSize(find.byKey(const ValueKey('hr_inner_page_content'))).width,
        lessThanOrEqualTo(HrInnerPageWidth.wide),
      );
      expect(t.takeException(), isNull);

      // Back returns to the tab.
      await t.tap(find.byKey(const ValueKey('hr_inner_page_back')));
      await t.pumpAndSettle();
      expect(find.byType(HRDelegateAttendanceDetailScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('without a shell host it keeps the full-screen app bar', (
      t,
    ) async {
      _webDesktop(t);
      final fs = await _attendanceStore();
      HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: _opener()),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(
        find.byKey(const ValueKey('hr_inner_page_breadcrumb')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('hr_attendance_detail_toolbar')),
        findsNothing,
      );
    });
  });

  group('TAS-146: one «سجل تعديلات الحضور»', () {
    testWidgets('the edits button goes to the shell tab for this delegate', (
      t,
    ) async {
      _webDesktop(t);
      final fs = await _attendanceStore();
      HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;
      final requests = <(String, String)>[];
      final bridge = HrWebHeaderBridge();
      addTearDown(bridge.dispose);
      HrShellLink.attach(
        owner: Object(),
        selectTab: (_) {},
        selectMenu: (_) {},
        bridge: bridge,
        openAdjustments: ({required delegateUID, required delegateName}) =>
            requests.add((delegateUID, delegateName)),
      );

      await t.pumpWidget(
        _shellHost(parentTitle: 'الحضور والانصراف', tab: _opener()),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('hr_attendance_detail_open_edits')));
      await t.pumpAndSettle();

      expect(requests, [('fake-d1', 'مندوب تجريبي أول')]);
      // No full-screen copy of the log is pushed.
      expect(find.byType(HRAttendanceAdjustmentsScreen), findsNothing);
    });

    test('the shell passes the filter to the sidebar tab', () {
      final filter = HrAdjustmentsDelegateFilter(
        uid: 'fake-d1',
        name: 'مندوب تجريبي أول',
      );
      final tab = hrShellTab(
        index: kHrTabAdjustments,
        delegate: _hr,
        onNavigateToTab: (_) {},
        adjustmentsFilter: filter,
      );
      expect(tab, isA<HRAttendanceAdjustmentsScreen>());
      final screen = tab as HRAttendanceAdjustmentsScreen;
      expect(screen.delegateFilter, same(filter));
      expect(screen.showAppBar, isFalse);
    });

    testWidgets('the tab shows only the filtered delegate until cleared', (
      t,
    ) async {
      _webDesktop(t);
      final fs = await _adjustmentsStore();
      HRAttendanceAdjustmentsScreen.debugFirestore = () => fs;

      Widget build(HrAdjustmentsDelegateFilter? filter) => MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HRAttendanceAdjustmentsScreen(
            hrDelegate: _hr,
            showAppBar: false,
            delegateFilter: filter,
          ),
        ),
      );

      await t.pumpWidget(
        build(
          HrAdjustmentsDelegateFilter(uid: 'fake-d1', name: 'مندوب تجريبي أول'),
        ),
      );
      await t.pumpAndSettle();

      final chip = find.byKey(const Key('hr_adjustments_delegate_filter'));
      expect(chip, findsOneWidget);
      expect(
        find.descendant(
          of: chip,
          matching: find.text('المندوب: مندوب تجريبي أول'),
        ),
        findsOneWidget,
      );
      expect(find.text('مندوب تجريبي ثان'), findsNothing);
      expect(find.text('مندوب تجريبي أول'), findsWidgets);

      // Clearing the chip shows every delegate.
      await t.tap(find.byTooltip('عرض كل المناديب'));
      await t.pumpAndSettle();
      expect(chip, findsNothing);
      expect(find.text('مندوب تجريبي ثان'), findsWidgets);

      // A new request from the shell applies the filter again.
      await t.pumpWidget(
        build(
          HrAdjustmentsDelegateFilter(uid: 'fake-d2', name: 'مندوب تجريبي ثان'),
        ),
      );
      await t.pumpAndSettle();
      expect(chip, findsOneWidget);
      expect(find.text('مندوب تجريبي أول'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('«الأسباب» is a normal dropdown, not a full-width bar', (
      t,
    ) async {
      _webDesktop(t);
      final fs = await _adjustmentsStore();
      HRAttendanceAdjustmentsScreen.debugFirestore = () => fs;

      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HRAttendanceAdjustmentsScreen(
              hrDelegate: _hr,
              showAppBar: false,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final dropdown = find.byKey(const Key('hr_adjustments_reason_filter'));
      expect(dropdown, findsOneWidget);
      expect(t.widget(dropdown), isA<DropdownMenu<String>>());
      expect(t.getSize(dropdown).width, lessThan(400));
      expect(find.text('مندوب تجريبي ثان'), findsWidgets);

      await t.tap(dropdown);
      await t.pumpAndSettle();
      await t.tap(
        find
            .descendant(
              of: find.byType(MenuItemButton),
              matching: find.text('نسيان الانصراف'),
            )
            .last,
      );
      await t.pumpAndSettle();

      expect(find.text('مندوب تجريبي أول'), findsWidgets);
      expect(find.text('مندوب تجريبي ثان'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('TAS-443: offline and outside labels wrap, never cut', () {
    const offline = 'حضور وانصراف بدون إنترنت (الوقت غير مؤكد)';
    const outside = 'انصراف من برّه الفرع (1234 م)';

    // Inside the shell: 1148 px is the narrowest window that still shows the
    // table next to the 260 px sidebar (content 840 after the page padding);
    // 1700 px caps the page at HrInnerPageWidth.wide.
    for (final width in const [1148.0, 1700.0]) {
      testWidgets('table in the shell at ${width.toInt()} px (default font)', (
        t,
      ) async {
        _webDesktop(t, size: Size(width, 1000));
        final fs = await _warningsStore();
        HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

        await t.pumpWidget(
          _shellHost(parentTitle: 'الحضور والانصراف', tab: _opener()),
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();

        // The table, not the cards.
        expect(find.text('الإجراءات'), findsOneWidget);
        // In the narrowest table the long label really wraps.
        if (width == 1148.0) {
          final p = t.renderObject<RenderParagraph>(find.text(offline));
          final boxes = p.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: offline.length),
          );
          final lines = boxes.map((b) => b.top.round()).toSet();
          expect(lines.length, greaterThan(1));
        }
        expect(
          find.byKey(const Key('hr_attendance_offline_in-w')),
          findsOneWidget,
        );
        _expectWholeText(t, offline);
        _expectWholeText(t, outside);
        _expectWholeText(t, 'QR للمراجعة');
        expect(t.takeException(), isNull);
      });
    }

    // Cards: 1000 px in the shell (content under 840), and a 360 px phone.
    for (final width in const [1000.0, 360.0]) {
      testWidgets('cards at ${width.toInt()} px', (t) async {
        _webDesktop(t, size: Size(width, 1400));
        final fs = await _warningsStore();
        HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

        if (width > 600) {
          await t.pumpWidget(
            _shellHost(parentTitle: 'الحضور والانصراف', tab: _opener()),
          );
          await t.tap(find.text('open'));
        } else {
          await t.pumpWidget(
            MaterialApp(
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('ar'),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: HRDelegateAttendanceDetailScreen(
                  delegate: _subject,
                  hrDelegate: _hr,
                ),
              ),
            ),
          );
        }
        await t.pumpAndSettle();

        expect(find.text('الإجراءات'), findsNothing);
        _expectWholeText(t, offline);
        _expectWholeText(t, outside);
        _expectWholeText(t, 'QR للمراجعة');
        // TAS-695 (Grok note 3 on TAS-678): every session card shows its
        // whole yyyy/MM/dd date inside the screen, not just «no exception».
        final dates = find.byWidgetPredicate(
          (w) =>
              w is Text &&
              RegExp(r'^\d{4}/\d{2}/\d{2}$').hasMatch(w.data ?? ''),
        );
        expect(dates, findsWidgets);
        final screen = Offset.zero & t.view.physicalSize;
        for (final e in dates.evaluate()) {
          final f = find.byWidget(e.widget);
          final p = t.renderObject<RenderParagraph>(f);
          expect(p.didExceedMaxLines, isFalse);
          expect(p.size.width, lessThanOrEqualTo(p.constraints.maxWidth));
          final r = t.getRect(f);
          expect(r.left, greaterThanOrEqualTo(screen.left));
          expect(r.right, lessThanOrEqualTo(screen.right));
        }
        expect(t.takeException(), isNull);
      });
    }
  });

  group('TAS-184: status badge', () {
    // 800 px is the narrowest table layout; the default test font is much
    // wider than Cairo, like a wider fallback font in a browser.
    for (final size in const [Size(800, 900), Size(1024, 900)]) {
      testWidgets(
        'table: no overflow at ${size.width.toInt()} px (default font)',
        (t) async {
          _webDesktop(t, size: size);
          final fs = await _attendanceStore();
          HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

          await t.pumpWidget(
            MaterialApp(
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('ar'),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: HRDelegateAttendanceDetailScreen(
                  delegate: _subject,
                  hrDelegate: _hr,
                ),
              ),
            ),
          );
          await t.pumpAndSettle();

          final label = find.byKey(
            const Key('hr_attendance_status_badge_label'),
          );
          expect(label, findsWidgets);
          final text = t.widget<Text>(label.first);
          expect(text.overflow, TextOverflow.ellipsis);
          expect(text.maxLines, 1);
          expect(t.takeException(), isNull);
        },
      );
    }
  });

  group('TAS-184: approved status colors on web', () {
    Future<FakeFirebaseFirestore> store() async {
      final fs = FakeFirebaseFirestore();
      final logs = fs.collection(kAttendanceCollection);
      Map<String, dynamic> log(String type, DateTime at) => {
        'delegateId': 'fake-d1',
        'companyId': 'co-alpha',
        'type': type,
        'timestamp': Timestamp.fromDate(at),
        'branchName': 'فرع تجريبي',
      };
      // Normal check-out on 1 Oct and a past day left open (auto) on 2 Oct.
      // The check-in a minute ago (present) is written by [writeNow].
      await logs.doc('in-done').set(log('check_in', DateTime(2026, 10, 1, 9)));
      await logs.doc('out-done').set({
        ...log('check_out', DateTime(2026, 10, 1, 17)),
        'relatedCheckInId': 'in-done',
      });
      await logs.doc('in-auto').set(log('check_in', DateTime(2026, 10, 2, 9)));
      return fs;
    }

    // TAS-763: a check-in a minute ago, written right before the screen
    // reads it. Its day start turns the TAS-530 rule on, so the session
    // stays «حاضر» even if midnight passes while the test runs (it failed at
    // 00:00:13 UTC when the minute fell on the day before). The month comes
    // from the same time, not a second DateTime.now().
    Future<DateTime> writeNow(FakeFirebaseFirestore fs) async {
      final at = DateTime.now().subtract(const Duration(minutes: 1));
      MissingCheckOutRule.debugSet(DateTime(at.year, at.month, at.day));
      addTearDown(MissingCheckOutRule.debugReset);
      await fs.collection(kAttendanceCollection).doc('in-now').set({
        'delegateId': 'fake-d1',
        'companyId': 'co-alpha',
        'type': 'check_in',
        'timestamp': Timestamp.fromDate(at),
        'branchName': 'فرع تجريبي',
      });
      return at;
    }

    BoxDecoration badge(WidgetTester t, String id) {
      final box = t.widget<Container>(
        find
            .descendant(
              of: find.byKey(Key('hr_attendance_status_badge_$id')),
              matching: find.byType(Container),
            )
            .first,
      );
      return box.decoration! as BoxDecoration;
    }

    Future<BuildContext> pump(WidgetTester t, DateTime month) async {
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HRDelegateAttendanceDetailScreen(
              key: ValueKey(month),
              delegate: _subject,
              hrDelegate: _hr,
              initialMonth: month,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      return t.element(find.byType(HRDelegateAttendanceDetailScreen));
    }

    testWidgets('web: check-out = info, auto = warning, present = success', (
      t,
    ) async {
      _webDesktop(t);
      final fs = await store();
      HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

      var context = await pump(t, DateTime(2026, 10));
      var status = HrStatusColors.of(context);
      expect(badge(t, 'in-done').color, status.infoContainer);
      expect(badge(t, 'in-auto').color, status.warningContainer);

      final at = await writeNow(fs);
      context = await pump(t, DateTime(at.year, at.month));
      status = HrStatusColors.of(context);
      expect(badge(t, 'in-now').color, status.successContainer);
      expect(t.takeException(), isNull);
    });

    testWidgets('mobile keeps its badge colors', (t) async {
      WebRuntimePolicy.debugIsWebOverride = false;
      t.view.physicalSize = const Size(1440, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final fs = await store();
      HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

      final context = await pump(t, DateTime(2026, 10));
      final cs = Theme.of(context).colorScheme;
      // TAS-602: the colour comes from the theme, not a hand-picked shade.
      expect(
        badge(t, 'in-done').color,
        HrStatusColors.of(context).successContainer,
      );
      expect(badge(t, 'in-auto').color, cs.secondaryContainer);
    });
  });

  // TAS-763: the rule writeNow turns on (from the check-in's day) keeps a
  // check-in running whatever the clock does next: right after midnight, a
  // second before it, and across the last day of a month. Pure check of
  // isRunning; the screen itself still reads the real clock.
  group('TAS-763: «in-now» stays present across midnight', () {
    // The old-rule case below needs the rule off, whatever ran before.
    setUp(MissingCheckOutRule.debugReset);
    tearDown(MissingCheckOutRule.debugReset);
    for (final at in [
      DateTime(2026, 12, 8, 0, 0, 13),
      DateTime(2026, 12, 7, 23, 59, 59),
      DateTime(2026, 11, 30, 23, 59, 59),
    ]) {
      test('check-in at $at', () {
        final ruleFrom = DateTime(at.year, at.month, at.day);
        for (final later in const [
          Duration.zero,
          Duration(seconds: 2),
          Duration(minutes: 5),
        ]) {
          expect(
            MissingCheckOutRule.isRunning(
              checkIn: at,
              now: at.add(later),
              ruleFrom: ruleFrom,
            ),
            isTrue,
          );
        }
        // Without the rule (the old flake) a check-in before midnight read
        // after it was a past day.
        if (at.hour == 23) {
          expect(
            MissingCheckOutRule.isRunning(
              checkIn: at,
              now: at.add(const Duration(seconds: 2)),
            ),
            isFalse,
          );
        }
      });
    }
  });

  group('TAS-163: attendance tab tokens', () {
    String body(String source, String signature) {
      final start = source.indexOf(signature);
      expect(start, isNonNegative, reason: signature);
      final next = source.indexOf(RegExp(r'\n  Widget '), start + 10);
      return source.substring(start, next < 0 ? source.length : next);
    }

    test('date card, KPI cards and time group use HR tokens', () {
      final source = File(
        'lib/features/hr/presentation/pages/tabs/hr_attendance_tab.dart',
      ).readAsStringSync();
      for (final signature in const [
        'Widget _buildKpiCard(',
        'Widget _buildDateCard(',
        'Widget _buildTimeHoursGroup(',
      ]) {
        final code = body(source, signature);
        expect(
          RegExp(r'fontSize:\s*(isWide\s*\?\s*)?\d').hasMatch(code),
          isFalse,
          reason: '$signature has a raw font size',
        );
        expect(
          RegExp(r':\s*\d+(\.\d+)?\s*,\s*$', multiLine: true)
              .allMatches(code)
              .where(
                (m) => code
                    .substring(code.lastIndexOf('\n', m.start) + 1, m.start)
                    .contains('fontSize'),
              )
              .isEmpty,
          isTrue,
          reason: '$signature has a raw font size in a ternary',
        );
        expect(code.contains('Colors.amber'), isFalse, reason: signature);
        expect(
          RegExp(r'BorderRadius\.circular\(\d').hasMatch(code),
          isFalse,
          reason: '$signature has a raw radius',
        );
      }
    });
  });

  group('TAS-186: adjustments log error state', () {
    testWidgets('Arabic message and retry instead of the raw Firebase text', (
      t,
    ) async {
      _webDesktop(t);
      final fake = _failingAdjustmentsDb(await _adjustmentsStore());
      HRAttendanceAdjustmentsScreen.debugFirestore = () => fake.db;

      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HRAttendanceAdjustmentsScreen(
              hrDelegate: _hr,
              showAppBar: false,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final error = find.byKey(const Key('hr_adjustments_error'));
      expect(error, findsOneWidget);
      expect(t.widget(error), isA<HrEmptyState>());
      expect(find.text('تعذر تحميل سجل التعديلات'), findsOneWidget);
      expect(find.text('ليس لديك صلاحية لعرض سجل التعديلات.'), findsOneWidget);
      expect(find.textContaining('permission'), findsNothing);
      expect(find.textContaining('Missing or insufficient'), findsNothing);
      expect(fake.listens(), 1);

      await t.tap(find.text('إعادة المحاولة'));
      await t.pumpAndSettle();
      expect(fake.listens(), greaterThanOrEqualTo(2));
      expect(error, findsNothing);
      expect(find.text('مندوب تجريبي أول'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    test('messages never include the raw error', () {
      final raw = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'internal',
        message: 'raw English text',
      );
      expect(hrAdjustmentsLoadErrorMessage(_ar, raw), isNot(contains('raw')));
      expect(
        hrAdjustmentsLoadErrorMessage(_ar, Exception('boom')),
        'حدث خطأ أثناء تحميل سجل التعديلات. يرجى المحاولة مرة أخرى.',
      );
      expect(
        hrAdjustmentsLoadErrorMessage(
          _ar,
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        ),
        'تعذر الاتصال بالخادم. تحقق من الاتصال بالإنترنت ثم أعد المحاولة.',
      );
    });
  });

  // TAS-602 review (Grok, 30 Nov): the detail and adjustments screens on HR
  // web never show text below 12 at 1280dp (HrFont.labelSmallOf).
  group('TAS-602: no text below 12 on HR web at 1280', () {
    testWidgets('delegate attendance detail', (t) async {
      _webDesktop(t, size: const Size(1280, 1400));
      final fs = await _warningsStore();
      HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HRDelegateAttendanceDetailScreen(
              delegate: _subject,
              hrDelegate: _hr,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(textsBelow(t), isEmpty);
      expect(t.takeException(), isNull);
    });

    testWidgets('attendance adjustments log', (t) async {
      _webDesktop(t, size: const Size(1280, 1400));
      final fs = await _adjustmentsStore();
      HRAttendanceAdjustmentsScreen.debugFirestore = () => fs;
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HRAttendanceAdjustmentsScreen(
              hrDelegate: _hr,
              showAppBar: false,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('مندوب تجريبي أول'), findsWidgets);
      expect(textsBelow(t), isEmpty);
      expect(t.takeException(), isNull);
    });
  });

  group('TAS-187: status filter at 360 px', () {
    testWidgets('the three chips wrap without overflow (default font)', (
      t,
    ) async {
      // The default test font is much wider than Cairo, like a wider
      // fallback font in a browser.
      _webDesktop(t, size: const Size(360, 800));
      final fs = await _attendanceStore();
      HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HRDelegateAttendanceDetailScreen(
              delegate: _subject,
              hrDelegate: _hr,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final filter = find.byKey(const Key('hr_attendance_status_filter'));
      expect(filter, findsOneWidget);
      expect(t.widget(filter), isA<Wrap>());
      expect(
        find.descendant(of: filter, matching: find.byType(FilterChip)),
        findsNWidgets(3),
      );
      expect(t.getRect(filter).width, lessThanOrEqualTo(360));
      expect(t.takeException(), isNull);
    });
  });
}
