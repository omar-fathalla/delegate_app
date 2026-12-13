// TAS-803: the HR attendance tab reads one day of security_audit_logs.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/hr/data/hr_day_audit_logs.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const _co = 'seed-fake-tas803-co';
const _coB = 'seed-fake-tas803-co-b';
const _org = 'seed-fake-tas852-org';
const _orgB = 'seed-fake-tas852-org-b';

Map<String, dynamic> _log(
  String delegate,
  DateTime at, {
  String co = _co,
  String org = _org,
}) => {
  'companyUID': co,
  'organizationUID': org,
  'delegateUid': delegate,
  'type': 'fake_gps',
  'status': 'pending_review',
  'timestamp': Timestamp.fromDate(at),
};

void main() {
  final day = DateTime(2026, 12, 9);

  group('groupHrDayAuditLogs', () {
    test(
      'keeps [start of day, next day): 23:59:59.500 stays, midnight moves',
      () {
        final out = groupHrDayAuditLogs([
          _log('d1', DateTime(2026, 12, 8, 23, 59, 59, 500)),
          _log('d1', DateTime(2026, 12, 9)),
          _log('d1', DateTime(2026, 12, 9, 23, 59, 59, 500)),
          _log('d1', DateTime(2026, 12, 10)),
          _log('d2', DateTime(2026, 12, 2, 10)),
        ], day);

        expect(out.keys, ['d1']);
        expect(out['d1']!.map((l) => l.at), [
          DateTime(2026, 12, 9),
          DateTime(2026, 12, 9, 23, 59, 59, 500),
        ]);
      },
    );

    test('falls back to realTimestamp / createdAt, legacy pending_review '
        'with no time still counts, no delegate is skipped', () {
      final out = groupHrDayAuditLogs([
        {'delegateUid': 'd1', 'realTimestamp': '2026-12-09T08:00:00'},
        {'delegateUid': 'd2', 'createdAt': '2026-12-09T09:00:00'},
        {'delegateUid': 'd3', 'status': 'pending_review'},
        {'delegateUid': 'd4', 'status': 'blocked'},
        {'status': 'pending_review'},
      ], day);

      expect(out.keys.toSet(), {'d1', 'd2', 'd3'});
      expect(out['d3']!.single.at, isNull);
    });
  });

  group('loadHrDayAuditLogsWith', () {
    test('uses the day query only when it works', () async {
      var companyReads = 0;
      var fallbacks = 0;
      final out = await loadHrDayAuditLogsWith(
        day: day,
        readDay: () async => [_log('d1', DateTime(2026, 12, 9, 10))],
        readCompany: () async {
          companyReads++;
          return [];
        },
        onFallback: (_, _) => fallbacks++,
      );
      expect(out['d1'], hasLength(1));
      expect(companyReads, 0);
      expect(fallbacks, 0);
    });

    test('failed-precondition (index not ready) falls back to the company '
        'read, reports it, and gives the same day result', () async {
      final company = [
        _log('d1', DateTime(2026, 12, 2, 10)), // a week ago: not today
        _log('d1', DateTime(2026, 12, 9, 10)),
        _log('d2', DateTime(2026, 12, 9, 23, 59, 59, 500)),
      ];
      final reported = <Object>[];
      final out = await loadHrDayAuditLogsWith(
        day: day,
        readDay: () async => throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'failed-precondition',
          message: 'The query requires an index.',
        ),
        readCompany: () async => company,
        onFallback: (e, _) => reported.add(e),
      );

      expect(reported, hasLength(1));
      expect(
        (reported.single as FirebaseException).code,
        'failed-precondition',
      );
      final direct = groupHrDayAuditLogs(company, day);
      expect(out.keys.toSet(), direct.keys.toSet());
      expect(out['d1']!.map((l) => l.at), [DateTime(2026, 12, 9, 10)]);
      expect(out['d2'], hasLength(1));
    });
  });

  test('loadHrDayAuditLogs reads only the company and the day', () async {
    final db = FakeFirebaseFirestore();
    final logs = db.collection('security_audit_logs');
    await logs.add(_log('d1', DateTime(2026, 12, 2, 10))); // old fake GPS
    await logs.add(_log('d1', DateTime(2026, 12, 9, 10)));
    await logs.add(_log('d2', DateTime(2026, 12, 9, 23, 59, 59, 500)));
    await logs.add(_log('d3', DateTime(2026, 12, 10)));
    await logs.add(_log('dB', DateTime(2026, 12, 9, 11), co: _coB));

    final out = await loadHrDayAuditLogs(
      firestore: db,
      scopeField: 'companyUID',
      scopeValue: _co,
      day: DateTime(2026, 12, 9, 15, 30),
    );

    expect(out.keys.toSet(), {'d1', 'd2'});
    expect(out['d1']!.single.at, DateTime(2026, 12, 9, 10));
  });

  test('TAS-852: a chain admin reads by organizationUID, every company of the '
      'chain and no other chain', () async {
    final db = FakeFirebaseFirestore();
    final logs = db.collection('security_audit_logs');
    await logs.add(_log('d1', DateTime(2026, 12, 9, 10)));
    await logs.add(_log('d2', DateTime(2026, 12, 9, 11), co: _coB));
    await logs.add(_log('d3', DateTime(2026, 12, 8, 11)));
    await logs.add(_log('dX', DateTime(2026, 12, 9, 12), org: _orgB));

    final out = await loadHrDayAuditLogs(
      firestore: db,
      scopeField: 'organizationUID',
      scopeValue: _org,
      day: DateTime(2026, 12, 9, 15, 30),
    );

    expect(out.keys.toSet(), {'d1', 'd2'});
  });

  test('TAS-852: an empty scope id is never sent', () {
    final db = FakeFirebaseFirestore();
    expect(
      () => loadHrDayAuditLogs(
        firestore: db,
        scopeField: 'organizationUID',
        scopeValue: ' ',
        day: DateTime(2026, 12, 9),
      ),
      throwsArgumentError,
    );
  });
}
