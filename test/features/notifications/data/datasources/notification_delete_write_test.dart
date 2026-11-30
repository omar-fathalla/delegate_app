import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-661: a delete no longer swallows errors, and a write that Firestore
/// queued offline counts as accepted (see [awaitAcceptedWrite]).
void main() {
  group('awaitAcceptedWrite', () {
    const grace = Duration(milliseconds: 50);

    test('server ack within the grace: completes', () async {
      await awaitAcceptedWrite(Future<void>.value(), grace: grace);
    });

    test('refusal within the grace: rethrows (permission-denied)', () async {
      final refused = Future<void>.error(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
      await expectLater(
        awaitAcceptedWrite(refused, grace: grace),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    });

    test('no answer (queued offline): counts as accepted', () async {
      final queued = Completer<void>();
      await awaitAcceptedWrite(queued.future, grace: grace);
      expect(queued.isCompleted, isFalse);
    });

    // An uncaught async error fails the test by itself, so completing the
    // queued write with an error after the grace is the whole check.
    test('a late refusal of a queued write is caught, not unhandled', () async {
      final queued = Completer<void>();
      await awaitAcceptedWrite(queued.future, grace: grace);
      queued.completeError(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
  });

  group('delete writes', () {
    late FakeFirebaseFirestore db;
    late NotificationRemoteDataSourceImpl ds;

    setUp(() {
      db = FakeFirebaseFirestore();
      ds = NotificationRemoteDataSourceImpl(
        firestore: db,
        currentAuthUid: () => 'auth-1',
      );
    });

    test('single delete writes deletedBy with my ids', () async {
      await ds.deleteNotificationForUser('n1', 'del-1');
      final data = (await db.collection('notifications').doc('n1').get())
          .data()!;
      expect((data['deletedBy'] as List).toSet(), {'del-1', 'auth-1'});
    });

    test('delete all covers more than one chunk', () async {
      final ids = List.generate(150, (i) => 'n$i');
      await ds.deleteAllNotificationsForUser(ids, 'del-1');
      for (final id in ['n0', 'n99', 'n100', 'n149']) {
        final data = (await db.collection('notifications').doc(id).get())
            .data()!;
        expect((data['deletedBy'] as List).toSet(), {'del-1', 'auth-1'});
      }
    });
  });
}
