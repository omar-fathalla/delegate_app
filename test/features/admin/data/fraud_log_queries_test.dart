// TAS-1144: the fraud log reads one period; the total and a delegate's number
// of fraud days still cover the whole history.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/fraud_log_queries.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 27, 20);

  group('period', () {
    test('today: midnight to midnight', () {
      final p = FraudLogPeriod.today(now);
      expect(p.start, DateTime(2026, 12, 27));
      expect(p.next, DateTime(2026, 12, 28));
      expect(p.contains(DateTime(2026, 12, 27, 23, 59, 59, 999)), isTrue);
      expect(p.contains(DateTime(2026, 12, 28)), isFalse);
    });

    test('presets include today', () {
      expect(FraudLogPeriod.last7Days(now).start, DateTime(2026, 12, 21));
      expect(FraudLogPeriod.last7Days(now).days, 7);
      expect(FraudLogPeriod.last30Days(now).days, 30);
    });

    test('custom includes both ends, also over a clock change', () {
      final p = FraudLogPeriod.custom(
        DateTime(2026, 10, 15),
        DateTime(2026, 11, 14),
      );
      expect(p.days, fraudLogMaxDays);
      expect(p.lastDay, DateTime(2026, 11, 14));
    });
  });

  group('queries', () {
    late FakeFirebaseFirestore db;

    Future<void> log(String co, String uid, DateTime at, {String? type}) =>
        db.collection('security_audit_logs').add({
          'companyUID': co,
          'organizationUID': 'org-$co',
          'delegateUid': uid,
          'type': ?type,
          'timestamp': Timestamp.fromDate(at),
        });

    setUp(() async {
      db = FakeFirebaseFirestore();
      await log('co1', 'd1', DateTime(2026, 12, 27, 9));
      await log('co1', 'd1', DateTime(2026, 12, 27, 10));
      await log('co1', 'd1', DateTime(2026, 11, 2, 9));
      await log('co1', 'd1', DateTime(2026, 10, 3, 9));
      await log('co1', 'd2', DateTime(2026, 12, 26, 23, 59));
      await log('co2', 'd1', DateTime(2026, 12, 27, 9));
      await log('co2', 'd1', DateTime(2026, 9, 1));
      for (final type in staffActionAuditTypes) {
        await log('co1', 'd1', DateTime(2026, 8, 1), type: type);
      }
    });

    Future<int> read(FraudLogQueries q, FraudLogPeriod p) async =>
        (await q.inPeriod(p).get()).size;

    test('only the period is read, in the scope of the viewer', () async {
      final all = FraudLogQueries(db);
      final co1 = FraudLogQueries(db, companyUID: 'co1');
      final org2 = FraudLogQueries(db, organizationUID: 'org-co2');
      expect(await read(all, FraudLogPeriod.today(now)), 3);
      expect(await read(co1, FraudLogPeriod.today(now)), 2);
      expect(await read(co1, FraudLogPeriod.last7Days(now)), 3);
      expect(await read(org2, FraudLogPeriod.last30Days(now)), 1);
    });

    test('the total is every attempt, without staff actions', () async {
      expect(await FraudLogQueries(db).countAll(), 7);
      expect(await FraudLogQueries(db, companyUID: 'co1').countAll(), 5);
    });

    test('fraud days: whole history, own company, no staff actions', () async {
      final co1 = FraudLogQueries(db, companyUID: 'co1');
      expect(await co1.delegateFraudDays('d1'), 3);
      expect(await FraudLogQueries(db).delegateFraudDays('d1'), 4);
      expect(await co1.delegateFraudDays('nobody'), 0);
    });

    test('fraud days: another uid with the same phone, own scope', () async {
      for (final (co, uid, day) in [
        ('co1', 'd9', 1),
        ('co1', 'd9-other', 2),
        ('co1', 'd9-other', 1),
        ('co2', 'd9-other', 3),
      ]) {
        await db.collection('security_audit_logs').add({
          'companyUID': co,
          'delegateUid': uid,
          'delegatePhone': '01000000009',
          'timestamp': Timestamp.fromDate(DateTime(2026, 12, day)),
        });
      }
      final co1 = FraudLogQueries(db, companyUID: 'co1');
      expect(await co1.delegateFraudDays('d9'), 1);
      expect(await co1.delegateFraudDays('d9', phone: '01000000009'), 2);
    });
  });
}
