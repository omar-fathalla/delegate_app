// TAS-1104: attendance correction request (delegate form and cards, HR list).
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/features/hr/data/attendance_regularization.dart';
import 'package:delegate_app/features/hr/presentation/pages/delegate_leaves_and_requests_screen.dart';
import 'package:delegate_app/features/hr/presentation/widgets/attendance_regularization_widgets.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_regularization_panel.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'domain/services/payroll_fixtures.dart';

// 12:00 in Cairo on 21 Dec 2026, whatever the test machine's zone.
final _now = DateTime.utc(2026, 12, 21, 10);
DateTime _cairo(int d, int h, [int m = 0]) =>
    DateTime.utc(2026, 12, d, h - 2, m);

class _FakeApi implements AttendanceRegularizationApi {
  _FakeApi({
    this.sessions = const [],
    List<AttendanceRegularizationRequest>? items,
  }) : _items = items ?? [];
  final List<RegularizationSession> sessions;
  final List<AttendanceRegularizationRequest> _items;
  final submitted = <Map<String, dynamic>>[];
  final reviews = <String>[];
  final cancelled = <String>[];
  String? failWith;

  @override
  Future<List<RegularizationSession>> recentSessions(
    String c,
    String d,
  ) async => sessions;
  @override
  Stream<List<AttendanceRegularizationRequest>> watchOwn(String c, String d) =>
      Stream.value(_items);
  @override
  Stream<List<AttendanceRegularizationRequest>> watchCompany(String c) =>
      Stream.value(_items);
  @override
  Future<String> submit(Map<String, dynamic> data) async {
    if (failWith != null) throw RegularizationException(failWith);
    submitted.add(data);
    return 'q1';
  }

  @override
  Future<void> cancel(String id) async => cancelled.add(id);
  @override
  Future<void> review(
    String id, {
    required bool approve,
    String note = '',
  }) async => reviews.add('$id:${approve ? 'approve' : 'reject'}:$note');
}

class _ErrorApi extends _FakeApi {
  @override
  Stream<List<AttendanceRegularizationRequest>> watchOwn(String c, String d) =>
      Stream.error(Exception('permission-denied'));
}

class _FlakyApi extends _FakeApi {
  int calls = 0;
  @override
  Stream<List<AttendanceRegularizationRequest>> watchOwn(String c, String d) =>
      calls++ == 0
      ? Stream.error(Exception('index building'))
      : Stream.value([_req('p', RegularizationStatus.pending)]);
}

AttendanceRegularizationRequest _req(
  String id,
  RegularizationStatus status, {
  String note = '',
  DateTime? origOut,
}) => AttendanceRegularizationRequest(
  id: id,
  companyUID: kFakePayrollCompany,
  organizationUID: 'o-fake',
  delegateUID: 'fake-d1',
  delegateName: 'أحمد سمير حسن',
  status: status,
  day: '2026-12-20',
  zone: 'Africa/Cairo',
  requestedCheckIn: _cairo(20, 9),
  requestedCheckOut: _cairo(20, 17),
  reason: 'نسيت الانصراف',
  attendanceSessionId: 's1',
  originalCheckIn: _cairo(20, 9),
  originalCheckOut: origOut,
  reviewedByName: status == RegularizationStatus.pending ? '' : 'HR وهمي',
  reviewNote: note,
  createdAt: _cairo(20, 18),
);

