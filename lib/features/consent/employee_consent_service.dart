// TAS-850: the delegate's consent to GPS and monitoring (Egypt PDPL 151/2020,
// UAE cybercrime law art. 44(5)), Document 03 part (b).
//
// Every decision is one new, append-only document in `employee_consents`
// (rules: create by the signed-in delegate only, no update or delete). The
// latest event of the Auth uid is the delegate's state. A copy is kept in
// SharedPreferences under a key with the uid, so the gate answers at once
// and offline; it is cleared on logout.
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Version of the consent text (ARB keys `employeeConsent*`). Raise it when
/// the text changes (for example after the lawyer's review): every delegate
/// sees the screen again.
const String kEmployeeConsentVersion = '2026-12-v1';

const String kEmployeeConsentsCollection = 'employee_consents';

enum ConsentEvent { accept, withdraw }

/// One consent decision.
@immutable
class ConsentRecord {
  const ConsentRecord({
    required this.event,
    required this.version,
    required this.readPolicy,
    required this.locationDuringWork,
    required this.storageAbroad,
  });

  final ConsentEvent event;
  final String version;

  /// Box 1: read the Privacy Policy (required).
  final bool readPolicy;

  /// Box 2: location during work sessions only (required for GPS attendance
  /// and live tracking).
  final bool locationDuringWork;

  /// Box 3: storage and processing outside the country (required to use the
  /// app).
  final bool storageAbroad;

  bool get _currentAccept =>
      event == ConsentEvent.accept && version == kEmployeeConsentVersion;

  /// The delegate may use the app (boxes 1 and 3 on the current version).
  bool get allowsApp => _currentAccept && readPolicy && storageAbroad;

  /// GPS attendance and live tracking are allowed (box 2 too).
  bool get allowsGps => allowsApp && locationDuringWork;

  Map<String, Object?> toCache({bool pending = false}) => {
    'event': event.name,
    'version': version,
    'box1': readPolicy,
    'box2': locationDuringWork,
    'box3': storageAbroad,
    if (pending) 'pending': true,
  };

  static ConsentRecord? fromMap(Map<String, Object?>? map) {
    if (map == null) return null;
    final event = ConsentEvent.values
        .where((e) => e.name == map['event'])
        .firstOrNull;
    final version = map['consentVersion'] ?? map['version'];
    if (event == null || version is! String) return null;
    return ConsentRecord(
      event: event,
      version: version,
      readPolicy: map['box1'] == true,
      locationDuringWork: map['box2'] == true,
      storageAbroad: map['box3'] == true,
    );
  }
}

/// Where the records live. The app uses [FirestoreConsentRemote]; tests use a
/// fake.
abstract interface class ConsentRemote {
  /// Latest record of [uid], or null when there is none.
  Future<ConsentRecord?> latest(String uid);

  Future<void> add(Map<String, Object?> data);
}

class FirestoreConsentRemote implements ConsentRemote {
  FirestoreConsentRemote([FirebaseFirestore? db]) : _db = db;

  final FirebaseFirestore? _db;
  FirebaseFirestore get _fs => _db ?? FirebaseFirestore.instance;

  @override
  Future<ConsentRecord?> latest(String uid) async {
    final snap = await _fs
        .collection(kEmployeeConsentsCollection)
        .where('uid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(1)
        .get(const GetOptions(source: Source.server));
    if (snap.docs.isEmpty) return null;
    return ConsentRecord.fromMap(snap.docs.first.data());
  }

  @override
  Future<void> add(Map<String, Object?> data) => _fs
      .collection(kEmployeeConsentsCollection)
      .add({...data, 'createdAt': FieldValue.serverTimestamp()});
}

/// The delegate's consent state for the signed-in Auth uid.
class EmployeeConsentService {
  EmployeeConsentService({
    ConsentRemote? remote,
    Future<SharedPreferences> Function()? prefs,
  }) : _remoteImpl = remote,
       _prefs = prefs ?? SharedPreferences.getInstance;

  /// The app's one instance.
  static EmployeeConsentService instance = EmployeeConsentService();

  ConsentRemote? _remoteImpl;
  ConsentRemote get _remoteOrDefault =>
      _remoteImpl ??= FirestoreConsentRemote();
  final Future<SharedPreferences> Function() _prefs;

  String? _uid;
  ConsentRecord? _record;

  /// Bumps on every change, so screens can rebuild.
  final ValueNotifier<ConsentRecord?> state = ValueNotifier(null);

  static String cacheKey(String uid) => 'employee_consent.$uid';

  /// An unsent record kept after logout (no state, payload only).
  static String pendingKey(String uid) => 'employee_consent_pending.$uid';

