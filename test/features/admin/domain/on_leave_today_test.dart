import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:delegate_app/features/admin/domain/on_leave_today.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-739: an approved full-day leave today is not an absence.
void main() {
  setUpAll(CairoClock.ensureInitialized);
  final today = DateTime(2026, 12, 7, 10, 30);

  Map<String, dynamic> leave({
    String uid = 'd1',
    String status = 'approved',
    bool hourly = false,
    DateTime? start,
    DateTime? end,
    String companyUID = 'co1',
    String organizationUID = 'org1',
  }) => {
    'delegateUid': uid,
    'status': status,
    'isHourly': hourly,
    'type': 'annual',
    'startDate': Timestamp.fromDate(start ?? DateTime(2026, 12, 7)),
    'endDate': Timestamp.fromDate(end ?? DateTime(2026, 12, 7)),
    'companyUID': companyUID,
    'organizationUID': organizationUID,
  };

  group('delegatesOnFullDayLeave', () {
    test('approved full-day leave covering today counts', () {
      expect(delegatesOnFullDayLeave([leave()], today), {'d1'});
    });

    test('a range that covers today counts, first and last day included', () {
      expect(
        delegatesOnFullDayLeave([
          leave(
            uid: 'a',
            start: DateTime(2026, 12, 5),
            end: DateTime(2026, 12, 9),
          ),
          leave(
            uid: 'b',
            start: DateTime(2026, 12, 7, 9),
            end: DateTime(2026, 12, 8),
          ),
          leave(
            uid: 'c',
            start: DateTime(2026, 12, 6),
            end: DateTime(2026, 12, 7, 0, 1),
          ),
        ], today),
        {'a', 'b', 'c'},
      );
    });

    test('pending, rejected, hourly and other days do not count', () {
      expect(
        delegatesOnFullDayLeave([
          leave(uid: 'p', status: 'pending'),
          leave(uid: 'r', status: 'rejected'),
          leave(uid: 'h', hourly: true),
          leave(
            uid: 'y',
            start: DateTime(2026, 12, 6),
            end: DateTime(2026, 12, 6),
          ),
          leave(
            uid: 't',
            start: DateTime(2026, 12, 8),
            end: DateTime(2026, 12, 10),
          ),
          {...leave(uid: ''), 'delegateUid': ''},
        ], today),
        isEmpty,
      );
    });

    test('reads the legacy delegateUID field', () {
      final legacy = leave()..remove('delegateUid');
      legacy['delegateUID'] = 'd9';
      expect(delegatesOnFullDayLeave([legacy], today), {'d9'});
    });
  });

  group('absentExcludingLeave', () {
    final uids = [for (var i = 1; i <= 12; i++) 'd$i'];

    test('Serco demo: 12 delegates, 10 in, 1 on leave -> 1 absent', () {
      final r = absentExcludingLeave(
        totalDelegates: 12,
        delegateUids: uids,
        checkedInIds: uids.take(10).toSet(),
        onLeaveIds: {'d12'},
      );
      expect(r.absent, 1);
      expect(r.onLeave, 1);
    });

    test('no leave keeps the old total - checkedIn', () {
      final r = absentExcludingLeave(
        totalDelegates: 12,
        delegateUids: uids,
        checkedInIds: uids.take(10).toSet(),
        onLeaveIds: const {},
      );
      expect(r.absent, 2);
      expect(r.onLeave, 0);
    });

    test('never below zero', () {
      final r = absentExcludingLeave(
        totalDelegates: 2,
        delegateUids: const ['d1', 'd2'],
        checkedInIds: const {'d1', 'x', 'y'},
        onLeaveIds: const {'d2'},
      );
      expect(r.absent, 0);
      expect(r.onLeave, 1);
    });
  });

  group('loadTodayOnLeaveDelegateIds', () {
    late FakeFirebaseFirestore db;

    setUp(() async {
      db = FakeFirebaseFirestore();
      await db.collection('leave_requests').doc('l1').set(leave(uid: 'd1'));
      await db
          .collection('leave_requests')
          .doc('l2')
          .set(leave(uid: 'd2', companyUID: 'co2'));
      await db
          .collection('leave_requests')
          .doc('l3')
          .set(leave(uid: 'd3', organizationUID: 'org2'));
      await db
          .collection('leave_requests')
          .doc('l4')
          .set(leave(uid: 'd4', status: 'pending'));
    });

    test('company scope (company supervisor)', () async {
      expect(
        await loadTodayOnLeaveDelegateIds(
          db,
          organizationUID: '',
          companyUID: 'co1',
          now: today,
        ),
        {'d1', 'd3'},
      );
    });

    test('chain + company scope (org admin of a company)', () async {
      expect(
        await loadTodayOnLeaveDelegateIds(
          db,
          organizationUID: 'org1',
          companyUID: 'co1',
          now: today,
        ),
        {'d1'},
      );
    });

    test('chain scope', () async {
      expect(
        await loadTodayOnLeaveDelegateIds(
          db,
          organizationUID: 'org1',
          companyUID: '',
          now: today,
        ),
        {'d1', 'd2'},
      );
    });

    test('no scope reads nothing', () async {
      expect(
        await loadTodayOnLeaveDelegateIds(
          db,
          organizationUID: '',
          companyUID: '',
          now: today,
        ),
        isEmpty,
      );
    });
  });

  group('TAS-739 follow-up: leave days in the company zone', () {
    // Dubai midnight of 9 Dec = 8 Dec 20:00 UTC = 8 Dec 22:00 Cairo.
    final dubaiMidnight9 = DateTime.utc(2026, 12, 8, 20);
    final nowUtc = DateTime.utc(2026, 12, 9, 5, 7); // 07:07 Cairo, 09:07 Dubai
    Map<String, dynamic> dubaiLeave() => {
      'delegateUid': 'priya',
      'status': 'approved',
      'isHourly': false,
      'type': 'annual',
      'startDate': Timestamp.fromDate(dubaiMidnight9),
      'endDate': Timestamp.fromDate(dubaiMidnight9),
      'companyUID': 'serco',
      'organizationUID': 't2',
    };

    test('a Dubai one-day leave is today in Asia/Dubai', () {
      expect(
        delegatesOnFullDayLeave([dubaiLeave()], nowUtc, zone: 'Asia/Dubai'),
        {'priya'},
      );
    });

    test('the same leave read in Cairo is yesterday (the bug)', () {
      expect(
        delegatesOnFullDayLeave([dubaiLeave()], nowUtc, zone: 'Africa/Cairo'),
        isEmpty,
      );
    });

    test('loader reads the AED company as Dubai', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('leave_requests').doc('l1').set(dubaiLeave());
      await fs.collection('company_payroll_configs').doc('serco').set({
        'currency': 'AED',
      });
      final ids = await loadTodayOnLeaveDelegateIds(
        fs,
        organizationUID: '',
        companyUID: 'serco',
        now: nowUtc,
      );
      expect(ids, {'priya'});
    });

    test('loader without a payroll config stays on Cairo', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('leave_requests').doc('l1').set(dubaiLeave());
      final ids = await loadTodayOnLeaveDelegateIds(
        fs,
        organizationUID: '',
        companyUID: 'serco',
        now: nowUtc,
      );
      expect(ids, isEmpty);
    });
  });
}
