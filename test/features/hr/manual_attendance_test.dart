// TAS-395: HR manual attendance (form rules, the «يدوي» label, payroll).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/domain/entities/company_payroll_config.dart';
import 'package:delegate_app/features/hr/domain/services/delegate_payroll_calculator.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_manual_attendance.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'domain/services/payroll_fixtures.dart';

class _FakeApi implements HrManualAttendanceApi {
  final calls = <Map<String, dynamic>>[];
  String? fail;
  @override
  Future<void> add(Delegate delegate, ManualAttendanceRequest request) async {
    if (fail != null) throw HrManualAttendanceException(fail!);
    calls.add(request.toCallableData(delegate));
  }
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

// 14:00 in Cairo (UTC+2), whatever the test machine's time zone.
final _now = DateTime.utc(2026, 11, 28, 12);

void main() {
  setUpAll(CairoClock.ensureInitialized);

  group('form rules (same as the server)', () {
    const nine = TimeOfDay(hour: 9, minute: 0);
    const five = TimeOfDay(hour: 17, minute: 0);
    final yesterday = DateTime(2026, 11, 27);
    String? v({
      DateTime? day,
      TimeOfDay? i = nine,
      TimeOfDay? o = five,
      String? r = 'x',
    }) => validateManualAttendance(
      day: day,
      checkIn: i,
      checkOut: o,
      reason: r,
      now: _now,
    );

    test('a full past session with a reason passes', () {
      expect(v(day: yesterday), isNull);
    });
    test('refusals', () {
      expect(v(), HrManualAttendanceTexts.needDate);
      expect(v(day: yesterday, o: null), HrManualAttendanceTexts.needTimes);
      expect(v(day: yesterday, o: nine), HrManualAttendanceTexts.outBeforeIn);
      expect(
        v(day: DateTime(2026, 11, 28)),
        HrManualAttendanceTexts.future,
        reason: 'today 17:00 is after 14:00',
      );
      expect(v(day: yesterday, r: '  '), HrManualAttendanceTexts.needReason);
    });
    test('"today" and "future" are read in Cairo, not on the browser clock', () {
      // 14:00 Cairo = 12:00 on a UTC browser: today 13:00 has passed in Cairo.
      expect(
        v(day: DateTime(2026, 11, 28), o: const TimeOfDay(hour: 13, minute: 0)),
        isNull,
      );
      expect(cairoToday(_now), DateTime(2026, 11, 28));
      // 22:30 UTC = 00:30 Cairo on 29 Nov: a UTC browser is still on the 28th.
      final lateNow = DateTime.utc(2026, 11, 28, 22, 30);
      expect(cairoToday(lateNow), DateTime(2026, 11, 29));
      String? at(DateTime day, TimeOfDay i, TimeOfDay o) =>
          validateManualAttendance(
            day: day,
            checkIn: i,
            checkOut: o,
            reason: 'x',
            now: lateNow,
          );
      expect(
        at(
          DateTime(2026, 11, 29),
          const TimeOfDay(hour: 0, minute: 5),
          const TimeOfDay(hour: 0, minute: 20),
        ),
        isNull,
      );
      expect(
        at(
          DateTime(2026, 11, 29),
          const TimeOfDay(hour: 0, minute: 5),
          const TimeOfDay(hour: 1, minute: 0),
        ),
        HrManualAttendanceTexts.future,
      );
      // Summer time (UTC+3): 12:00 UTC on 15 Jul = 15:00 Cairo.
      expect(
        validateManualAttendance(
          day: DateTime(2026, 7, 15),
          checkIn: const TimeOfDay(hour: 9, minute: 0),
          checkOut: const TimeOfDay(hour: 14, minute: 30),
          reason: 'x',
          now: DateTime.utc(2026, 7, 15, 12),
        ),
        isNull,
      );
    });
  });

  test('who sees the button: HR, company supervisor, super admin', () {
    Delegate p(UserRole r) => fakePayrollDelegate(role: r);
    expect(mayAddManualAttendance(p(UserRole.hr)), isTrue);
    expect(mayAddManualAttendance(p(UserRole.admin)), isTrue);
    expect(mayAddManualAttendance(p(UserRole.superAdmin)), isTrue);
    for (final r in [
      UserRole.accountant,
      UserRole.delegate,
      UserRole.branchesMarketingManager,
      UserRole.organizationAdmin,
      UserRole.technicalSupport,
    ]) {
      expect(mayAddManualAttendance(p(r)), isFalse, reason: r.name);
    }
    expect(mayAddManualAttendance(null), isFalse);
  });

  test(
    'callable data: the delegate ids and company from the delegate record',
    () {
      final d = fakePayrollDelegate();
      final data = ManualAttendanceRequest(
        day: DateTime(2026, 11, 7),
        checkIn: const TimeOfDay(hour: 9, minute: 5),
        checkOut: const TimeOfDay(hour: 17, minute: 0),
        reason: kManualAttendanceReasons.first,
        branch: const Branch(
          id: 'b1',
          branchName: 'فرع أ',
          latitude: 0,
          longitude: 0,
          geofenceRadius: 100,
        ),
      ).toCallableData(d);
      expect(data['delegateId'], d.uid);
      expect(data['companyId'], d.companyUID);
      expect(data['organizationId'], d.organizationUID);
      expect(data['branchId'], 'b1');
      expect(data['day'], '2026-11-07');
      expect(data['checkInMinutes'], 9 * 60 + 5);
      expect(data['checkOutMinutes'], 17 * 60);
    },
  );

  testWidgets('the dialog refuses a missing time, then sends', (tester) async {
    final api = _FakeApi();
    bool? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  result = await showHrManualAttendanceDialog(
                    context,
                    delegate: fakePayrollDelegate(),
                    branches: const [],
                    api: api,
                    now: () => _now,
                  ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(HrManualAttendanceTexts.title), findsOneWidget);
    await tester.tap(find.text(HrManualAttendanceTexts.save));
    await tester.pumpAndSettle();
    expect(find.text(HrManualAttendanceTexts.needDate), findsOneWidget);
    expect(api.calls, isEmpty);

    // Fill the day by typing (DateField), then both times through the picker.
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('manual_att_day')),
        matching: find.byType(TextField),
      ),
      '27/11/2026',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    for (final k in ['manual_att_in', 'manual_att_out']) {
      await tester.tap(find.byKey(Key(k)));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .text(
              MaterialLocalizations.of(
                tester.element(find.byType(Dialog).last),
              ).okButtonLabel,
            )
            .last,
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text(HrManualAttendanceTexts.save));
    await tester.pumpAndSettle();
    expect(api.calls, hasLength(1));
    expect(api.calls.single['reason'], kManualAttendanceReasons.first);
    expect(result, isTrue);
  });

  testWidgets(
    '«يدوي» label with the reason in the tooltip, no overflow at 120dp',
    (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Center(
              child: SizedBox(
                width: 120,
                child: AttendanceManualLabel(
                  reason: 'جهاز جديد بانتظار الموافقة',
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(HrManualAttendanceTexts.label), findsOneWidget);
      final tip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tip.message, contains('جهاز جديد بانتظار الموافقة'));
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'the audit record (manual_entry) reads in the adjustments screen',
    () async {
      final db = FakeFirebaseFirestore();
      // Same keys hrAddManualAttendance writes (buildManualDocs audit).
      final inAt = DateTime.utc(2026, 11, 27, 7);
      final outAt = DateTime.utc(2026, 11, 27, 15);
      await db.collection('attendance_adjustment_logs').doc('z').set({
        'type': 'manual_entry',
        'companyUID': kFakePayrollCompany,
        'organizationUID': 'o-fake',
        'delegateUID': 'fake-d1',
        'delegateName': 'أحمد سمير حسن',
        'delegatePhone': '01000000001',
        'branchName': 'فرع أ',
        'attendanceSessionId': 'a',
        'sessionDate': Timestamp.fromDate(DateTime.utc(2026, 11, 26, 22)),
        'originalCheckInTime': Timestamp.fromDate(inAt),
        'newCheckInTime': Timestamp.fromDate(inAt),
        'originalCheckOutTime': null,
        'newCheckOutTime': Timestamp.fromDate(outAt),
        'isNewCheckOutCreated': true,
        'originalDurationMinutes': 0,
        'newDurationMinutes': 480,
        'adjustedByUID': 'hr1',
        'adjustedByName': 'HR Fake',
        'adjustedByRole': 'hr',
        'reason': kManualAttendanceReasons.first,
        'adjustedAt': Timestamp.fromDate(outAt),
      });
      final r = AttendanceAdjustmentRecord.fromFirestore(
        await db.collection('attendance_adjustment_logs').doc('z').get(),
      );
      expect(
        r.delegateUID,
        'fake-d1',
        reason: 'the per-delegate filter matches',
      );
      expect(r.delegateName, 'أحمد سمير حسن');
      expect(r.adjustedByName, 'HR Fake');
      expect(r.sessionDate.toUtc(), DateTime.utc(2026, 11, 26, 22));
      expect(r.durationDiffMinutes, 480);
      expect(r.reason, kManualAttendanceReasons.first);
    },
  );

  group('payroll (TAS-395)', () {
    setUp(() => MissingCheckOutRule.debugSet(null));
    tearDown(MissingCheckOutRule.debugReset);

    test('a manual session counts the day attended, not absent', () {
      final d = fakePayrollDelegate();
      const config = CompanyPayrollConfig(companyUID: kFakePayrollCompany);
      Map<String, dynamic> log(String type, DateTime t) => {
        'delegateId': d.uid,
        'userId': d.uid,
        'companyId': kFakePayrollCompany,
        'type': type,
        'timestamp': Timestamp.fromDate(t),
        'isManualEntry': true,
        'adjustmentReason': 'جهاز جديد بانتظار الموافقة',
      };
      DelegatePayrollItem run(List<Map<String, dynamic>> att) =>
          DelegatePayrollCalculator.compute(
            delegate: d,
            config: config,
            wallet: const {'baseSalary': 2600, 'dailyShiftHours': 8},
            attendance: att,
            leaves: const [],
            penalties: const [],
            month: DateTime(2026, 10),
            now: DateTime(2026, 11, 2, 9),
          );
      final without = run(const []);
      final withManual = run([
        log('check_in', DateTime(2026, 10, 5, 9)),
        log('check_out', DateTime(2026, 10, 5, 17)),
      ]);
      expect(withManual.attendedDays, without.attendedDays + 1);
      expect(withManual.absentDays, without.absentDays - 1);
      expect(withManual.totalWorkMinutes, 480);
    });
  });

  group('TAS-786: company zone (Dubai)', () {
    const nine = TimeOfDay(hour: 9, minute: 0);
    const five = TimeOfDay(hour: 17, minute: 0);
    String? v(DateTime now, DateTime day, {String? zone}) =>
        validateManualAttendance(
          day: day,
          checkIn: nine,
          checkOut: five,
          reason: 'x',
          now: now,
          zone: zone ?? CompanyClock.cairoZone,
        );
    test('17:00 has passed in Dubai at 18:00 Dubai (16:00 Cairo)', () {
      final now = DateTime.utc(2026, 12, 9, 14);
      expect(
        v(now, DateTime(2026, 12, 9), zone: CompanyClock.dubaiZone),
        isNull,
      );
      expect(v(now, DateTime(2026, 12, 9)), HrManualAttendanceTexts.future);
    });
    test('01:00 Dubai is already the next day there', () {
      final now = DateTime.utc(2026, 12, 8, 21); // 01:00 Dubai 9 Dec
      expect(
        CompanyClock.today(now, CompanyClock.dubaiZone),
        DateTime(2026, 12, 9),
      );
      expect(cairoToday(now), DateTime(2026, 12, 8));
    });
  });
}
