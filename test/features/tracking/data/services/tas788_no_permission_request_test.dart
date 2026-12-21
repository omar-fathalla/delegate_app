import 'dart:async';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'engine_start_wait.dart';

class _FakeGeolocator extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.denied;
  int checks = 0;
  int requests = 0;
  int streams = 0;
  int positions = 0;

  @override
  Future<LocationPermission> checkPermission() async {
    checks++;
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    // Android drops a second request made while the screen's is open: the
    // future never completes (TAS-788).
    return Completer<LocationPermission>().future;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streams++;
    return StreamController<Position>().stream;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    positions++;
    return Completer<Position>().future;
  }
}

/// TAS-788: the engine never asks for the location permission. The screen
/// asks; the engine only checks, and without it stops so the keeper's next
/// check (the resume after the dialog) starts it again.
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
    DelegateTrackingEngine.debugClearHold();
    GeolocatorPlatform.instance = original;
    WebRuntimePolicy.debugReset();
  });

  DelegateTrackingEngine engine() => DelegateTrackingEngine(
    trackingService: DelegateTrackingService(firestore: db),
    firestore: db,
  );

  Future<void> start(DelegateTrackingEngine e) async {
    final positionsBefore = geo.positions;
    await pumpStart(
      e.startTrackingSession(delegateId: 'd1'),
      reachedPing: () => geo.positions > positionsBefore,
    );
  }

  test('denied: no request, the session stops (not stuck on)', () async {
    final e = engine();
    await start(e);
    expect(geo.requests, 0);
    expect(geo.streams, 0);
    expect(geo.positions, 0);
    expect(e.isTracking, isFalse);
  });

  test('denied forever: no request, the session stops', () async {
    geo.permission = LocationPermission.deniedForever;
    final e = engine();
    await start(e);
    expect(geo.requests, 0);
    expect(geo.positions, 0);
    expect(e.isTracking, isFalse);
  });

  test('granted after the dialog: the next start opens the stream', () async {
    final e = engine();
    await start(e);
    expect(e.isTracking, isFalse);
    geo.permission = LocationPermission.whileInUse;
    await start(e);
    expect(e.isTracking, isTrue);
    expect(geo.streams, 1);
    expect(geo.requests, 0);
    e.stopTrackingSession();
  });

  test('no permission keeps the TAS-783 hold for the same shift', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    final e = engine();
    await start(e);
    expect(e.isTracking, isFalse);
    expect(DelegateTrackingEngine.debugHoldActive, isTrue);
  });

  test(
    'a stop or a new start while checking: the old check does nothing',
    () async {
      geo.permission = LocationPermission.whileInUse;
      final e = engine();
      unawaited(e.startTrackingSession(delegateId: 'd1'));
      e.stopTrackingSession();
      await pumpEventQueue();
      expect(geo.streams, 0);
      expect(e.isTracking, isFalse);
    },
  );

  test('a ping with the permission gone: no request and no position', () async {
    geo.permission = LocationPermission.whileInUse;
    final e = engine();
    await start(e);
    final before = geo.positions;
    geo.permission = LocationPermission.denied;
    await e.triggerTelemetryPing();
    expect(geo.requests, 0);
    expect(geo.positions, before);
    e.stopTrackingSession();
  });
}
