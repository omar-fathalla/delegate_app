// TAS-1145: a delegate request wrote its alert on two or three role keys and
// the super admin reads all of them, so each request showed two or more times.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:delegate_app/features/notifications/data/models/notification_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

final _at = DateTime(2026, 12, 27, 18);

void main() {
  late FakeFirebaseFirestore db;
  late NotificationRemoteDataSourceImpl ds;

  setUp(() {
    db = FakeFirebaseFirestore();
    ds = NotificationRemoteDataSourceImpl(
      firestore: db,
      currentAuthUid: () => 'boss',
    );
  });

  Future<void> alert(
    String id,
    String target, {
    String? requestId = 'r1',
    String type = 'delegate_delete_request',
    Duration after = Duration.zero,
    Map<String, dynamic> extra = const {},
  }) => db.collection('notifications').doc(id).set({
    'delegateUid': target,
    'title': 'طلب حذف مندوب جديد',
    'body': 'body',
    'type': type,
    'requestId': ?requestId,
    'isRead': false,
    'createdAt': Timestamp.fromDate(_at.add(after)),
    ...extra,
  });

  Future<List<NotificationModel>> load([String role = 'super-admin']) =>
      ds.getNotifications('boss', '', userRole: role);

  /// What app versions up to 1.17.0 write for one delete request.
  Future<void> oldDeleteAlerts() async {
    await alert('a', 'super-admin');
    await alert('b', 'technicalSupport');
    await alert('c', 'role_super_admin', after: const Duration(seconds: 1));
    await alert(
      'd',
      'role_technical_support',
      after: const Duration(seconds: 1),
    );
  }

  for (final (role, id) in [('super-admin', 'a'), ('technical_support', 'b')]) {
    test('$role: a delete request shows once and counts once', () async {
      await oldDeleteAlerts();
      expect([for (final n in await load(role)) n.id], [id]);
      expect(await ds.getUnreadCount('boss', '', userRole: role).first, 1);
    });
  }

  test('an add request: own copy shown, role copies hidden', () async {
    for (final (id, target) in [
      ('k1', 'super-admin'),
      ('k2', 'superAdmin'),
      ('k3', 'role_super_admin'),
      ('own', 'boss'),
    ]) {
      await alert(id, target, type: 'delegate_subscription_request');
    }
    expect([for (final n in await load()) n.id], ['own']);
  });

  test('reading it marks every copy, and any read copy counts', () async {
    await oldDeleteAlerts();
    final shown = (await load()).single;
    await ds.markAsRead(shown.id);
    await pumpEventQueue();
    final copy = await db.doc('notifications/c').get();
    expect(copy.data()!['readBy'], ['boss']);
    expect((await load()).single.isRead, isTrue);

    // The shown copy left the newest-30 window: the other one stays read.
    await db.doc('notifications/a').delete();
    expect((await load()).single.isRead, isTrue);
  });

  test('mark all: returns the shown ids only, copies are read too', () async {
    await oldDeleteAlerts();
    final ids = [for (final n in await load()) n.id];
    expect(await ds.markAllAsRead('boss', '', notificationIds: ids), {'a'});
    await pumpEventQueue();
    expect((await db.doc('notifications/c').get()).data()!['readBy'], ['boss']);
  });

  test('deleting it does not bring a copy back', () async {
    await oldDeleteAlerts();
    await ds.deleteNotificationForUser((await load()).single.id, 'boss');
    expect(await load(), isEmpty);
    await pumpEventQueue();
    await db.doc('notifications/a').delete();
    expect(await load(), isEmpty);
  });

  test('delete all covers the copies', () async {
    await oldDeleteAlerts();
    await load();
    await ds.deleteAllNotificationsForUser(['a'], 'boss');
    await pumpEventQueue();
    await db.doc('notifications/a').delete();
    expect(await load(), isEmpty);
  });

  test('deleted on an old version (one copy only): stays hidden', () async {
    await alert(
      'a',
      'super-admin',
      extra: {
        'deletedBy': ['boss'],
      },
    );
    await alert('c', 'role_super_admin');
    expect(await load(), isEmpty);
  });

  test('different alerts are never merged', () async {
    await alert('a', 'super-admin');
    await alert('other-request', 'super-admin', requestId: 'r2');
    await alert('other-type', 'super-admin', type: 'delegate_profile_edit');
    await alert('sent-again', 'super-admin', after: const Duration(hours: 1));
    await alert('no-id-1', 'super-admin', requestId: null);
    await alert('no-id-2', 'role_super_admin', requestId: null);
    expect(await load(), hasLength(6));
  });
}
