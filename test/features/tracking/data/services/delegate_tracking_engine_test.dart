import 'dart:async';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

/// The permission answer waits for the test, so a stop can land while
/// start is still awaiting it.
class _SlowPermissionGeolocator extends GeolocatorPlatform {
  final permission = Completer<LocationPermission>();
  int streams = 0;
  int currentPositionCalls = 0;

  @override
  Future<LocationPermission> checkPermission() => permission.future;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streams++;
    return const Stream<Position>.empty();
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    currentPositionCalls++;
    return Completer<Position>().future;
  }
}

// TAS-710 review (Grok Bot 3): a check-out while start awaits the location
// permission must not leave a stream, the shift notification or the
// periodic timer running.
void main() {
  late GeolocatorPlatform original;

  setUp(() {
    original = GeolocatorPlatform.instance;
    WebRuntimePolicy.debugIsWebOverride = false;
  });

  tearDown(() {
    GeolocatorPlatform.instance = original;
    WebRuntimePolicy.debugReset();
  });

  test('stop during start leaves no stream and no timer', () async {
    final geo = _SlowPermissionGeolocator();
    GeolocatorPlatform.instance = geo;
    final engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(
        firestore: FakeFirebaseFirestore(),
      ),
    );

    final start = engine.startTrackingSession(delegateId: 'd1');
    expect(engine.isTracking, isTrue);

    engine.stopTrackingSession();
    geo.permission.complete(LocationPermission.whileInUse);
    await start;

    expect(engine.isTracking, isFalse);
    expect(geo.streams, 0);
    expect(geo.currentPositionCalls, 0);
    expect(engine.hasPositionStream, isFalse);
    expect(engine.hasPeriodicTimer, isFalse);
  });

  test('a start that is not stopped opens the stream', () async {
    final geo = _SlowPermissionGeolocator();
    GeolocatorPlatform.instance = geo;
    final engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(
        firestore: FakeFirebaseFirestore(),
      ),
    );

    unawaited(engine.startTrackingSession(delegateId: 'd1'));
    geo.permission.complete(LocationPermission.whileInUse);
    await pumpEventQueue();

    expect(geo.streams, 1);
    expect(engine.hasPositionStream, isTrue);
    engine.stopTrackingSession();
    expect(engine.hasPositionStream, isFalse);
  });
}
