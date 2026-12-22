// TAS-1114: a leave counts only the days it covers up to today.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/features/hr/domain/leave_days.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _leave(
  DateTime? start, {
  DateTime? end,
  int? days,
  String status = 'approved',
  bool isHourly = false,
}) => {
  'status': status,
  'isHourly': isHourly,
  if (start != null) 'startDate': Timestamp.fromDate(start),
  if (end != null) 'endDate': Timestamp.fromDate(end),
  'daysCount': ?days,
};

void main() {
  setUpAll(CairoClock.ensureInitialized);

  final december = DateTime(2026, 12);
  final now = DateTime(2026, 12, 22, 10);

  int inMonth(Map<String, dynamic> leave, {DateTime? month}) =>
      LeaveDays.approvedInMonth([leave], month: month ?? december, now: now);

  test('a leave that has not started counts zero', () {
    final l = _leave(DateTime(2026, 12, 27), end: DateTime(2026, 12, 29));
    expect(inMonth(l), 0);
  });

  test('a running leave counts its days up to today, today included', () {
    final l = _leave(DateTime(2026, 12, 20), end: DateTime(2026, 12, 25));
    expect(inMonth(l), 3);
  });

  test('a finished leave counts in full, times of day ignored', () {
    final l = _leave(
      DateTime(2026, 12, 7, 23, 30),
      end: DateTime(2026, 12, 9, 1),
    );
    expect(inMonth(l), 3);
  });

  test('a leave across two months gives each month its own days', () {
    final l = _leave(DateTime(2026, 11, 29), end: DateTime(2026, 12, 3));
    expect(inMonth(l, month: DateTime(2026, 11)), 2);
    expect(inMonth(l), 3);
  });

  test('no usable endDate: daysCount decides', () {
    expect(inMonth(_leave(DateTime(2026, 12, 7), days: 2)), 2);
    expect(inMonth(_leave(DateTime(2026, 12, 21), days: 5)), 2);
    expect(
      inMonth(
        _leave(DateTime(2026, 12, 7), end: DateTime(2026, 12, 1), days: 2),
      ),
      2,
    );
    expect(inMonth(_leave(DateTime(2026, 12, 7))), 1);
    expect(inMonth(_leave(DateTime(2026, 12, 7), days: 0)), 0);
  });

  test('no start date, pending and hourly requests count zero', () {
    expect(inMonth(_leave(null, days: 3)), 0);
    expect(inMonth(_leave(DateTime(2026, 12, 7), status: 'pending')), 0);
    expect(inMonth(_leave(DateTime(2026, 12, 7), isHourly: true)), 0);
  });

  test('a future month has no elapsed days', () {
    final l = _leave(DateTime(2027, 1, 1), end: DateTime(2027, 1, 5));
    expect(inMonth(l, month: DateTime(2027, 1)), 0);
  });

  test('the zone comes from the config only when it names one', () {
    expect(LeaveDays.zoneOf(null), isNull);
    expect(LeaveDays.zoneOf({'defaultMonthlyWorkingDays': 26}), isNull);
    expect(LeaveDays.zoneOf({'currency': 'AED'}), 'Asia/Dubai');
    expect(LeaveDays.zoneOf({'currency': 'EGP'}), 'Africa/Cairo');
    expect(LeaveDays.zoneOf({'timeZone': 'Asia/Dubai'}), 'Asia/Dubai');
  });

  test('dates are read in the company zone when it is given', () {
    // Dubai midnight of 8 December is still the 7th in Cairo.
    final l = _leave(DateTime.utc(2026, 12, 7, 20));
    expect(
      LeaveDays.range(l, zone: 'Asia/Dubai')!.first,
      DateTime(2026, 12, 8),
    );
    expect(
      LeaveDays.range(l, zone: 'Africa/Cairo')!.first,
      DateTime(2026, 12, 7),
    );
  });
}