Widget _app(Widget child, {String lang = 'ar', bool page = true}) =>
    MaterialApp(
      theme: TashilTheme.light(),
      locale: Locale(lang),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: page ? Scaffold(body: SingleChildScrollView(child: child)) : child,
    );

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(412, 915);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  setUpAll(CairoClock.ensureInitialized);

  group('data', () {
    test('sessions pair their check-out by every link, one company only', () {
      Timestamp t(DateTime d) => Timestamp.fromDate(d);
      final out = pairRegularizationSessions([
        MapEntry('a', {
          'type': 'check_in',
          'companyId': 'c1',
          'timestamp': t(_cairo(20, 9)),
        }),
        MapEntry('a_out', {
          'type': 'check_out',
          'companyId': 'c1',
          'timestamp': t(_cairo(20, 13)),
          'relatedCheckInId': 'a',
        }),
        MapEntry('b', {
          'type': 'check_in',
          'companyId': 'c1',
          'timestamp': t(_cairo(19, 9)),
          'checkOutDocId': 'b_out',
        }),
        MapEntry('b_out', {
          'type': 'check_out',
          'companyId': 'c1',
          'timestamp': t(_cairo(19, 17)),
        }),
        MapEntry('c', {
          'type': 'check_in',
          'companyId': 'c1',
          'timestamp': t(_cairo(18, 9)),
          'checkOutTime': t(_cairo(18, 15)),
        }),
        MapEntry('d', {
          'type': 'check_in',
          'companyId': 'c1',
          'timestamp': t(_cairo(17, 9)),
        }),
        MapEntry('x', {
          'type': 'check_in',
          'companyId': 'other',
          'timestamp': t(_cairo(20, 8)),
        }),
      ], 'c1');
      expect(out.map((s) => s.id), ['a', 'b', 'c', 'd']);
      expect(out[0].checkOut!.toUtc(), _cairo(20, 13));
      expect(out[1].checkOut!.toUtc(), _cairo(19, 17));
      expect(out[2].checkOut!.toUtc(), _cairo(18, 15));
      expect(out[3].checkOut, isNull);
    });

    test(
      'badge sums leaves and corrections; a corrections error counts 0',
      () async {
        final leaves = StreamController<int>();
        final corr = StreamController<int>();
        final seen = <int>[];
        final sub = sumPendingCounts(
          leaves.stream,
          corr.stream,
        ).listen(seen.add);
        corr.add(2); // nothing yet: no leaves count
        leaves.add(1);
        await pumpEventQueue();
        corr.addError(Exception('index building'));
        await pumpEventQueue();
        expect(seen, [3, 1]);
        await sub.cancel();
      },
    );

    test('HR list: every pending one plus the newest, no duplicates', () async {
      final pending = StreamController<List<AttendanceRegularizationRequest>>();
      final recent = StreamController<List<AttendanceRegularizationRequest>>();
      final out = <List<String>>[];
      final sub = mergeRegularizationStreams(
        pending.stream,
        recent.stream,
      ).listen((l) => out.add(l.map((r) => r.id).toList()));
      pending.add([_req('old-pending', RegularizationStatus.pending)]);
      await pumpEventQueue();
      expect(out, isEmpty, reason: 'waits for both');
      recent.add([
        _req('a', RegularizationStatus.approved),
        _req('old-pending', RegularizationStatus.pending),
      ]);
      await pumpEventQueue();
      expect(out.single, ['old-pending', 'a']);
      await sub.cancel();
    });

    test('pending first, then newest', () {
      final list = sortRegularizations([
        _req('old', RegularizationStatus.approved),
        _req('p', RegularizationStatus.pending),
      ]);
      expect(list.first.id, 'p');
    });
  });

  group('form rules (same as the server)', () {
    final l10n = lookupAppLocalizations(const Locale('ar'));
    String? v({
      TimeOfDay? i = const TimeOfDay(hour: 9, minute: 0),
      TimeOfDay? o = const TimeOfDay(hour: 17, minute: 0),
      String r = 'سبب',
      DateTime? day,
      DateTime? oi,
      DateTime? oo,
    }) => validateRegularization(
      l10n,
      day: day ?? DateTime(2026, 12, 20),
      checkIn: i,
      checkOut: o,
      reason: r,
      now: _now,
      zone: 'Africa/Cairo',
      originalIn: oi,
      originalOut: oo,
    );

    test('order of checks', () {
      expect(v(), isNull);
      expect(v(o: null), l10n.regNeedTimes);
      expect(v(o: const TimeOfDay(hour: 8, minute: 0)), l10n.regOutBeforeIn);
      expect(
        v(day: DateTime(2026, 12, 21), o: const TimeOfDay(hour: 13, minute: 0)),
        l10n.regFuture,
      );
      expect(v(r: '  '), l10n.regNeedReason);
      expect(v(oi: _cairo(20, 9), oo: _cairo(20, 17)), l10n.regNoChange);
      expect(v(oi: _cairo(20, 9), oo: _cairo(20, 13)), isNull);
    });
  });

  group('delegate form', () {
    testWidgets(
      'missed check-out: the session is chosen and the request sent',
      (t) async {
        _phone(t);
        final api = _FakeApi(
          sessions: [RegularizationSession(id: 's1', checkIn: _cairo(20, 9))],
        );
        await t.pumpWidget(
          _app(
            Builder(
              builder: (context) => RegularizationFormDialog(
                delegate: fakePayrollDelegate(),
                api: api,
                now: () => _now,
                zoneOf: (_) async => 'Africa/Cairo',
                pickTime: (_, _) async => const TimeOfDay(hour: 17, minute: 0),
              ),
            ),
            page: false,
          ),
        );
        await t.pumpAndSettle();
        final l10n = lookupAppLocalizations(const Locale('ar'));
        expect(find.byKey(const Key('reg_recorded')), findsOneWidget);
        // The menu shows the loaded session, not «no attendance» (review).
        final menu = t.widget<TextField>(
          find.descendant(
            of: find.byType(DropdownMenu<String>),
            matching: find.byType(TextField),
          ),
        );
        expect(menu.controller!.text, contains(l10n.regNoCheckOut));
        expect(find.textContaining(l10n.regNoCheckOut), findsWidgets);

        await t.tap(find.text(l10n.regSend));
        await t.pumpAndSettle();
        expect(find.text(l10n.regNeedTimes), findsOneWidget);

        await t.tap(find.byKey(const Key('reg_out')));
        await t.pumpAndSettle();
        await t.tap(find.text(l10n.regSend));
        await t.pumpAndSettle();
        expect(find.text(l10n.regNeedReason), findsOneWidget);

        await t.enterText(find.byKey(const Key('reg_reason')), 'نسيت الانصراف');
        await t.tap(find.text(l10n.regSend));
        await t.pumpAndSettle();
        expect(api.submitted.single, {
          'organizationId': 'o-fake',
          'companyId': kFakePayrollCompany,
          'day': '2026-12-20',
          'attendanceSessionId': 's1',
          'checkInMinutes': 540,
          'checkOutMinutes': 1020,
          'reason': 'نسيت الانصراف',
        });
      },
    );

    testWidgets('a day with no record sends no session; server message shown', (
      t,
    ) async {
      _phone(t);
      final api = _FakeApi()
        ..failWith = 'لديك طلب تعديل لهذا اليوم ما زال قيد المراجعة.';
      await t.pumpWidget(
        _app(
          RegularizationFormDialog(
            delegate: fakePayrollDelegate(),
            api: api,
            now: () => _now,
            zoneOf: (_) async => 'Africa/Cairo',
            pickTime: (_, i) async => i,
          ),
          page: false,
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('reg_in')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('reg_out')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('reg_reason')),
        'التطبيق كان واقف',
      );
      final l10n = lookupAppLocalizations(const Locale('ar'));
      await t.tap(find.text(l10n.regSend));
      await t.pumpAndSettle();
      expect(
        find.text('لديك طلب تعديل لهذا اليوم ما زال قيد المراجعة.'),
        findsOneWidget,
      );
      api.failWith = null;
      await t.tap(find.text(l10n.regSend));
      await t.pumpAndSettle();
      expect(api.submitted.single.containsKey('attendanceSessionId'), isFalse);
      expect(api.submitted.single['checkOutMinutes'], 1020);
    });
  });

  group('delegate cards', () {
    for (final lang in ['ar', 'en']) {
      testWidgets('status, reviewer and rejection reason ($lang)', (t) async {
        final l10n = lookupAppLocalizations(Locale(lang));
        final api = _FakeApi(
          items: [
            _req('p', RegularizationStatus.pending),
            _req('a', RegularizationStatus.approved, origOut: _cairo(20, 13)),
            _req('r', RegularizationStatus.rejected, note: 'الفرع ما أكّدش'),
          ],
        );
        await t.pumpWidget(
          _app(
            DelegateRegularizationSection(
              delegate: fakePayrollDelegate(),
              api: api,
            ),
            lang: lang,
          ),
        );
        await t.pumpAndSettle();
        expect(find.text(l10n.regStatusPending), findsOneWidget);
        expect(find.text(l10n.regStatusApproved), findsOneWidget);
        expect(find.text(l10n.regStatusRejected), findsOneWidget);
        expect(find.textContaining('الفرع ما أكّدش'), findsOneWidget);
        expect(find.byKey(const Key('reg_cancel_p')), findsOneWidget);
        expect(find.byKey(const Key('reg_cancel_a')), findsNothing);
        await t.tap(find.byKey(const Key('reg_cancel_p')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('reg_cancel_confirm')));
        await t.pumpAndSettle();
        expect(api.cancelled, ['p']);
      });
    }
  });

  testWidgets('delegate tab shows a load error instead of a blank page', (
    t,
  ) async {
    await t.pumpWidget(
      _app(
        DelegateRegularizationSection(
          delegate: fakePayrollDelegate(),
          api: _ErrorApi(),
          showHeader: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('reg_load_failed')), findsOneWidget);
  });

  test('TAS-1110: only the digits are isolated, «9:00 ص» keeps its order', () {
    expect(regularizationIsolateDigits('9:00 ص'), '\u20669:00\u2069 ص');
    expect(regularizationIsolateDigits('5:00 PM'), '\u20665:00\u2069 PM');
    expect(regularizationIsolateDigits('17:30'), '\u206617:30\u2069');
  });

  testWidgets('TAS-1110: retry listens again after a failed load', (t) async {
    final api = _FlakyApi();
    await t.pumpWidget(
      _app(
        DelegateRegularizationSection(
          delegate: fakePayrollDelegate(),
          api: api,
          showHeader: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('reg_load_failed')), findsOneWidget);
    await t.tap(find.byKey(const Key('reg_retry')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('reg_load_failed')), findsNothing);
    expect(find.byKey(const Key('reg_card_p')), findsOneWidget);
  });

  group('HR panel', () {
    testWidgets('approve and reject call the server; reject needs a note', (
      t,
    ) async {
      t.view.physicalSize = const Size(1440, 2000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final api = _FakeApi(
        items: [
          _req('p', RegularizationStatus.pending),
          _req('r', RegularizationStatus.rejected),
        ],
      );
      await t.pumpWidget(
        _app(
          HrRegularizationPanel(
            hrDelegate: fakePayrollDelegate(role: UserRole.hr),
            api: api,
          ),
        ),
      );
      await t.pumpAndSettle();
      final l10n = lookupAppLocalizations(const Locale('ar'));
      expect(find.byKey(const Key('hr_reg_card_p')), findsOneWidget);
      expect(
        find.byKey(const Key('hr_reg_card_r')),
        findsNothing,
        reason: 'pending filter',
      );
      expect(find.text(l10n.regRecorded), findsOneWidget);
      expect(find.text(l10n.regRequested), findsOneWidget);

      await t.tap(find.byKey(const Key('reg_approve_p')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('reg_approve_confirm')));
      await t.pumpAndSettle();
      expect(api.reviews, ['p:approve:']);

      await t.tap(find.byKey(const Key('reg_reject_p')));
      await t.pumpAndSettle();
      final confirm = t.widget<TextButton>(
        find.byKey(const Key('reg_reject_confirm')),
      );
      expect(confirm.onPressed, isNull, reason: 'no note yet');
      await t.enterText(
        find.byKey(const Key('reg_reject_note')),
        'الفرع ما أكّدش',
      );
      await t.pump();
      await t.tap(find.byKey(const Key('reg_reject_confirm')));
      await t.pumpAndSettle();
      expect(api.reviews.last, 'p:reject:الفرع ما أكّدش');

      await t.tap(find.byKey(const Key('reg_filter_rejected')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('hr_reg_card_r')), findsOneWidget);
      expect(find.byKey(const Key('reg_approve_r')), findsNothing);
    });

    testWidgets('roles the server refuses see the list without the buttons', (
      t,
    ) async {
      await t.pumpWidget(
        _app(
          HrRegularizationPanel(
            hrDelegate: fakePayrollDelegate(role: UserRole.accountant),
            api: _FakeApi(items: [_req('p', RegularizationStatus.pending)]),
          ),
          lang: 'en',
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const Key('hr_reg_card_p')), findsOneWidget);
      expect(find.byKey(const Key('reg_approve_p')), findsNothing);
      expect(find.text('Attendance corrections'), findsOneWidget);
    });
  });

  group('tabs (mockup)', () {
    Widget tabs(Stream<int> pending, List<int> seen) => _app(
      SizedBox(
        height: 600,
        child: RegularizationTabs(
          correctionsLabel: 'تعديل الحضور',
          otherLabel: 'الإجازات والأعذار',
          corrections: const Text('corrections-body'),
          other: const Text('other-body'),
          pendingCount: pending,
          onIndexChanged: seen.add,
        ),
      ),
    );

    testWidgets('opens on the existing content when nothing is pending', (
      t,
    ) async {
      final seen = <int>[];
      await t.pumpWidget(tabs(Stream.value(0), seen));
      await t.pumpAndSettle();
      expect(find.text('other-body'), findsOneWidget);
      expect(find.byType(Badge), findsNothing);
      await t.tap(find.text('تعديل الحضور'));
      await t.pumpAndSettle();
      expect(find.text('corrections-body'), findsOneWidget);
      expect(seen.last, 0);
    });

    testWidgets('moves to corrections once when some are pending', (t) async {
      final seen = <int>[];
      await t.pumpWidget(tabs(Stream.value(2), seen));
      await t.pumpAndSettle();
      expect(find.text('corrections-body'), findsOneWidget);
      expect(find.byType(Badge), findsOneWidget);
    });
  });
}