  /// The uid whose state is loaded, or null.
  String? get uid => _uid;
  ConsentRecord? get record => _record;
  bool get allowsApp => _record?.allowsApp ?? false;
  bool get allowsGps => _record?.allowsGps ?? false;

  /// Loads the state of [uid]: the cached copy first (instant, offline), then
  /// the server's latest record, which wins. A pending (unsent) local record
  /// is sent and kept.
  Future<void> load(String uid) async {
    if (_uid != uid) {
      _uid = uid;
      _set(null);
    }
    final prefs = await _prefs();
    final orphan = prefs.getString(pendingKey(uid));
    if (orphan != null) {
      try {
        await _remoteOrDefault.add(
          (jsonDecode(orphan) as Map).cast<String, Object?>(),
        );
        await prefs.remove(pendingKey(uid));
      } catch (e) {
        debugPrint('[EmployeeConsent] kept record still unsent: $e');
      }
    }
    final raw = prefs.getString(cacheKey(uid));
    Map<String, Object?>? cached;
    if (raw != null) {
      try {
        cached = (jsonDecode(raw) as Map).cast<String, Object?>();
      } catch (_) {}
    }
    if (_uid != uid) return;
    _set(ConsentRecord.fromMap(cached));
    if (cached?['pending'] == true) {
      await _flushPending(uid, prefs, cached!);
      return;
    }
    try {
      final server = await _remoteOrDefault.latest(uid);
      if (_uid != uid) return;
      if (server != null) {
        _set(server);
        await prefs.setString(cacheKey(uid), jsonEncode(server.toCache()));
      }
    } catch (e) {
      debugPrint('[EmployeeConsent] server read failed: $e');
    }
  }

  /// Saves a decision. The local state changes at once (a withdrawal stops
  /// tracking even offline); the record is sent now or on the next [load].
  Future<void> save(
    ConsentRecord record, {
    required String uid,
    required String language,
    required String deviceId,
    String? delegateId,
    String? companyId,
  }) async {
    _uid = uid;
    _set(record);
    final data = <String, Object?>{
      'uid': uid,
      'event': record.event.name,
      'consentVersion': record.version,
      'language': language,
      'deviceId': deviceId,
      'box1': record.readPolicy,
      'box2': record.locationDuringWork,
      'box3': record.storageAbroad,
      'delegateId': delegateId ?? '',
      'companyId': companyId ?? '',
    };
    final prefs = await _prefs();
    await prefs.setString(
      cacheKey(uid),
      jsonEncode({...record.toCache(pending: true), 'payload': data}),
    );
    await _flushPending(uid, prefs, {'payload': data});
  }

  Future<void> _flushPending(
    String uid,
    SharedPreferences prefs,
    Map<String, Object?> cached,
  ) async {
    final payload = cached['payload'];
    if (payload is! Map) return;
    try {
      await _remoteOrDefault.add(payload.cast<String, Object?>());
      final current = _record;
      if (current != null && _uid == uid) {
        await prefs.setString(cacheKey(uid), jsonEncode(current.toCache()));
      }
    } catch (e) {
      debugPrint('[EmployeeConsent] write kept for retry: $e');
    }
  }

  /// Forgets the signed-in delegate (logout): the cached copy of [uid] goes
  /// too, so the next delegate on this phone never inherits it.
  Future<void> clear([String? uid]) async {
    final id = uid ?? _uid;
    _uid = null;
    _set(null);
    if (id == null || id.isEmpty) return;
    try {
      final prefs = await _prefs();
      // An unsent decision (e.g. an offline withdrawal) must still reach the
      // server: try now, else keep only its payload for the next load().
      final raw = prefs.getString(cacheKey(id));
      if (raw != null) {
        final cached = (jsonDecode(raw) as Map).cast<String, Object?>();
        final payload = cached['payload'];
        if (cached['pending'] == true && payload is Map) {
          try {
            await _remoteOrDefault.add(payload.cast<String, Object?>());
          } catch (_) {
            await prefs.setString(pendingKey(id), jsonEncode(payload));
          }
        }
      }
      await prefs.remove(cacheKey(id));
    } catch (_) {}
  }

  void _set(ConsentRecord? r) {
    _record = r;
    state.value = r;
  }

  @visibleForTesting
  void debugSet(String? uid, ConsentRecord? r) {
    _uid = uid;
    _set(r);
  }
}

/// The one check before any GPS read for attendance or any write to
/// `delegate_tracking` (TAS-850). No consent known = no tracking.
abstract final class EmployeeConsentGate {
  /// Tests of code that tracks set this to true (flutter_test_config.dart);
  /// the consent tests set it back to null.
  @visibleForTesting
  static bool? debugAllowTracking;

  static bool allowsTracking() =>
      debugAllowTracking ?? EmployeeConsentService.instance.allowsGps;
}
