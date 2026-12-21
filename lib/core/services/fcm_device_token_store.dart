import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// TAS-258: one FCM doc per app install, so a user on two devices gets
/// pushes on both, and logging out on one device keeps the other one.
///
/// TAS-1090 (firebase_messaging 17): the app registers with FCM by Firebase
/// Installation ID (FID) instead of a registration token. Layout:
/// - `fcm_tokens/{uid}/devices/{deviceId}` `{fid, platform, updatedAt}`: this
///   install. Old app versions still write `{token, platform, updatedAt}`
///   here; functions send to either.
/// - `fcm_tokens/{uid}` `{token, updatedAt, platform}`: the legacy doc, written
///   only by old app versions now. When this install upgrades, its old token
///   is removed from the legacy doc so the push does not arrive twice.
///
/// Every network step is best effort with a timeout, and a failure on one doc
/// never blocks the other.
class FcmDeviceTokenStore {
  FcmDeviceTokenStore({
    required FirebaseFirestore firestore,
    required Future<String> Function() deviceId,
    required String platform,
    Future<SharedPreferences> Function()? prefs,
  }) : _firestore = firestore,
       _deviceId = deviceId,
       _platform = platform,
       _prefs = prefs ?? SharedPreferences.getInstance;

  final FirebaseFirestore _firestore;
  final Future<String> Function() _deviceId;
  final String _platform;
  final Future<SharedPreferences> Function() _prefs;

  /// TAS-1096: the last FID FCM reported for this install. `onRegistered`
  /// fires only when the install (re)registers, not on every app start, so
  /// the service saves this one again on every start.
  static const String lastFidKey = 'fcm_last_installation_id';

  /// This install saved a FID in this session, so its device doc is in the
  /// new format even when it cannot be read on logout.
  bool _savedFid = false;

  static const Duration writeTimeout = Duration(seconds: 4);
  static const Duration readTimeout = Duration(seconds: 3);
  static const Duration deleteTimeout = Duration(seconds: 7);

  DocumentReference<Map<String, dynamic>> _legacyRef(String uid) =>
      _firestore.collection('fcm_tokens').doc(uid);

  DocumentReference<Map<String, dynamic>> _deviceRef(String uid, String id) =>
      _legacyRef(uid).collection('devices').doc(id);

  /// Writes this device's doc with [fid] (on every registration). If the doc
  /// still held a token from an older app version, the legacy doc is deleted
  /// when it holds that same token.
  Future<void> save(String uid, String fid) async {
    if (uid.isEmpty || fid.isEmpty) return;
    _savedFid = true;
    await _guard('remember fid', () async {
      final p = await _prefs();
      if (p.getString(lastFidKey) != fid) await p.setString(lastFidKey, fid);
    });
    await _guard('save device fid', () async {
      final id = await _deviceId();
      if (id.isEmpty) return;
      final ref = _deviceRef(uid, id);
      String? oldToken;
      await _guard('read device doc', () async {
        oldToken = _stringOf(
          (await ref.get().timeout(readTimeout)).data(),
          'token',
        );
      });
      await ref
          .set({
            'fid': fid,
            'platform': _platform,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(writeTimeout);
      final old = oldToken;
      if (old != null) await _deleteLegacyIfHolds(uid, old);
    });
  }

  /// The FID this install last saved, or null (never registered, or the app
  /// data was cleared: then FCM reports a new one through `onRegistered`).
  Future<String?> lastFid() async {
    try {
      final v = (await _prefs()).getString(lastFidKey);
      return v == null || v.isEmpty ? null : v;
    } catch (e) {
      debugPrint('FCM: read last fid error: $e');
      return null;
    }
  }

  /// Logout: deletes only this device's doc. The legacy doc is deleted only
  /// when it still holds this device's old token, or when this device's
  /// state is unknown (so a logged-out install stops receiving pushes).
  Future<void> clear(String uid) async {
    if (uid.isEmpty) return;
    var id = '';
    try {
      id = await _deviceId();
    } catch (e) {
      debugPrint('FCM: device id error: $e');
    }
    final deviceRef = id.isEmpty ? null : _deviceRef(uid, id);

    String? deviceToken;
    String? deviceFid;
    String? legacyToken;
    var legacyKnown = false;
    await Future.wait([
      if (deviceRef != null)
        _guard('read device doc', () async {
          final data = (await deviceRef.get().timeout(readTimeout)).data();
          deviceToken = _stringOf(data, 'token');
          deviceFid = _stringOf(data, 'fid');
        }),
      _guard('read legacy token', () async {
        final snap = await _legacyRef(uid).get().timeout(readTimeout);
        legacyToken = _stringOf(snap.data(), 'token');
        legacyKnown = true;
      }),
    ]);

    final migrated = deviceFid != null || _savedFid;
    _savedFid = false;
    final mine = deviceToken;
    final deleteLegacy =
        !legacyKnown || (mine != null ? legacyToken == mine : !migrated);

    await Future.wait([
      if (deviceRef != null)
        _guard('delete device doc', () {
          return deviceRef.delete().timeout(deleteTimeout);
        }),
      if (deleteLegacy && (!legacyKnown || legacyToken != null))
        _guard('delete legacy token', () {
          return _legacyRef(uid).delete().timeout(deleteTimeout);
        }),
    ]);
    debugPrint(
      'FCM: Push target cleared for $uid (legacy deleted: $deleteLegacy)',
    );
  }

  Future<void> _deleteLegacyIfHolds(String uid, String token) async {
    await _guard('delete old legacy token', () async {
      final ref = _legacyRef(uid);
      final snap = await ref.get().timeout(readTimeout);
      if (_stringOf(snap.data(), 'token') != token) return;
      await ref.delete().timeout(deleteTimeout);
    });
  }

  static String? _stringOf(Map<String, dynamic>? data, String key) {
    final t = data?[key];
    return t is String && t.isNotEmpty ? t : null;
  }

  static Future<void> _guard(String what, Future<void> Function() run) async {
    try {
      await run();
    } catch (e) {
      debugPrint('FCM: $what error: $e');
    }
  }
}

/// A random id per app install, kept in SharedPreferences. FCM tokens are per
/// install too, so this is the right key for `devices/{deviceId}` (the device
/// binding id on Android is the build id, shared by many phones).
class FcmInstallId {
  FcmInstallId._();

  static const String prefsKey = 'fcm_install_device_id';
  static String? _cached;

  static Future<String> load([SharedPreferences? prefs]) async {
    final cached = _cached;
    if (cached != null) return cached;
    final p = prefs ?? await SharedPreferences.getInstance();
    var id = p.getString(prefsKey) ?? '';
    if (id.isEmpty) {
      id = const Uuid().v4();
      await p.setString(prefsKey, id);
    }
    return _cached = id;
  }

  @visibleForTesting
  static void resetCache() => _cached = null;
}
