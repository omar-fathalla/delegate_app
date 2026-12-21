// TAS-1090: firebase_messaging 17 registers by Firebase Installation ID.
// The service listens to onRegistered before register(), saves every FID in
// this install's device doc, and on logout deletes the doc, then unregisters.
// The deprecated token API (getToken / onTokenRefresh / deleteToken) is
// never called: with FID registration on, it fails on Android and iOS.
// ignore_for_file: deprecated_member_use (asserts the old API is unused)
import 'dart:async';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/fcm_device_token_store.dart';
import 'package:delegate_app/core/services/push_notification_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Messaging extends Mock implements FirebaseMessaging {}

class _LocalNotifications extends Mock
    implements FlutterLocalNotificationsPlugin {}

class _Settings extends Mock implements NotificationSettings {}

void main() {
  late FakeFirebaseFirestore db;
  late _Messaging messaging;
  late StreamController<String> registered;
  late bool listenedBeforeRegister;

  PushNotificationService service() => PushNotificationService(
    firestore: db,
    messaging: messaging,
    localNotifications: _LocalNotifications(),
    deviceTokens: FcmDeviceTokenStore(
      firestore: db,
      deviceId: () async => 'dev-a',
      platform: 'android',
    ),
  );

  Future<Map<String, dynamic>?> device(String uid) async =>
      (await db.doc('fcm_tokens/$uid/devices/dev-a').get()).data();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WebRuntimePolicy.debugIsWebOverride = false;
    db = FakeFirebaseFirestore();
    messaging = _Messaging();
    registered = StreamController<String>.broadcast();
    listenedBeforeRegister = false;
    final settings = _Settings();
    when(
      () => settings.authorizationStatus,
    ).thenReturn(AuthorizationStatus.authorized);
    when(() => messaging.getInitialMessage()).thenAnswer((_) async => null);
    when(
      () => messaging.getNotificationSettings(),
    ).thenAnswer((_) async => settings);
    when(() => messaging.onRegistered).thenAnswer((_) => registered.stream);
    when(() => messaging.register()).thenAnswer((_) async {
      listenedBeforeRegister = registered.hasListener;
      registered.add('fid-1');
    });
    when(() => messaging.unregister()).thenAnswer((_) async {});
    when(() => messaging.subscribeToTopic(any())).thenAnswer((_) async {});
    when(() => messaging.unsubscribeFromTopic(any())).thenAnswer((_) async {});
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    registered.close();
  });

  test('listens before register() and saves the FID', () async {
    await service().initialize('u1');
    await pumpEventQueue();

    expect(listenedBeforeRegister, isTrue);
    final doc = await device('u1');
    expect(doc?['fid'], 'fid-1');
    expect(doc?.keys.toSet(), {'fid', 'platform', 'updatedAt'});
    verify(() => messaging.subscribeToTopic('app_updates')).called(1);
    verifyNever(() => messaging.getToken());
    verifyNever(() => messaging.onTokenRefresh);
  });

  test('a new FID later overwrites the same device doc', () async {
    await service().initialize('u1');
    registered.add('fid-2');
    await pumpEventQueue();
    expect((await device('u1'))?['fid'], 'fid-2');
  });

  test('logout deletes the device doc, then unregisters', () async {
    final s = service();
    await s.initialize('u1');
    await pumpEventQueue();

    await s.clearToken('u1');

    expect(await device('u1'), isNull);
    verify(() => messaging.unregister()).called(1);
    verifyNever(() => messaging.deleteToken());
    // After logout this install's next FID belongs to nobody.
    registered.add('fid-late');
    await pumpEventQueue();
    expect(await device('u1'), isNull);
  });

  test('another user on the same device gets the FID, not the first', () async {
    final s = service();
    await s.initialize('u1');
    await pumpEventQueue();
    await s.clearToken('u1');

    await s.initialize('u2');
    await pumpEventQueue();

    expect(await device('u1'), isNull);
    expect((await device('u2'))?['fid'], 'fid-1');
  });

  // TAS-1096: onRegistered fires only when the install (re)registers. On an
  // app restart it stays silent, so the FID saved last time is written again.
  test(
    'app restart: no onRegistered event, the last FID is saved again',
    () async {
      await service().initialize('u1');
      await pumpEventQueue();
      // The doc disappears (pruned, or the first write failed).
      await db.doc('fcm_tokens/u1/devices/dev-a').delete();

      // New process: FCM already registered, register() reports nothing.
      when(() => messaging.register()).thenAnswer((_) async {});
      await service().initialize('u1');
      await pumpEventQueue();

      expect((await device('u1'))?['fid'], 'fid-1');
    },
  );

  test('never registered before: nothing is saved without an event', () async {
    when(() => messaging.register()).thenAnswer((_) async {});
    await service().initialize('u1');
    await pumpEventQueue();
    expect(await device('u1'), isNull);
  });
}
