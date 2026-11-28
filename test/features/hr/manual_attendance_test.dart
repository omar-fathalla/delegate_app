// TAS-395: HR manual attendance (form rules, the «يدوي» label, payroll).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/domain/entities/company_payroll_config.dart';
import 'package:delegate_app/features/hr/domain/services/delegate_payroll_calculator.dart';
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

final _now = DateTime(2026, 11, 28, 14);

void main() {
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
        checkIn: DateTime(2026, 11, 27, 9),
        checkOut: DateTime(2026, 11, 27, 17),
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
      expect(
        data['checkOutMs'],
        DateTime(2026, 11, 27, 17).millisecondsSinceEpoch,
      );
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
                child: AttendanceManualLabel(reason: 'جهاز جديد بانتظار الموافقة'),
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
}
