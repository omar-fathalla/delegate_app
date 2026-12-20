import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-585: the admin home counted a delegate who checked in last night and
/// is still working as absent after midnight. Fake data only.
void main() {
  late FakeFirebaseFirestore db;
  final yesterday8pm = DateTime(2026, 12, 13, 20);

  Future<void> log(
    String id,
    String delegate,
    String type,
    DateTime at, {
    String company = 'seed-fake-co',
    String? relatedTo,
  }) => db.collection('attendance_logs').doc(id).set({
    'delegateId': delegate,
    'companyId': company,
    'organizationId': 'seed-fake-org',
    'type': type,
    'timestamp': Timestamp.fromDate(at),
    'relatedCheckInId': ?relatedTo,
  });

  AdminRemoteDataSourceImpl ds(DateTime now) =>
      AdminRemoteDataSourceImpl(firestore: db, now: () => now);

  setUp(() {
    db = FakeFirebaseFirestore();
    MissingCheckOutRule.debugSet(DateTime(2026, 11, 1));
  });
  tearDown(MissingCheckOutRule.debugReset);

  test(
    'check-in last night still running counts as checked in at 02:00',
    () async {
      await log('in-1', 'seed-fake-d1', 'check_in', yesterday8pm);
      final ids = await ds(
        DateTime(2026, 12, 14, 2),
      ).getTodayCheckedInDelegateIds('', 'seed-fake-co');
      expect(ids, {'seed-fake-d1'});
    },
  );

  test('last night closed at 01:00 (by id) + 09:00 today: checked in, '
      'yesterday-only delegate is not', () async {
    // d2: the raw logs carry no _id; the doc id pairs the 01:00 check-out.
    await log('in-2a', 'seed-fake-d2', 'check_in', yesterday8pm);
    await log(
      'out-2a',
      'seed-fake-d2',
      'check_out',
      DateTime(2026, 12, 14, 1),
      relatedTo: 'in-2a',
    );
    await log('in-2b', 'seed-fake-d2', 'check_in', DateTime(2026, 12, 14, 9));
    // d3: last night's session closed at 01:00, nothing today.
    await log('in-3', 'seed-fake-d3', 'check_in', yesterday8pm);
    await log(
      'out-3',
      'seed-fake-d3',
      'check_out',
      DateTime(2026, 12, 14, 1),
      relatedTo: 'in-3',
    );
    // Another company's delegate never counts.
    await log(
      'in-x',
      'seed-fake-dx',
      'check_in',
      DateTime(2026, 12, 14, 9),
      company: 'seed-fake-other',
    );
    final ids = await ds(
      DateTime(2026, 12, 14, 10),
    ).getTodayCheckedInDelegateIds('', 'seed-fake-co');
    expect(ids, {'seed-fake-d2'});
  });

  test(
    'rule off: a check-in from last night is not running after midnight',
    () async {
      MissingCheckOutRule.debugSet(null);
      await log('in-1', 'seed-fake-d1', 'check_in', yesterday8pm);
      final ids = await ds(
        DateTime(2026, 12, 14, 2),
      ).getTodayCheckedInDelegateIds('', 'seed-fake-co');
      expect(ids, isEmpty);
    },
  );

  test('a session over 11.5 h is no longer running', () async {
    await log('in-1', 'seed-fake-d1', 'check_in', yesterday8pm);
    final ids = await ds(
      DateTime(2026, 12, 14, 8),
    ).getTodayCheckedInDelegateIds('', 'seed-fake-co');
    expect(ids, isEmpty);
  });

  test('the admin home sheet uses the same day rule as the card', () {
    // The sheet reads FirebaseFirestore.instance directly; this guards that
    // it keeps reading from yesterday, the doc ids and logsForDay.
    final src = File(
      'lib/features/admin/presentation/pages/admin_home_screen.dart',
    ).readAsStringSync();
    expect(src, contains('MissingCheckOutRule.ensureLoaded(firestore)'));
    expect(src, contains('Timestamp.fromDate(readFrom)'));
    expect(src, contains('kAttendanceDocIdKey: doc.id'));
    expect(src, contains('logsForDay(e.value, startOfDay, now)'));
    // Whitespace-insensitive: dart format may break the call over lines.
    expect(src, matches(RegExp(r'l10n\.hrAttFromYesterday\(\s*Bidi\.ltr\(')));
  });

  test('attendance_logs has the (scope, timestamp) indexes', () {
    final json = File('firestore.indexes.json').readAsStringSync();
    for (final field in ['companyId', 'organizationId']) {
      expect(
        RegExp(
          '"attendance_logs",\\s*"queryScope": "COLLECTION",\\s*"fields": '
          '\\[\\s*\\{\\s*"fieldPath": "$field",\\s*"order": "ASCENDING"\\s*\\},'
          '\\s*\\{\\s*"fieldPath": "timestamp",\\s*"order": "ASCENDING"\\s*\\}'
          '\\s*\\]',
        ).hasMatch(json),
        isTrue,
        reason: field,
      );
    }
  });
}
