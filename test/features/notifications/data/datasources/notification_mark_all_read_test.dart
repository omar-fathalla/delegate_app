// TAS-825: «تعليم الكل كمقروء» on fake Firestore. readBy is written on every
// id the user sees (own, shared, phone_), each doc on its own so a doc
// deleted meanwhile does not fail the rest; the doc-wide isRead flag only on
// the user's own notifications.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  late NotificationRemoteDataSourceImpl ds;

  Map<String, dynamic> notif(String delegateUid, {List<String>? readBy}) => {
    'delegateUid': delegateUid,
    'organizationId': 'org-1',
    'title': 'Fake',
    'body': 'b',
    'type': 'announcement',
    'isRead': false,
    'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
    'readBy': ?readBy,
  };

  Future<Map<String, dynamic>> data(String id) async =>
      (await db.collection('notifications').doc(id).get()).data()!;

  setUp(() async {
    db = FakeFirebaseFirestore();
    ds = NotificationRemoteDataSourceImpl(
      firestore: db,
      currentAuthUid: () => 'auth-1',
    );
    await db.collection('notifications').doc('own').set(notif('del-1'));
    await db
        .collection('notifications')
        .doc('shared')
        .set(notif('all', readBy: ['someone-else']));
    await db
        .collection('notifications')
        .doc('phone')
        .set(notif('phone_01000000000'));
  });

  test(
    'readBy on own, shared and phone_; isRead on the own one only',
    () async {
      final marked = await ds.markAllAsRead(
        'del-1',
        'org-1',
        notificationIds: ['own', 'shared', 'phone'],
      );

      expect(marked, {'own', 'shared', 'phone'});
      expect((await data('own'))['readBy'], ['auth-1']);
      expect((await data('own'))['isRead'], isTrue);
      expect((await data('shared'))['readBy'], ['someone-else', 'auth-1']);
      expect((await data('shared'))['isRead'], isFalse);
      expect((await data('phone'))['readBy'], ['auth-1']);
      expect((await data('phone'))['isRead'], isFalse);
    },
  );

  test('after it the list shows every one of them read', () async {
    await ds.markAllAsRead(
      'del-1',
      'org-1',
      notificationIds: ['own', 'shared', 'phone'],
    );
    final list = await ds.getNotifications(
      'del-1',
      'org-1',
      userRole: 'hr',
      phoneNumber: '01000000000',
    );
    expect(list, isNotEmpty);
    expect(list.where((n) => !n.isRead).map((n) => n.id), isEmpty);
  });

  test(
    'a doc deleted before the write is skipped, the rest are marked',
    () async {
      final marked = await ds.markAllAsRead(
        'del-1',
        'org-1',
        notificationIds: ['own', 'deleted-meanwhile', 'shared'],
      );

      expect(marked, {'own', 'shared'});
      expect((await data('shared'))['readBy'], contains('auth-1'));
      expect(
        (await db.collection('notifications').doc('deleted-meanwhile').get())
            .exists,
        isFalse,
      );
    },
  );

  test('no signed-in user: throws, nothing written', () async {
    final anon = NotificationRemoteDataSourceImpl(
      firestore: db,
      currentAuthUid: () => null,
    );
    await expectLater(
      anon.markAllAsRead('del-1', 'org-1', notificationIds: ['shared']),
      throwsA(isA<StateError>()),
    );
    expect((await data('shared'))['readBy'], ['someone-else']);
  });

  test(
    'a refused readBy write reaches the caller; isRead is not written',
    () async {
      final refusing = NotificationRemoteDataSourceImpl(
        firestore: _RefusingFirestore(db),
        currentAuthUid: () => 'auth-1',
      );
      await expectLater(
        refusing.markAllAsRead(
          'del-1',
          'org-1',
          notificationIds: ['own', 'shared'],
        ),
        throwsA(isA<FirebaseException>()),
      );
      expect((await data('own'))['isRead'], isFalse);
    },
  );

  test(
    'update and read both refused (the rules on a deleted doc): skipped',
    () async {
      final gone = NotificationRemoteDataSourceImpl(
        firestore: _RefusingFirestore(db, refuseReads: true),
        currentAuthUid: () => 'auth-1',
      );
      final marked = await gone.markAllAsRead(
        'del-1',
        'org-1',
        notificationIds: ['shared'],
      );
      expect(marked, isEmpty);
    },
  );

  test('isRead only on the own ids the user saw', () async {
    await db.collection('notifications').doc('own-new').set(notif('del-1'));
    await ds.markAllAsRead('del-1', 'org-1', notificationIds: ['own']);
    expect((await data('own'))['isRead'], isTrue);
    expect((await data('own-new'))['isRead'], isFalse);
    expect((await data('own-new'))['readBy'], isNull);
  });
}

/// Fake Firestore whose doc updates are refused (rules), reads still work.
class _RefusingFirestore extends Fake implements FirebaseFirestore {
  _RefusingFirestore(this._inner, {this.refuseReads = false});
  final FakeFirebaseFirestore _inner;
  final bool refuseReads;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _RefusingCollection(_inner.collection(path), refuseReads);

  @override
  WriteBatch batch() => _inner.batch();
}

class _RefusingCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _RefusingCollection(this._inner, this.refuseReads);
  final CollectionReference<Map<String, dynamic>> _inner;
  final bool refuseReads;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _RefusingDoc(_inner.doc(path), refuseReads);

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => _inner.where(
    field,
    isEqualTo: isEqualTo,
    isNotEqualTo: isNotEqualTo,
    isLessThan: isLessThan,
    isLessThanOrEqualTo: isLessThanOrEqualTo,
    isGreaterThan: isGreaterThan,
    isGreaterThanOrEqualTo: isGreaterThanOrEqualTo,
    arrayContains: arrayContains,
    arrayContainsAny: arrayContainsAny,
    whereIn: whereIn,
    whereNotIn: whereNotIn,
    isNull: isNull,
  );
}

class _RefusingDoc extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _RefusingDoc(this._inner, this.refuseReads);
  final DocumentReference<Map<String, dynamic>> _inner;
  final bool refuseReads;

  @override
  Future<void> update(Map<Object, Object?> data) async =>
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) {
    if (refuseReads) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    return _inner.get(options);
  }
}
