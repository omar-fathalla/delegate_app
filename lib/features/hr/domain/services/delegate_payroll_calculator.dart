import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/domain/entities/company_payroll_config.dart';
import 'package:delegate_app/features/hr/domain/leave_days.dart';
import 'package:delegate_app/features/hr/domain/payroll_penalty_policy.dart';
import 'package:delegate_app/features/hr/domain/services/payroll_day_rules.dart';
import 'package:delegate_app/features/hr/domain/weekly_day_off.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart';

/// TAS-366: one delegate's payroll for one month.
///
/// Moved as is from the HR payroll screen (`_DelegatePayrollItem`) so the HR
/// screen and the delegate's «مرتبي» screen show the same numbers. The
/// salary dialog on the HR screen still edits the salary fields in place.
class DelegatePayrollItem {
  final Delegate delegate;
  int attendedDays;
  int approvedLeaveDays;

  /// إجازات معتمدة غير مدفوعة (مرضية / طارئة / بدون أجر): تُخصم كالغياب
  int unpaidLeaveDays;
  int absentDays;
  int elapsedWorkingDays;
  int totalWorkMinutes;

  /// TAS-362: days with a forgotten session (no check-out) that count zero
  /// hours until HR sets the check-out. Shown, never used in the sums.
  int forgottenSessionDays;

  // إعدادات الراتب والوردية
  double baseSalary;
  double dailyShiftHours;
  double? customHourlyRate;
  PayrollCalculationMode calculationMode;
  int monthTargetWorkingDays;

  /// TAS-1116: the delegate's weekly day off.
  WeeklyDayOff weeklyDayOff;

  // الجزاءات
  double penaltiesDeductions;
  List<Map<String, dynamic>> appliedPenalties;

  DelegatePayrollItem({
    required this.delegate,
    this.attendedDays = 0,
    this.approvedLeaveDays = 0,
    this.unpaidLeaveDays = 0,
    this.absentDays = 0,
    this.elapsedWorkingDays = 0,
    this.totalWorkMinutes = 0,
    this.forgottenSessionDays = 0,
    this.baseSalary = 3500.0,
    this.dailyShiftHours = 9.0,
    this.customHourlyRate,
    this.calculationMode = PayrollCalculationMode.monthlyWithDeductions,
    this.monthTargetWorkingDays = 26,
    this.weeklyDayOff = WeeklyDayOff.friday,
    this.penaltiesDeductions = 0.0,
    List<Map<String, dynamic>>? appliedPenalties,
  }) : appliedPenalties = appliedPenalties ?? [];

  /// ساعات العمل الفعلية المنجزة
  double get actualWorkHours => totalWorkMinutes / 60.0;

  /// إجمالي الساعات المستهدفة للوردية في الشهر
  double get targetWorkHours => monthTargetWorkingDays * dailyShiftHours;

  /// أجر الساعة الفعلي المعتمد
  double get effectiveHourlyRate {
    if (customHourlyRate != null && customHourlyRate! > 0) {
      return customHourlyRate!;
    }
    if (targetWorkHours > 0) {
      return baseSalary / targetWorkHours;
    }
    return baseSalary / (26 * 9.0);
  }

  /// أجر اليوم الفعلي المعتمد
  double get effectiveDailyRate => effectiveHourlyRate * dailyShiftHours;

  /// استحقاق ساعات العمل الفعلية
  double get earnedWorkAmount => actualWorkHours * effectiveHourlyRate;

  /// إجمالي ساعات الإجازات المعتمدة
  double get leaveHours => approvedLeaveDays * dailyShiftHours;

  /// استحقاق الإجازات المعتمدة (مدفوعة الأجر)
  double get earnedLeaveAmount => approvedLeaveDays * effectiveDailyRate;

  /// عدد الأيام المستحقة للصرف (أيام الحضور الفعلي + الإجازات الرسمية المعتمدة)
  int get payableDays {
    final days = attendedDays + approvedLeaveDays;
    return days > elapsedWorkingDays ? elapsedWorkingDays : days;
  }

  /// ساعات النقص الناتجة عن أيام الغياب الفعلية
  double get shortfallHours => deductibleDays * dailyShiftHours;

  /// الأيام المخصومة = الغياب + الإجازات غير المدفوعة
  int get deductibleDays => absentDays + unpaidLeaveDays;

  /// قيمة استقطاع أيام الغياب الفعلية (عدد أيام الغياب × أجر اليوم المعتمد)
  double get absenceDeductionAmount {
    if (calculationMode == PayrollCalculationMode.hourlyRate) {
      // في نمط الساعات يتقاضى فقط ما أنجزه بالساعة ولا يوجد استقطاع غياب إضافي
      return 0.0;
    }
    final deduction = deductibleDays * effectiveDailyRate;
    return deduction > grossEarned ? grossEarned : deduction;
  }

