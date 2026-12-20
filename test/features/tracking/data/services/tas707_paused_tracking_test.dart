import 'dart:async';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

/// Counts streams and position reads. The permission answer is immediate
/// unless [gate] is set, so a test can toggle while a start waits for it.
class _FakeGeolocator extends GeolocatorPlatform {
  int streams = 0;
  int currentPositionCalls = 0;
  Completer<LocationPermission>? gate;

  @override
  Future<LocationPermission> checkPermission() =>
      gate?.future ?? Future.value(LocationPermission.whileInUse);

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streams++;
    return StreamController<Position>().stream;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    currentPositionCalls++;
    return Completer<Position>().future;
  }
}

/// TAS-707: a delegate the supervisor paused gets no foreground service, no
/// shift notification and no ping, from the first moment of the shift. Turned
/// on again, tracking starts at once in front, or when the app comes back.
void main() {
  late GeolocatorPlatform original;
  late _FakeGeolocator geo;
  late FakeFirebaseFirestore db;

  setUp(() {
    original = GeolocatorPlatform.instance;
    geo = _FakeGeolocator();
    GeolocatorPlatform.instance = geo;
    WebRuntimePolicy.debugIsWebOverride = false;
    db = FakeFirebaseFirestore();
  });

  tearDown(() {
    GeolocatorPlatform.instance = original;
    WebRuntimePolicy.debugReset();
  });

  /// TAS-1071: the start is a chain of awaits (the switch read, the
  /// permission check, since TAS-1049 the app language for the notification,
  /// then the stream and the first ping). One [pumpEventQueue] gives it a
  /// fixed 20 event-loop turns, and the chain does not always fit: the test
  /// failed once on CI with no stream yet (Expected 1, Actual 0). A check
  /// that something DID happen waits for it instead, up to 100 queue pumps
  /// (2000 turns); a check that nothing happened still pumps once.
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await pumpEventQueue();
    }
  }

  DelegateTrackingEngine engine() => DelegateTrackingEngine(
    trackingService: DelegateTrackingService(firestore: db),
    firestore: db,
  );

  Future<void> setSwitch(Object? enabled) => db
      .collection('delegate_tracking')
      .doc('d1')
      .set({'currentStatus': 'inside', 'isTrackingEnabled': ?enabled});

  Future<void> toggle(bool enabled) => db
      .collection('delegate_tracking')
      .doc('d1')
      .update({'isTrackingEnabled': enabled});

  test('paused before the shift: no stream, no ping, the session stays '
      'open', () async {
    await setSwitch(false);
    final e = engine();
    await e.startTrackingSession(delegateId: 'd1');
    await pumpEventQueue();
    expect(geo.streams, 0);
    expect(geo.currentPositionCalls, 0);
    expect(e.hasPositionStream, isFalse);
    expect(e.isTracking, isTrue, reason: 'the screens must not restart it');
    e.stopTrackingSession();
  });

  test('on, or no field: stream and first ping', () async {
    await setSwitch(null);
    final e = engine();
    unawaited(e.startTrackingSession(delegateId: 'd1'));
    await until(() => geo.currentPositionCalls >= 1);
    expect(geo.streams, 1);
    expect(geo.currentPositionCalls, 1);
    e.stopTrackingSession();
  });

  group('TAS-708 review 1: cached snapshots before the start read', () {
    test('a cached closed shift stops the session', () async {
      final read = Completer<bool?>();
      final e = engine()..debugReadRemoteEnabled = (_) => read.future;
      final checkIn = DateTime.utc(2026, 12, 9, 6);
      unawaited(
        e.startTrackingSession(delegateId: 'd1', shiftCheckInTime: checkIn),
      );
      await pumpEventQueue();
      e.debugRemoteConfig({
        'currentStatus': 'checked_out',
        'checkInTime': Timestamp.fromDate(checkIn),
        'checkOutTime': Timestamp.fromDate(
          checkIn.add(const Duration(hours: 2)),
        ),
      }, fromCache: true);
      expect(e.isTracking, isFalse);
      read.complete(true);
      await pumpEventQueue();
      expect(geo.streams, 0);
    });

    test('a cached «off» and an unread switch: no stream', () async {
      final read = Completer<bool?>();
      final e = engine()..debugReadRemoteEnabled = (_) => read.future;
      unawaited(e.startTrackingSession(delegateId: 'd1'));
      await pumpEventQueue();
      e.debugRemoteConfig({'isTrackingEnabled': false}, fromCache: true);
      read.complete(null); // timed out
      await pumpEventQueue();
      expect(geo.streams, 0);
      expect(e.isTracking, isTrue);
      e.stopTrackingSession();
    });

    test('a cached «on» does not beat the server «off»', () async {
      final read = Completer<bool?>();
      final e = engine()..debugReadRemoteEnabled = (_) => read.future;
      unawaited(e.startTrackingSession(delegateId: 'd1'));
      await pumpEventQueue();
      e.debugRemoteConfig({'isTrackingEnabled': true}, fromCache: true);
      read.complete(false);
      await pumpEventQueue();
      expect(geo.streams, 0);
      e.stopTrackingSession();
    });
  });

  test('a switch that cannot be read counts as on', () async {
    // No Firestore for the engine: the read fails.
    final e = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
    );
    unawaited(e.startTrackingSession(delegateId: 'd1'));
    await until(() => geo.streams >= 1);
    expect(geo.streams, 1);
    e.stopTrackingSession();
  });

  test('paused mid-shift: the stream (and the service) ends; on again in '
      'front: a new stream and a ping', () async {
    await setSwitch(true);
    final e = engine();
    unawaited(e.startTrackingSession(delegateId: 'd1'));
    await until(() => geo.currentPositionCalls >= 1);
    expect(e.hasPositionStream, isTrue);

    await toggle(false);
    await until(() => !e.hasPositionStream);
    expect(e.hasPositionStream, isFalse);
    expect(e.isTracking, isTrue);

    e.debugAppLifecycleState = AppLifecycleState.resumed;
    await toggle(true);
    await until(() => geo.currentPositionCalls >= 2);
    expect(e.hasPositionStream, isTrue);
    expect(geo.streams, 2);
    expect(geo.currentPositionCalls, 2);
    e.stopTrackingSession();
  });

  test('on again while the app is in the background: waits, and starts '
      'when the app comes back', () async {
    await setSwitch(false);
    final e = engine();
    await e.startTrackingSession(delegateId: 'd1');
    e.debugAppLifecycleState = AppLifecycleState.paused;

    await toggle(true);
    await pumpEventQueue();
    expect(geo.streams, 0, reason: 'Android refuses a background start');
    expect(e.streamWaitsForResume, isTrue);

    e.debugAppLifecycleState = AppLifecycleState.resumed;
    e.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await until(() => geo.streams >= 1);
    expect(geo.streams, 1);
    expect(e.streamWaitsForResume, isFalse);
    e.stopTrackingSession();
  });

  test('paused again before the app comes back: nothing starts', () async {
    await setSwitch(false);
    final e = engine();
    await e.startTrackingSession(delegateId: 'd1');
    e.debugAppLifecycleState = AppLifecycleState.paused;
    await toggle(true);
    await pumpEventQueue();
    await toggle(false);
    await pumpEventQueue();
    e.debugAppLifecycleState = AppLifecycleState.resumed;
    e.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(geo.streams, 0);
    e.stopTrackingSession();
  });

  test(
    'off, on, off quickly while the permission check waits: no stream',
    () async {
      await setSwitch(false);
      final e = engine();
      await e.startTrackingSession(delegateId: 'd1');
      e.debugAppLifecycleState = AppLifecycleState.resumed;
      geo.gate = Completer<LocationPermission>();
      await toggle(true);
      await pumpEventQueue();
      await toggle(false);
      await pumpEventQueue();
      geo.gate!.complete(LocationPermission.whileInUse);
      await pumpEventQueue();
      expect(geo.streams, 0);
      expect(e.hasPositionStream, isFalse);
      e.stopTrackingSession();
    },
  );

  test('a stop while the app waits to come back starts nothing', () async {
    await setSwitch(false);
    final e = engine();
    await e.startTrackingSession(delegateId: 'd1');
    e.debugAppLifecycleState = AppLifecycleState.paused;
    await toggle(true);
    await pumpEventQueue();
    e.stopTrackingSession();
    e.debugAppLifecycleState = AppLifecycleState.resumed;
    e.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(geo.streams, 0);
  });
}
