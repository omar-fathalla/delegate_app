import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

class _Geo extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream<Position>.empty();

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Completer<Position>().future;
}

/// TAS-783: the sync could not read the server's check-in time, so the
/// engine runs on the phone's late time while the doc still holds the last
/// (closed) shift. The hold keeps the engine away from that doc only.
void main() {
  late GeolocatorPlatform original;
  late FakeFirebaseFirestore db;
  late DocumentReference<Map<String, dynamic>> doc;
  late DelegateTrackingEngine engine;

  final lastShift = DateTime.utc(2026, 12, 8, 9);
  final lastOut = lastShift.add(const Duration(hours: 8));
  // The phone's clock is late: the new check-in looks older.
  final captured = lastShift.subtract(const Duration(hours: 2));

  setUp(() async {
    original = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _Geo();
    WebRuntimePolicy.debugIsWebOverride = false;
    DelegateTrackingEngine.debugClearHold();
    db = FakeFirebaseFirestore();
    doc = db.collection('delegate_tracking').doc('d1');
    await doc.set({
      'currentStatus': 'checked_out',
      'checkInTime': Timestamp.fromDate(lastShift),
      'checkOutTime': Timestamp.fromDate(lastOut),
    });
    engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
      firestore: db,
    );
    DelegateTrackingEngine.debugShared = engine;
  });

  tearDown(() {
    engine.stopTrackingSession();
    DelegateTrackingEngine.debugShared = null;
    DelegateTrackingEngine.debugClearHold();
    DelegateTrackingEngine.pendingOfflineCheckIn = null;
    GeolocatorPlatform.instance = original;
    WebRuntimePolicy.debugReset();
  });

  Future<void> start([String id = 'd1']) async {
    unawaited(
      engine.startTrackingSession(delegateId: id, shiftCheckInTime: captured),
    );
    await pumpEventQueue();
  }

  test('a hold set before the engine starts keeps the last shift\'s doc from '
      'stopping it, and stays for the same delegate', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    await start();
    expect(engine.isTracking, isTrue);
    expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(captured), isTrue);
    expect(DelegateTrackingEngine.debugHoldActive, isTrue);
  });

  test(
    'a hold set while the engine runs covers the doc it already saw',
    () async {
      var queued = true;
      DelegateTrackingEngine.pendingOfflineCheckIn = (id) => queued;
      await start();
      DelegateTrackingEngine.holdStaleDoc('d1');
      queued = false;
      // Any other field of the same doc changes: still held.
      await doc.update({'lastUpdated': Timestamp.fromDate(lastOut)});
      await pumpEventQueue();
      expect(engine.isTracking, isTrue);
    },
  );

  test('the hold survives the keeper\'s restart with the late time', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    await start();
    unawaited(
      engine.restartTrackingSession(
        delegateId: 'd1',
        shiftCheckInTime: captured,
      ),
    );
    await pumpEventQueue();
    expect(engine.isTracking, isTrue);
    expect(DelegateTrackingEngine.debugHoldActive, isTrue);
  });

  test('a new checkOutTime on the held doc ends the hold and stops', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    await start();
    await doc.update({
      'checkOutTime': Timestamp.fromDate(lastOut.add(const Duration(hours: 9))),
    });
    await pumpEventQueue();
    expect(engine.isTracking, isFalse);
    expect(DelegateTrackingEngine.debugHoldActive, isFalse);
  });

  test('a doc with a new checkInTime that is closed stops the engine '
      '(TAS-714 / TAS-710)', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    await start();
    final next = lastShift.add(const Duration(hours: 12));
    await doc.set({
      'currentStatus': 'checked_out',
      'checkInTime': Timestamp.fromDate(next),
      'checkOutTime': Timestamp.fromDate(next.add(const Duration(hours: 1))),
    });
    await pumpEventQueue();
    expect(engine.isTracking, isFalse);
  });

  test('any other stop (check-out, logout) ends the hold', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    await start();
    engine.stopTrackingSession();
    expect(DelegateTrackingEngine.debugHoldActive, isFalse);
  });

  test('a session of another delegate ends the hold', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    await start('d2');
    expect(DelegateTrackingEngine.debugHoldActive, isFalse);
  });

  test('an adopt ends the hold', () async {
    DelegateTrackingEngine.holdStaleDoc('d1');
    DelegateTrackingEngine.adoptSharedShiftCheckInTime(
      delegateId: 'd1',
      checkInTime: lastShift.add(const Duration(hours: 12)),
    );
    expect(DelegateTrackingEngine.debugHoldActive, isFalse);
  });

  test('without a hold, the same late start is stopped by the last shift '
      '(the bug the hold covers)', () async {
    await start();
    expect(engine.isTracking, isFalse);
  });
}
