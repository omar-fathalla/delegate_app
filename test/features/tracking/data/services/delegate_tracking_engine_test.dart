import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/utils/ping_request.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'engine_start_wait.dart';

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

    final start = engine.startTrackingSession(delegateId: 'd1');
    geo.permission.complete(LocationPermission.whileInUse);
    await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);

    expect(geo.streams, 1);
    expect(engine.hasPositionStream, isTrue);
    engine.stopTrackingSession();
    expect(engine.hasPositionStream, isFalse);
  });

  group('TAS-710: shiftClosedOnServer', () {
    final checkIn = DateTime.utc(2026, 12, 6, 9);
    Map<String, dynamic> doc({
      String status = 'checked_out',
      DateTime? docCheckIn,
      DateTime? checkOut,
    }) => {
      'currentStatus': status,
      'checkInTime': ?(docCheckIn == null
          ? null
          : Timestamp.fromDate(docCheckIn)),
      'checkOutTime': ?(checkOut == null ? null : Timestamp.fromDate(checkOut)),
    };
    final later = checkIn.add(const Duration(hours: 8));

    test('this shift checked out on the server closes it', () {
      expect(
        DelegateTrackingEngine.shiftClosedOnServer(
          doc(docCheckIn: checkIn, checkOut: later),
          checkIn,
        ),
        isTrue,
      );
    });

    test('a check-out from an earlier shift does not', () {
      expect(
        DelegateTrackingEngine.shiftClosedOnServer(
          doc(
            docCheckIn: checkIn.subtract(const Duration(hours: 9)),
            checkOut: checkIn.subtract(const Duration(hours: 1)),
          ),
          checkIn,
        ),
        isFalse,
      );
    });

    test('a doc still on the earlier shift does not, even with a late '
        'server stamp (pending check-out, then an offline check-in)', () {
      expect(
        DelegateTrackingEngine.shiftClosedOnServer(
          doc(
            docCheckIn: checkIn.subtract(const Duration(hours: 8)),
            checkOut: checkIn.add(const Duration(minutes: 20)),
          ),
          checkIn,
        ),
        isFalse,
      );
    });

    test(
      'an open session, no stamp yet or no known check-in decide nothing',
      () {
        expect(
          DelegateTrackingEngine.shiftClosedOnServer(
            doc(status: 'inside', docCheckIn: checkIn, checkOut: later),
            checkIn,
          ),
          isFalse,
        );
        expect(
          DelegateTrackingEngine.shiftClosedOnServer(
            doc(docCheckIn: checkIn),
            checkIn,
          ),
          isFalse,
        );
        expect(
          DelegateTrackingEngine.shiftClosedOnServer(
            doc(docCheckIn: checkIn, checkOut: later),
            null,
          ),
          isFalse,
        );
      },
    );
  });

  test('TAS-714: a doc without a usable checkInTime decides nothing', () {
    final checkIn = DateTime.utc(2026, 12, 6, 9);
    final out = Timestamp.fromDate(checkIn.add(const Duration(hours: 8)));
    expect(
      DelegateTrackingEngine.shiftClosedOnServer({
        'currentStatus': 'checked_out',
        'checkOutTime': out,
      }, checkIn),
      isFalse,
    );
    expect(
      DelegateTrackingEngine.shiftClosedOnServer({
        'currentStatus': 'checked_out',
        'checkOutTime': out,
        'checkInTime': '2026-12-06T09:00:00Z',
      }, checkIn),
      isFalse,
    );
  });

  group('TAS-710: the server check-out stops a running session', () {
    final checkIn = DateTime.utc(2026, 12, 6, 9);

    Future<(DelegateTrackingEngine, _SlowPermissionGeolocator)> started(
      Map<String, dynamic> trackingDoc,
    ) async {
      final geo = _SlowPermissionGeolocator();
      GeolocatorPlatform.instance = geo;
      final db = FakeFirebaseFirestore();
      await db.collection('delegate_tracking').doc('d1').set(trackingDoc);
      final engine = DelegateTrackingEngine(
        trackingService: DelegateTrackingService(firestore: db),
        firestore: db,
      );
      final start = engine.startTrackingSession(
        delegateId: 'd1',
        shiftCheckInTime: checkIn,
      );
      geo.permission.complete(LocationPermission.whileInUse);
      await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);
      // The doc's first snapshot (the TAS-710 guard) lands on its own.
      await pumpEventQueue();
      return (engine, geo);
    }

    test('stale history: this shift is checked out, tracking stops', () async {
      final (engine, _) = await started({
        'currentStatus': 'checked_out',
        'checkInTime': Timestamp.fromDate(checkIn),
        'checkOutTime': Timestamp.fromDate(
          checkIn.add(const Duration(hours: 8)),
        ),
      });
      await pumpUntil(() => !engine.isTracking);
      expect(engine.isTracking, isFalse);
      expect(engine.hasPositionStream, isFalse);
      expect(engine.hasPeriodicTimer, isFalse);
    });

    test('a check-out not stamped yet keeps tracking', () async {
      final (engine, _) = await started({
        'currentStatus': 'checked_out',
        'checkInTime': Timestamp.fromDate(checkIn),
      });
      expect(engine.isTracking, isTrue);
      engine.stopTrackingSession();
    });

    test('offline shift after an earlier check-out keeps tracking', () async {
      final (engine, _) = await started({
        'currentStatus': 'checked_out',
        'checkInTime': Timestamp.fromDate(
          checkIn.subtract(const Duration(hours: 8)),
        ),
        'checkOutTime': Timestamp.fromDate(
          checkIn.add(const Duration(minutes: 20)),
        ),
      });
      expect(engine.isTracking, isTrue);
      engine.stopTrackingSession();
    });
  });

  test('TAS-710: a later start with the check-in time arms the guard '
      'on a session the data source started without it', () async {
    final checkIn = DateTime.utc(2026, 12, 6, 9);
    final geo = _SlowPermissionGeolocator();
    GeolocatorPlatform.instance = geo;
    final db = FakeFirebaseFirestore();
    final doc = db.collection('delegate_tracking').doc('d1');
    await doc.set({
      'currentStatus': 'inside',
      'checkInTime': Timestamp.fromDate(checkIn),
    });
    final engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
      firestore: db,
    );

    final start = engine.startTrackingSession(delegateId: 'd1');
    geo.permission.complete(LocationPermission.whileInUse);
    await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);
    await engine.startTrackingSession(
      delegateId: 'd1',
      shiftCheckInTime: checkIn,
    );
    expect(engine.isTracking, isTrue);

    await doc.update({
      'currentStatus': 'checked_out',
      'checkOutTime': Timestamp.fromDate(checkIn.add(const Duration(hours: 8))),
    });
    await pumpEventQueue();
    expect(engine.isTracking, isFalse);
  });

  test('TAS-773: a synced offline check-in hands its server time to the '
      'running session, so the server check-out stops it', () async {
    // The phone's clock at the offline check-in, and the arrival time the
    // server kept instead (the phone's time was not trusted).
    final captured = DateTime.utc(2026, 12, 8, 19, 6);
    final serverKept = captured.add(const Duration(minutes: 30));
    final geo = _SlowPermissionGeolocator();
    GeolocatorPlatform.instance = geo;
    final db = FakeFirebaseFirestore();
    final doc = db.collection('delegate_tracking').doc('d1');
    await doc.set({
      'currentStatus': 'inside',
      'checkInTime': Timestamp.fromDate(serverKept),
    });
    final engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
      firestore: db,
    );
    final start = engine.startTrackingSession(
      delegateId: 'd1',
      shiftCheckInTime: captured,
    );
    geo.permission.complete(LocationPermission.whileInUse);
    await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);

    // Another delegate's sync changes nothing.
    engine.adoptShiftCheckInTime(delegateId: 'd2', checkInTime: serverKept);
    engine.adoptShiftCheckInTime(delegateId: 'd1', checkInTime: serverKept);

    await doc.update({
      'currentStatus': 'checked_out',
      'checkOutTime': Timestamp.fromDate(
        serverKept.add(const Duration(hours: 8)),
      ),
    });
    await pumpEventQueue();
    expect(engine.isTracking, isFalse);
  });

  test('TAS-778: an open doc with a newer server check-in hands the engine '
      'its time, and tracking goes on', () async {
    final captured = DateTime.utc(2026, 12, 8, 19, 6);
    final serverKept = captured.add(const Duration(minutes: 30));
    final geo = _SlowPermissionGeolocator();
    GeolocatorPlatform.instance = geo;
    final db = FakeFirebaseFirestore();
    await db.collection('delegate_tracking').doc('d1').set({
      'currentStatus': 'inside',
      'checkInTime': Timestamp.fromDate(serverKept),
    });
    final engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
      firestore: db,
    );
    final start = engine.startTrackingSession(
      delegateId: 'd1',
      shiftCheckInTime: captured,
    );
    geo.permission.complete(LocationPermission.whileInUse);
    await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);
    expect(engine.isTracking, isTrue);
    expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(serverKept), isTrue);
    engine.stopTrackingSession();
  });

  test('TAS-778 review: a late phone clock and a queued check-in: the last '
      "shift's newer closed doc neither stops the engine nor gives it its "
      'time; the sync then hands it the server time', () async {
    // The last shift on the server, checked out.
    final lastShift = DateTime.utc(2026, 12, 8, 9);
    // The phone's clock is late: the new offline check-in looks older.
    final captured = lastShift.subtract(const Duration(hours: 2));
    var queued = true;
    DelegateTrackingEngine.pendingOfflineCheckIn = (id) => id == 'd1' && queued;
    addTearDown(() => DelegateTrackingEngine.pendingOfflineCheckIn = null);
    final geo = _SlowPermissionGeolocator();
    GeolocatorPlatform.instance = geo;
    final db = FakeFirebaseFirestore();
    final doc = db.collection('delegate_tracking').doc('d1');
    await doc.set({
      'currentStatus': 'checked_out',
      'checkInTime': Timestamp.fromDate(lastShift),
      'checkOutTime': Timestamp.fromDate(
        lastShift.add(const Duration(hours: 8)),
      ),
    });
    final engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
      firestore: db,
    );
    final start = engine.startTrackingSession(
      delegateId: 'd1',
      shiftCheckInTime: captured,
    );
    geo.permission.complete(LocationPermission.whileInUse);
    await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);
    expect(engine.isTracking, isTrue);
    expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(captured), isTrue);

    // The sync: the doc moves to the new shift, the engine takes the
    // server's time, then the check-in leaves the queue.
    final serverKept = lastShift.add(const Duration(hours: 12));
    await doc.set({
      'currentStatus': 'inside',
      'checkInTime': Timestamp.fromDate(serverKept),
    });
    engine.adoptShiftCheckInTime(delegateId: 'd1', checkInTime: serverKept);
    queued = false;
    await pumpEventQueue();
    expect(engine.isTracking, isTrue);
    expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(serverKept), isTrue);

    // The server's check-out of the new shift stops it.
    await doc.update({
      'currentStatus': 'checked_out',
      'checkOutTime': Timestamp.fromDate(
        serverKept.add(const Duration(hours: 8)),
      ),
    });
    await pumpEventQueue();
    expect(engine.isTracking, isFalse);
  });

  // TAS-778: before, the engine never saw this check-out (the doc's newer
  // check-in counted as another shift). It now takes the doc's time.
  test('TAS-778: without adopt, a newer doc check-in is taken and its '
      'check-out stops the engine', () async {
    final captured = DateTime.utc(2026, 12, 8, 19, 6);
    final serverKept = captured.add(const Duration(minutes: 30));
    final geo = _SlowPermissionGeolocator();
    GeolocatorPlatform.instance = geo;
    final db = FakeFirebaseFirestore();
    final doc = db.collection('delegate_tracking').doc('d1');
    await doc.set({
      'currentStatus': 'inside',
      'checkInTime': Timestamp.fromDate(serverKept),
    });
    final engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
      firestore: db,
    );
    final start = engine.startTrackingSession(
      delegateId: 'd1',
      shiftCheckInTime: captured,
    );
    geo.permission.complete(LocationPermission.whileInUse);
    await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);
    await doc.update({
      'currentStatus': 'checked_out',
      'checkOutTime': Timestamp.fromDate(
        serverKept.add(const Duration(hours: 8)),
      ),
    });
    await pumpEventQueue();
    expect(engine.isTracking, isFalse);
  });

  group('TAS-716: decidePingRequest', () {
    final checkIn = DateTime.utc(2026, 12, 7, 9);
    final request = checkIn.add(const Duration(hours: 2));
    final now = request.add(const Duration(seconds: 2));

    PingRequestDecision decide({
      DateTime? requestedAt,
      DateTime? lastSeen,
      DateTime? lastAnsweredAt,
      bool noRequest = false,
    }) => decidePingRequest(
      requestedAt: noRequest ? null : (requestedAt ?? request),
      lastSeen: lastSeen,
      shiftCheckInTime: checkIn,
      lastAnsweredAt: lastAnsweredAt,
      now: now,
    );

    test('a new request in this shift is answered now', () {
      expect(decide(), isA<AnswerPingNow>());
    });

    test('a pending (null) server timestamp is skipped', () {
      expect(decide(noRequest: true), isA<SkipPingRequest>());
    });

    test('the same request seen again (the phone\'s own point) is skipped', () {
      expect(decide(lastSeen: request), isA<SkipPingRequest>());
    });

    test('a request from before this shift\'s check-in is skipped', () {
      expect(
        decide(requestedAt: checkIn.subtract(const Duration(minutes: 1))),
        isA<SkipPingRequest>(),
      );
    });

    test('a newer request within the throttle waits for its end', () {
      final d = decide(
        lastSeen: request.subtract(const Duration(seconds: 10)),
        lastAnsweredAt: now.subtract(const Duration(seconds: 10)),
      );
      expect(d, isA<DeferPingRequest>());
      expect((d as DeferPingRequest).wait, const Duration(seconds: 20));
    });

    test('a newer request after the throttle is answered now', () {
      expect(
        decide(
          lastSeen: request.subtract(const Duration(minutes: 1)),
          lastAnsweredAt: now.subtract(pingRequestThrottle),
        ),
        isA<AnswerPingNow>(),
      );
    });
  });

  group('TAS-716: the phone answers a supervisor ping request once', () {
    final checkIn = DateTime.utc(2026, 12, 7, 9);

    Future<
      (
        DelegateTrackingEngine,
        _SlowPermissionGeolocator,
        DocumentReference<Map<String, dynamic>>,
      )
    >
    started() async {
      final geo = _SlowPermissionGeolocator();
      GeolocatorPlatform.instance = geo;
      final db = FakeFirebaseFirestore();
      final doc = db.collection('delegate_tracking').doc('d1');
      await doc.set({
        'currentStatus': 'inside',
        'checkInTime': Timestamp.fromDate(checkIn),
      });
      final engine = DelegateTrackingEngine(
        trackingService: DelegateTrackingService(firestore: db),
        firestore: db,
      );
      final start = engine.startTrackingSession(
        delegateId: 'd1',
        shiftCheckInTime: checkIn,
      );
      geo.permission.complete(LocationPermission.whileInUse);
      await pumpStart(start, reachedPing: () => geo.currentPositionCalls > 0);
      // The doc's first snapshot (the TAS-710 guard) lands on its own.
      await pumpEventQueue();
      return (engine, geo, doc);
    }

    test(
      'a new request sends one ping; later points do not ping again',
      () async {
        final (engine, geo, doc) = await started();
        final atStart = geo.currentPositionCalls;

        await doc.update({
          'pingRequestedAt': Timestamp.fromDate(
            checkIn.add(const Duration(hours: 1)),
          ),
          'pingRequestedBy': 'sup_1',
        });
        await pumpEventQueue();
        expect(geo.currentPositionCalls, atStart + 1);

        // The phone's own points change the same doc: no loop.
        for (var i = 0; i < 3; i++) {
          await doc.update({'lastUpdated': Timestamp.now(), 'isOnline': true});
          await pumpEventQueue();
        }
        expect(geo.currentPositionCalls, atStart + 1);
        engine.stopTrackingSession();
      },
    );

    test(
      'a second request within the throttle is answered later, not lost',
      () async {
        final (engine, geo, doc) = await started();
        final atStart = geo.currentPositionCalls;
        await doc.update({
          'pingRequestedAt': Timestamp.fromDate(
            checkIn.add(const Duration(hours: 1)),
          ),
        });
        await pumpEventQueue();
        expect(geo.currentPositionCalls, atStart + 1);

        await doc.update({
          'pingRequestedAt': Timestamp.fromDate(
            checkIn.add(const Duration(hours: 1, seconds: 5)),
          ),
        });
        await pumpEventQueue();
        expect(geo.currentPositionCalls, atStart + 1);
        expect(engine.hasDeferredPing, isTrue);

        engine.stopTrackingSession();
        expect(engine.hasDeferredPing, isFalse);
      },
    );

    test('a request from an earlier shift is ignored', () async {
      final (engine, geo, doc) = await started();
      final atStart = geo.currentPositionCalls;
      await doc.update({
        'pingRequestedAt': Timestamp.fromDate(
          checkIn.subtract(const Duration(hours: 3)),
        ),
      });
      await pumpEventQueue();
      expect(geo.currentPositionCalls, atStart);
      engine.stopTrackingSession();
    });

    test('with tracking turned off by the supervisor, no ping', () async {
      final (engine, geo, doc) = await started();
      final atStart = geo.currentPositionCalls;
      await doc.update({
        'isTrackingEnabled': false,
        'pingRequestedAt': Timestamp.fromDate(
          checkIn.add(const Duration(hours: 1)),
        ),
      });
      await pumpEventQueue();
      expect(geo.currentPositionCalls, atStart);
      engine.stopTrackingSession();
    });
  });

  test(
    'TAS-716: the deferred request gets its ping when the throttle ends',
    () {
      fakeAsync((async) {
        final checkIn = DateTime.utc(2026, 12, 7, 9);
        final geo = _SlowPermissionGeolocator();
        GeolocatorPlatform.instance = geo;
        final db = FakeFirebaseFirestore();
        final doc = db.collection('delegate_tracking').doc('d1');
        doc.set({
          'currentStatus': 'inside',
          'checkInTime': Timestamp.fromDate(checkIn),
        });
        async.flushMicrotasks();
        final engine = DelegateTrackingEngine(
          trackingService: DelegateTrackingService(firestore: db),
          firestore: db,
        );
        engine.startTrackingSession(
          delegateId: 'd1',
          shiftCheckInTime: checkIn,
        );
        geo.permission.complete(LocationPermission.whileInUse);
        async.flushMicrotasks();
        final atStart = geo.currentPositionCalls;

        doc.update({
          'pingRequestedAt': Timestamp.fromDate(
            checkIn.add(const Duration(hours: 1)),
          ),
        });
        async.flushMicrotasks();
        expect(geo.currentPositionCalls, atStart + 1);

        async.elapse(const Duration(seconds: 5));
        doc.update({
          'pingRequestedAt': Timestamp.fromDate(
            checkIn.add(const Duration(hours: 1, seconds: 5)),
          ),
        });
        async.flushMicrotasks();
        expect(geo.currentPositionCalls, atStart + 1);
        expect(engine.hasDeferredPing, isTrue);

        async.elapse(pingRequestThrottle);
        expect(geo.currentPositionCalls, atStart + 2);
        expect(engine.hasDeferredPing, isFalse);
        engine.stopTrackingSession();
      });
    },
  );
}
