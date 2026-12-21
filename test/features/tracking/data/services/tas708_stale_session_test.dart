import 'dart:async';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'engine_start_wait.dart';

class _FakeGeolocator extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;
  int streams = 0;
  int pings = 0;
  bool refuseStream = false;
  StreamController<Position>? last;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    if (refuseStream) throw StateError('ForegroundServiceStartNotAllowed');
    streams++;
    last = StreamController<Position>();
    return last!.stream;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    pings++;
    return Completer<Position>().future;
  }
}

/// TAS-708: a session that is on but sends nothing (Android stopped the
/// service, or the timers froze) is found and restarted with the same shift.
void main() {
  late GeolocatorPlatform original;
  late _FakeGeolocator geo;
  late FakeFirebaseFirestore db;
  late DateTime now;

  setUp(() {
    original = GeolocatorPlatform.instance;
    geo = _FakeGeolocator();
    GeolocatorPlatform.instance = geo;
    WebRuntimePolicy.debugIsWebOverride = false;
    db = FakeFirebaseFirestore();
    now = DateTime(2026, 12, 9, 10);
  });

  tearDown(() {
    GeolocatorPlatform.instance = original;
    WebRuntimePolicy.debugReset();
  });

  DelegateTrackingEngine engine() => DelegateTrackingEngine(
    trackingService: DelegateTrackingService(firestore: db),
    firestore: db,
  )..clock = () => now;

  Future<DelegateTrackingEngine> started({DateTime? checkIn}) async {
    final e = engine();
    final pingsBefore = geo.pings;
    await pumpStart(
      e.startTrackingSession(delegateId: 'd1', shiftCheckInTime: checkIn),
      reachedPing: () => geo.pings > pingsBefore,
    );
    return e;
  }

  test('a recent ping attempt: not stale; silent past interval + 2 min: '
      'stale', () async {
    final e = await started();
    now = now.add(const Duration(minutes: 6));
    expect(e.isStaleAt(now), isFalse);
    now = now.add(const Duration(minutes: 2));
    expect(e.isStaleAt(now), isTrue);
    e.stopTrackingSession();
  });

  test('a failed ping attempt still counts as alive', () async {
    final e = await started();
    now = now.add(const Duration(minutes: 6));
    unawaited(e.triggerTelemetryPing());
    await pumpEventQueue();
    now = now.add(const Duration(minutes: 3));
    expect(e.isStaleAt(now), isFalse);
    e.stopTrackingSession();
  });

  test('the stream closed: stale at once', () async {
    final e = await started();
    await geo.last!.close();
    await pumpEventQueue();
    expect(e.isStaleAt(now), isTrue);
    e.stopTrackingSession();
  });

  test('paused by the supervisor: never stale (TAS-707)', () async {
    await db.collection('delegate_tracking').doc('d1').set({
      'isTrackingEnabled': false,
    });
    final e = await started();
    now = now.add(const Duration(hours: 1));
    expect(e.isStaleAt(now), isFalse);
    e.stopTrackingSession();
  });

  test('waiting for the app to come back: never stale (TAS-707)', () async {
    await db.collection('delegate_tracking').doc('d1').set({
      'isTrackingEnabled': false,
    });
    final e = await started();
    e.debugAppLifecycleState = AppLifecycleState.paused;
    await db.collection('delegate_tracking').doc('d1').update({
      'isTrackingEnabled': true,
    });
    await pumpEventQueue();
    expect(e.streamWaitsForResume, isTrue);
    now = now.add(const Duration(hours: 1));
    expect(e.isStaleAt(now), isFalse);
    e.stopTrackingSession();
  });

  test('restart keeps the delegate and the shift check-in time', () async {
    final checkIn = DateTime(2026, 12, 9, 8);
    final e = await started(checkIn: checkIn);
    now = now.add(const Duration(minutes: 10));
    expect(e.isStaleAt(now), isTrue);
    final pingsBefore = geo.pings;
    await pumpStart(
      e.restartTrackingSession(delegateId: 'd1', shiftCheckInTime: checkIn),
      reachedPing: () => geo.pings > pingsBefore,
    );
    expect(geo.streams, 2);
    expect(e.isTracking, isTrue);
    expect(e.activeDelegateId, 'd1');
    expect(e.isStaleAt(now), isFalse);
    // The server check-out guard (TAS-710) still has the shift.
    await db.collection('delegate_tracking').doc('d1').set({
      'currentStatus': 'checked_out',
      'checkInTime': checkIn,
      'checkOutTime': DateTime(2026, 12, 9, 9),
    });
    await pumpEventQueue();
    expect(e.isTracking, isFalse);
  });

  test('TAS-707 review 2: Android refuses the service: tracking waits for '
      'the app to come back, then starts', () async {
    geo.refuseStream = true;
    final e = await started();
    expect(geo.streams, 0);
    expect(e.streamWaitsForResume, isTrue);
    expect(e.isStaleAt(now.add(const Duration(hours: 1))), isFalse);
    geo.refuseStream = false;
    e.debugAppLifecycleState = AppLifecycleState.resumed;
    e.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpUntil(() => geo.streams >= 1);
    expect(geo.streams, 1);
    expect(e.streamWaitsForResume, isFalse);
    e.stopTrackingSession();
  });

  test(
    'location denied: the session ends, so a later resume tries again',
    () async {
      geo.permission = LocationPermission.deniedForever;
      final e = await started();
      expect(e.isTracking, isFalse);
      expect(geo.streams, 0);
    },
  );
}