  /// إجمالي الاستحقاق للفترة المنقضية قبل الخصومات (Gross)
  double get grossEarned {
    if (calculationMode == PayrollCalculationMode.hourlyRate) {
      return earnedWorkAmount + earnedLeaveAmount;
    }
    // في النمط الشهري: استحقاق الفترة المنقضية = أيام العمل المنقضية × أجر اليوم المعتمد
    final earned = elapsedWorkingDays * effectiveDailyRate;
    return earned > baseSalary ? baseSalary : earned;
  }

  /// إجمالي الخصومات (غياب + جزاءات)
  double get totalDeductions => absenceDeductionAmount + penaltiesDeductions;

  /// صافي المستحق الفعلي للصرف (Net Payout)
  /// = الأيام المستحقة الفعلية × أجر اليوم - الجزاءات (النمط الشهري)
  /// = استحقاق الساعات والإجازات - الجزاءات (نمط الساعات)
  double get netSalary {
    if (calculationMode == PayrollCalculationMode.hourlyRate) {
      final net = (grossEarned - penaltiesDeductions);
      return net > 0 ? net : 0.0;
    } else {
      final earnedDaysAmount = payableDays * effectiveDailyRate;
      final net = (earnedDaysAmount - penaltiesDeductions);
      return net > 0 ? net : 0.0;
    }
  }

  String formattedTotalHours(AppLocalizations l10n) {
    final h = totalWorkMinutes ~/ 60;
    final m = totalWorkMinutes % 60;
    return l10n.hrPayHoursMinutes(h, m);
  }
}

/// TAS-366: the single payroll calculation shared by the HR payroll screen
/// and the delegate's «مرتبي» screen. Pure: callers fetch the documents
/// (already scoped to the company) and pass them in.
abstract final class DelegatePayrollCalculator {
  /// Default company policy when `company_payroll_configs/{companyId}` is
  /// missing or unreadable (same values the HR screen always used).
  static CompanyPayrollConfig defaultConfig(String companyUID) =>
      CompanyPayrollConfig(
        companyUID: companyUID,
        calculationMode: PayrollCalculationMode.monthlyWithDeductions,
        defaultDailyShiftHours: 9.0,
        defaultMonthlyBaseSalary: 3500.0,
        defaultMonthlyWorkingDays: 26,
      );

  static DateTime monthStart(DateTime month) =>
      DateTime(month.year, month.month, 1, 0, 0, 0);

  static DateTime monthEnd(DateTime month) => DateTime(
    month.year,
    month.month + 1,
    1,
  ).subtract(const Duration(seconds: 1));

  /// Working days of [month] up to today without the weekly day off
  /// ([dayOff], Friday by default), capped by the company's monthly working
  /// days. A future month has none. [attendedDays] (local midnights, any
  /// month) is needed for a flexible day off only.
  static int elapsedWorkingDays({
    required DateTime month,
    required DateTime now,
    required CompanyPayrollConfig config,
    WeeklyDayOff dayOff = WeeklyDayOff.friday,
    Set<DateTime> attendedDays = const {},
  }) {
    final isCurrentMonth = month.year == now.year && month.month == now.month;
    final isFutureMonth = DateTime(
      month.year,
      month.month,
    ).isAfter(DateTime(now.year, now.month));
    if (isFutureMonth) return 0;
    final nextMonth = DateTime(month.year, month.month + 1, 1);
    final lastDayToEvaluate = isCurrentMonth
        ? now.day
        : nextMonth.subtract(const Duration(days: 1)).day;
    final days =
        lastDayToEvaluate -
        dayOff.daysOffInMonth(
          month,
          lastDay: lastDayToEvaluate,
          attendedDays: attendedDays,
        );
    return days > config.defaultMonthlyWorkingDays
        ? config.defaultMonthlyWorkingDays
        : days;
  }

