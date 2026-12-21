// TAS-258 / TAS-1090: one FCM doc per app install. The app saves its
// Firebase Installation ID (FID) in fcm_tokens/{uid}/devices/{id}; the legacy
// fcm_tokens/{uid} doc is written only by old app versions now. Upgrading an
// install removes its old token from the legacy doc (no double push). Logout
// removes only this install's doc, and the legacy doc only when it holds this
// install's old token or this install's state is unknown.
import 'package:delegate_app/core/services/fcm_device_token_store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late FakeFirebaseFirestore db;
  FcmDeviceTokenStore store(String deviceId, {String platform = 'android'}) =>
      FcmDeviceTokenStore(
        firestore: db,
        deviceId: () async => deviceId,
        platform: platform,
      );
  Future<Map<String, dynamic>?> read(String path) async =>
      (await db.doc(path).get()).data();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
  });

  test('save writes only this device doc, with the FID', () async {
    await store('dev-a').save('u1', 'fid-a');
    final device = await read('fcm_tokens/u1/devices/dev-a');
    expect(device?['fid'], 'fid-a');
    expect(device?['platform'], 'android');
    expect(device?.keys.toSet(), {'fid', 'platform', 'updatedAt'});
    expect(await read('fcm_tokens/u1'), isNull);
  });

  test('a new FID updates the same device doc', () async {
    final a = store('dev-a');
    await a.save('u1', 'fid-a');
    await a.save('u1', 'fid-a2');
    final devices = await db.collection('fcm_tokens/u1/devices').get();
    expect(devices.docs.map((d) => d.id), ['dev-a']);
    expect(devices.docs.single.data()['fid'], 'fid-a2');
  });

  test('two devices keep two device docs', () async {
    await store('dev-a').save('u1', 'fid-a');
    await store('dev-b', platform: 'ios').save('u1', 'fid-b');
    final devices = await db.collection('fcm_tokens/u1/devices').get();
    expect(devices.docs.map((d) => d.id).toSet(), {'dev-a', 'dev-b'});
    expect((await read('fcm_tokens/u1/devices/dev-b'))?['platform'], 'ios');
  });

  test('upgrade: the old token is replaced and removed from legacy', () async {
    // What the old app version left on this install.
    await db.doc('fcm_tokens/u1/devices/dev-a').set({
      'token': 'tok-a',
      'platform': 'android',
    });
    await db.doc('fcm_tokens/u1').set({'token': 'tok-a'});

    await store('dev-a').save('u1', 'fid-a');

    final device = await read('fcm_tokens/u1/devices/dev-a');
    expect(device?.containsKey('token'), isFalse);
    expect(device?['fid'], 'fid-a');
    expect(await read('fcm_tokens/u1'), isNull);
  });

  test('upgrade keeps a legacy token written by another device', () async {
    await db.doc('fcm_tokens/u1/devices/dev-a').set({'token': 'tok-a'});
    await db.doc('fcm_tokens/u1').set({'token': 'tok-other-phone'});

    await store('dev-a').save('u1', 'fid-a');

    expect((await read('fcm_tokens/u1'))?['token'], 'tok-other-phone');
  });

  test('logout deletes only this device doc', () async {
    final a = store('dev-a');
    await a.save('u1', 'fid-a');
    await store('dev-b').save('u1', 'fid-b');

    await a.clear('u1');

    expect(await read('fcm_tokens/u1/devices/dev-a'), isNull);
    expect((await read('fcm_tokens/u1/devices/dev-b'))?['fid'], 'fid-b');
  });

  test(
    'legacy written by an old app version on another device is kept',
    () async {
      final a = store('dev-a');
      await a.save('u1', 'fid-a');
      await db.doc('fcm_tokens/u1').set({'token': 'tok-old-app'});

      await a.clear('u1');

      expect(await read('fcm_tokens/u1/devices/dev-a'), isNull);
      expect((await read('fcm_tokens/u1'))?['token'], 'tok-old-app');
    },
  );

  test('device doc gone but FID saved this session: legacy is kept', () async {
    final a = store('dev-a');
    await a.save('u1', 'fid-a');
    await db.doc('fcm_tokens/u1/devices/dev-a').delete();
    await db.doc('fcm_tokens/u1').set({'token': 'tok-old-app'});

    await a.clear('u1');

    expect((await read('fcm_tokens/u1'))?['token'], 'tok-old-app');
  });

  test(
    'device doc still holds this install token: legacy match goes',
    () async {
      // Old-format doc (the save on upgrade never ran, e.g. offline).
      await db.doc('fcm_tokens/u1/devices/dev-a').set({'token': 'tok-a'});
      await db.doc('fcm_tokens/u1').set({'token': 'tok-a'});

      await store('dev-a').clear('u1');

      expect(await read('fcm_tokens/u1/devices/dev-a'), isNull);
      expect(await read('fcm_tokens/u1'), isNull);
    },
  );

  test(
    'own state unknown: legacy is deleted as before (no stale pushes)',
    () async {
      await db.doc('fcm_tokens/u1').set({'token': 'tok-x'});
      await store('dev-a').clear('u1');
      expect(await read('fcm_tokens/u1'), isNull);
    },
  );

  test('empty uid or FID writes nothing', () async {
    final a = store('dev-a');
    await a.save('', 'fid');
    await a.save('u1', '');
    await a.clear('');
    expect((await db.collection('fcm_tokens').get()).docs, isEmpty);
  });

  test('TAS-1096: save remembers the FID for the next app start', () async {
    final a = store('dev-a');
    expect(await a.lastFid(), isNull);
    await a.save('u1', 'fid-a');
    expect(await a.lastFid(), 'fid-a');
    await a.save('u1', 'fid-a2');
    expect(await store('dev-a').lastFid(), 'fid-a2');
  });

  test('install id is random once, then stable', () async {
    SharedPreferences.setMockInitialValues({});
    FcmInstallId.resetCache();
    final first = await FcmInstallId.load();
    FcmInstallId.resetCache();
    final again = await FcmInstallId.load();
    expect(first, isNotEmpty);
    expect(first.contains('/'), isFalse);
    expect(again, first);
    FcmInstallId.resetCache();
  });
}
