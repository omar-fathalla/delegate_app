// TAS-1125: a supervisor's company has thousands of attendance alerts and the
// list reads 30 of them. Without an order Firestore returned any 30 (by doc
// id), so today's alerts were missing. The read is newest first now.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirestore extends Mock implements FirebaseFirestore {}

// ignore: subtype_of_sealed_class
class _MockCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _MockQuery extends Mock implements Query<Map<String, dynamic>> {}

class _MockSnapshot extends Mock
    implements QuerySnapshot<Map<String, dynamic>> {}

void main() {
  /// [count] docs, one an hour. The newest has the last doc id, so an
  /// unordered read (doc id order) returns the oldest ones.
  Future<void> seed(
    FakeFirebaseFirestore db,
    String prefix,
    int count,
    Map<String, dynamic> data,
  ) async {
    for (var i = 0; i < count; i++) {
      await db
          .collection('notifications')
          .doc('$prefix${i.toString().padLeft(3, '0')}')
          .set({
            'title': 't',
            'body': 'b',
            'isRead': false,
            ...data,
            'createdAt': Timestamp.fromDate(
              DateTime(2026, 12, 1).add(Duration(hours: i)),
            ),
          });
    }
  }

  Future<List<String>> ids(
    FakeFirebaseFirestore db,
    String uid,
    String role,
  ) async => [
    for (final n in await NotificationRemoteDataSourceImpl(
      firestore: db,
      currentAuthUid: () => uid,
    ).getNotifications(uid, 'org1', userRole: role))
      n.id,
  ];

  test('company supervisor: the newest company alerts, not any 30', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc('s1').set({
      'role': 'admin',
      'companyUID': 'co1',
    });
    await seed(db, 'sup', 80, {
      'delegateUid': 'supervisor_co1',
      'companyId': 'co1',
      'type': 'attendance_check_in',
    });
    await seed(db, 'com', 80, {
      'delegateUid': 'company_co1',
      'companyId': 'co1',
      'type': 'attendance_check_out',
    });
    // TAS-1136: a copy of the supervisor_co1 alerts, not read.
    await seed(db, 'all', 5, {
      'delegateUid': 'all_company_supervisors',
      'companyId': 'co1',
      'type': 'penalty',
    });
    final got = await ids(db, 's1', 'admin');
    expect(got.where((i) => i.startsWith('sup')), hasLength(30));
    expect(got.where((i) => i.startsWith('com')), hasLength(30));
    expect(got.where((i) => i.startsWith('all')), isEmpty);
    expect(got, containsAll(['sup079', 'sup050', 'com079', 'com050']));
    expect(got, isNot(contains('sup049')));
    expect(got, isNot(contains('com049')));
  });

  test('more than 100: the newest 100 shown, nothing is deleted', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc('s1').set({
      'role': 'admin',
      'companyUID': 'co1',
    });
    for (final (prefix, target) in [
      ('own', 's1'),
      ('sup', 'supervisor_co1'),
      ('com', 'company_co1'),
    ]) {
      await seed(db, prefix, 60, {
        'delegateUid': target,
        'companyId': 'co1',
        'type': 'general',
      });
    }
    expect(await ids(db, 's1', 'admin'), hasLength(100));
    await pumpEventQueue();
    final docs = (await db.collection('notifications').get()).docs;
    expect(docs.where((d) => d.data().containsKey('deletedBy')), isEmpty);
  });

  for (final role in ['delegate', 'organization-admin', 'marketing', 'admin']) {
    test('$role: the newest 50 of their own notifications', () async {
      final db = FakeFirebaseFirestore();
      await seed(db, 'own', 70, {
        'delegateUid': 'u1',
        'organizationId': 'org1',
        'type': 'general',
      });
      final got = await ids(db, 'u1', role);
      expect(got, hasLength(50));
      expect(got.first, 'own069');
      expect(got.last, 'own020');
    });
  }

  group('index not deployed', () {
    late _MockCollection col;
    late _MockQuery ordered;
    late _MockQuery plain;
    late NotificationRemoteDataSourceImpl ds;

    setUp(() {
      final db = _MockFirestore();
      col = _MockCollection();
      ordered = _MockQuery();
      plain = _MockQuery();
      final empty = _MockSnapshot();
      when(() => empty.docs).thenReturn([]);
      when(() => db.collection('notifications')).thenReturn(col);
      when(
        () => col.where(any(), isEqualTo: any(named: 'isEqualTo')),
      ).thenReturn(plain);
      when(
        () => plain.where(any(), isEqualTo: any(named: 'isEqualTo')),
      ).thenReturn(plain);
      when(
        () => plain.orderBy('createdAt', descending: true),
      ).thenReturn(ordered);
      when(() => ordered.limit(any())).thenReturn(ordered);
      when(() => plain.limit(any())).thenReturn(plain);
      when(() => plain.get()).thenAnswer((_) async => empty);
      ds = NotificationRemoteDataSourceImpl(
        firestore: db,
        currentAuthUid: () => 'd1',
      );
    });

    void failWith(String code) => when(() => ordered.get()).thenAnswer(
      (_) async => throw FirebaseException(plugin: 'firestore', code: code),
    );

    test('missing index: falls back to the unordered read', () async {
      failWith('failed-precondition');
      await ds.getNotifications('d1', 'org1', userRole: 'delegate');
      verify(() => plain.limit(50)).called(1);
    });

    test('a refusal is not read a second time', () async {
      failWith('permission-denied');
      await ds.getNotifications('d1', 'org1', userRole: 'delegate');
      verifyNever(() => plain.limit(50));
    });
  });
}