  /// The date that decides which month a penalty is deducted in.
  ///
  /// TAS-365: a penalty upheld after a dispute carries `deductionMonth`
  /// ("YYYY-MM", the decision month) and is deducted in that month. Every
  /// other penalty uses `createdAt` (TAS-308). Both screens follow this.
  static DateTime? penaltyPayrollDate(Map<String, dynamic> penalty) {
    final dm = (penalty['deductionMonth'] ?? '').toString().trim();
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(dm);
    if (m != null) {
      return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), 1);
    }
    final ts = penalty['createdAt'];
    return ts is Timestamp ? ts.toDate() : null;
  }

  /// Penalties deducted in [month]: a deductible status
  /// ([isPayrollDeductiblePenaltyStatus]) and a date inside the month. A
  /// penalty with no date counts in every month (as the HR screen did).
  static List<Map<String, dynamic>> deductiblePenalties(
    Iterable<Map<String, dynamic>> penalties,
    DateTime month,
  ) {
    final start = monthStart(month);
    final end = monthEnd(month);
    final out = <Map<String, dynamic>>[];
    for (final p in penalties) {
      if (!isPayrollDeductiblePenaltyStatus(p['status'])) continue;
      final date = penaltyPayrollDate(p);
      if (date != null && (date.isBefore(start) || date.isAfter(end))) continue;
      out.add(p);
    }
    return out;
  }

  static Set<DateTime> _checkInDays(Iterable<Map<String, dynamic>> attendance) {
    final days = <DateTime>{};
    for (final log in attendance) {
      final ts = log['timestamp'];
      if (log['type'] != 'check_in' || ts is! Timestamp) continue;
      final t = ts.toDate();
      days.add(DateTime(t.year, t.month, t.day));
    }
    return days;
  }

  /// Computes one delegate's month.
  ///
  /// [wallet]: the delegate's `user_wallets` doc data, or `{}`. [attendance],
  /// [leaves], [penalties]: this delegate's docs (any month; filtered here).
  /// A flexible day off also reads the attendance of the whole week the month
  /// starts in, so [attendance] must reach six days before it (TAS-1116).
  /// Only `approved` leaves count. [zone]: the company's zone, for the leave
  /// dates; the device's when null.
  static DelegatePayrollItem compute({
    required Delegate delegate,
    required CompanyPayrollConfig config,
    required Map<String, dynamic> wallet,
    required Iterable<Map<String, dynamic>> attendance,
    required Iterable<Map<String, dynamic>> leaves,
    required Iterable<Map<String, dynamic>> penalties,
    required DateTime month,
    required DateTime now,
    String? zone,
  }) {
    final start = monthStart(month);
    final end = monthEnd(month);
    final dayOff = WeeklyDayOff.fromWallet(wallet);
    final elapsed = elapsedWorkingDays(
      month: month,
      now: now,
      config: config,
      dayOff: dayOff,
      attendedDays: dayOff.isFlexible ? _checkInDays(attendance) : const {},
    );

    final shiftHours =
        (wallet['dailyShiftHours'] as num?)?.toDouble() ??
        config.defaultDailyShiftHours;

    // Attendance grouped by day.
    final byDay = <String, List<Map<String, dynamic>>>{};
    final dayKey = DateFormat('yyyy-MM-dd');
    for (final log in attendance) {
      final ts = log['timestamp'];
      if (ts is! Timestamp) continue;
      final date = ts.toDate();
      if (date.isBefore(start) || date.isAfter(end)) continue;
      byDay.putIfAbsent(dayKey.format(date), () => []).add(log);
    }

    // TAS-574: sessions (check-in + its own check-out), grouped by check-in day.
    final ruleStart = MissingCheckOutRule.from;
    final sessionsByDay = <String, List<AttendanceSession>>{};
    if (ruleStart != null) {
      for (final s in pairAttendanceSessions(attendance)) {
        sessionsByDay
            .putIfAbsent(dayKey.format(s.checkInTime), () => [])
            .add(s);
      }
    }

    var attendedDays = 0;
    var totalMins = 0;
    var forgottenDays = 0;
    for (final entry in byDay.entries) {
      final logs = entry.value;
      final daySessions =
          sessionsByDay[entry.key] ?? const <AttendanceSession>[];
      if (ruleStart != null &&
          daySessions.isNotEmpty &&
          !daySessions.first.checkInTime.isBefore(ruleStart)) {
        // From the rule date: drop the forgotten sessions HR has not fixed,
        // then pay the old span (first check-in → last check-out) of the paid
        // ones only, capped by the shift. A day with one fixed and one
        // forgotten session no longer pays the forgotten one's time.
        attendedDays++;
        final paid = daySessions.where((s) => !s.isUnpaid(now)).toList();
        if (paid.length != daySessions.length) forgottenDays++;
        if (paid.isEmpty) continue;
        final inTime = paid.first.checkInTime;
        DateTime? outTime;
        for (final s in paid) {
          final t = s.checkOutTime;
          if (t != null && (outTime == null || t.isAfter(outTime))) outTime = t;
        }
        totalMins += PayrollDayRules.paidMinutesForDay(
          checkIn: inTime,
          checkOut: outTime,
          now: now,
          shiftHours: shiftHours,
        );
        continue;
      }
      DateTime? inTime;
      DateTime? outTime;
      // TAS-362: a forgotten session counts zero (from the rule date).
      final forgottenFlag = MissingCheckOutRule.flaggedIn(logs);
      final manuallyAdjusted = MissingCheckOutRule.adjustedIn(logs);
      for (final log in logs) {
        final type = log['type']?.toString();
        final ts = log['timestamp'];
        DateTime? t;
        if (ts is Timestamp) t = ts.toDate();
        if (type == 'check_in') {
          if (inTime == null || (t != null && t.isBefore(inTime))) inTime = t;
        } else if (type == 'check_out') {
          if (outTime == null || (t != null && t.isAfter(outTime))) outTime = t;
        }
      }
      if (inTime == null) continue;
      attendedDays++;
      // الأقل من (الفعلي، الوردية المحددة)، بدون أوفر تايم
      totalMins += PayrollDayRules.paidMinutesForDay(
        checkIn: inTime,
        checkOut: outTime,
        now: now,
        shiftHours: shiftHours,
        forgottenFlag: forgottenFlag,
        manuallyAdjusted: manuallyAdjusted,
      );
      if (MissingCheckOutRule.isUnpaid(
        checkIn: inTime,
        checkOut: outTime,
        flagged: forgottenFlag,
        manuallyAdjusted: manuallyAdjusted,
        now: now,
      )) {
        forgottenDays++;
      }
    }

    // Leaves: annual is paid within the yearly balance; sick / emergency /
    // unpaid are unpaid; late / early leave and hourly requests do not count.
    // TAS-1114: only the days of this month that have come, as [elapsed] does.
    var unpaidThisMonth = 0;
    var annualThisMonth = 0;
    var annualEarlierThisYear = 0;
    final yearStart = DateTime(start.year);
    final dayBeforeMonth = DateTime(start.year, start.month, 0);
    final lastDay = LeaveDays.lastElapsedDay(month, now);
    for (final leave in leaves) {
      if (leave['status'] != 'approved') continue;
      final category = PayrollDayRules.categorize(leave);
      if (category == PayrollLeaveCategory.notALeaveDay) continue;
      final days = LeaveDays.between(leave, start, lastDay, zone: zone);
      if (category == PayrollLeaveCategory.annual) {
        annualThisMonth += days;
        annualEarlierThisYear += LeaveDays.between(
          leave,
          yearStart,
          dayBeforeMonth,
          zone: zone,
        );
      } else {
        unpaidThisMonth += days;
      }
    }

    final paidAnnualDays = PayrollDayRules.paidAnnualLeaveDays(
      annualLeaveEnabled: delegate.isAnnualLeaveEnabled,
      annualQuota: delegate.annualLeaveQuota,
      usedEarlierThisYear: annualEarlierThisYear,
      requestedThisMonth: annualThisMonth,
    ).clamp(0, elapsed);
    final unpaidLeaveDays = unpaidThisMonth.clamp(
      0,
      (elapsed - attendedDays - paidAnnualDays).clamp(0, elapsed),
    );
    final absent = (elapsed - attendedDays - paidAnnualDays - unpaidLeaveDays)
        .clamp(0, elapsed);

    // Salary: wallet override first (monthlyAllocation, then baseSalary),
    // then the company default.
    final alloc = (wallet['monthlyAllocation'] as num?)?.toDouble() ?? 0.0;
    final base = (wallet['baseSalary'] as num?)?.toDouble() ?? 0.0;
    final baseSalary = alloc > 0
        ? alloc
        : (base > 0 ? base : config.defaultMonthlyBaseSalary);
    final customRate = (wallet['customHourlyRate'] as num?)?.toDouble();
    final modeCode = wallet['payrollCalculationMode']?.toString();
    final mode = modeCode != null
        ? PayrollCalculationModeExt.fromCode(modeCode)
        : config.calculationMode;

    final applied = deductiblePenalties(penalties, month);
    var totalPenalties = 0.0;
    for (final p in applied) {
      totalPenalties += (p['fineAmount'] as num?)?.toDouble() ?? 0.0;
    }

    return DelegatePayrollItem(
      delegate: delegate,
      attendedDays: attendedDays,
      approvedLeaveDays: paidAnnualDays,
      unpaidLeaveDays: unpaidLeaveDays,
      absentDays: absent,
      elapsedWorkingDays: elapsed,
      totalWorkMinutes: totalMins,
      forgottenSessionDays: forgottenDays,
      baseSalary: baseSalary,
      dailyShiftHours: shiftHours,
      customHourlyRate: customRate,
      calculationMode: mode,
      monthTargetWorkingDays: config.defaultMonthlyWorkingDays,
      weeklyDayOff: dayOff,
      penaltiesDeductions: totalPenalties,
      appliedPenalties: applied,
    );
  }
}
