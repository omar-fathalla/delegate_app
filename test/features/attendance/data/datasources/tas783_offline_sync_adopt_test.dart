import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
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

/// Fails the parts of the sync a test names.
class _FailingDb extends FakeFirebaseFirestore {
  bool failTransaction = false;
  final failCollections = <String>{};

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) {
    if (failTransaction) throw StateError('transaction failed');
    return super.runTransaction(
      transactionHandler,
      timeout: timeout,
      maxAttempts: maxAttempts,
    );
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    if (failCollections.contains(path)) throw StateError('$path failed');
    return super.collection(path);
  }
}

/// TAS-783: an offline check-in reached the server but writing the tracking
/// doc failed part way. The engine still gets the server's time, or, when
/// that time cannot be read, holds the last shift's doc.
void main() {
  late GeolocatorPlatform original;
  late _FailingDb db;
  late AttendanceRemoteDataSourceImpl source;
  late DelegateTrackingEngine engine;

  final now = DateTime.now();
  final lastShift = now.subtract(const Duration(hours: 3));
  final captured = now.subtract(const Duration(hours: 5));
  final serverKept = now.subtract(const Duration(minutes: 20));

  final action = OfflineAttendanceAction(
    id: 'req_1',
    kind: OfflineAttendanceAction.checkInKind,
    delegateId: 'del_1',
    attendanceId: 'req_1',
    lat: 30.0,
    lng: 31.0,
    capturedAtMs: captured.millisecondsSinceEpoch,
    timeTrusted: false,
    checkIn: const {
      'organizationId': 'org_1',
      'companyId': 'comp_1',
      'branchId': 'br_c',
      'branchOrganizationUID': 'org_1',
      'branchName': 'فرع ج',
    },
  );

  setUp(() async {
    original = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _Geo();
    WebRuntimePolicy.debugIsWebOverride = false;
    DelegateTrackingEngine.debugClearHold();
    // The check-in is still queued while it is sent.
    DelegateTrackingEngine.pendingOfflineCheckIn = (_) => true;
    db = _FailingDb();
    source = AttendanceRemoteDataSourceImpl(firestore: db);
    await db
        .collection('organizations')
        .doc('org_1')
        .collection('branches')
        .doc('br_c')
        .set({
          'name': 'فرع ج',
          'location': {'latitude': 30.0, 'longitude': 31.0},
          'geofenceRadius': 150,
        });
    await db.collection('delegate_tracking').doc('del_1').set({
      'currentStatus': 'checked_out',
      'checkInTime': Timestamp.fromDate(lastShift),
      'checkOutTime': Timestamp.fromDate(
        lastShift.add(const Duration(hours: 1)),
      ),
    });
    engine = DelegateTrackingEngine(
      trackingService: DelegateTrackingService(firestore: db),
      firestore: db,
    );
    DelegateTrackingEngine.debugShared = engine;
    unawaited(
      engine.startTrackingSession(
        delegateId: 'del_1',
        shiftCheckInTime: captured,
      ),
    );
    await pumpEventQueue();
    expect(engine.isTracking, isTrue);
  });

  tearDown(() {
    engine.stopTrackingSession();
    DelegateTrackingEngine.debugShared = null;
    DelegateTrackingEngine.debugClearHold();
    DelegateTrackingEngine.pendingOfflineCheckIn = null;
    GeolocatorPlatform.instance = original;
    WebRuntimePolicy.debugReset();
  });

  Future<void> serverLog() => db.collection('attendance_logs').doc('req_1').set(
    {'delegateId': 'del_1', 'timestamp': Timestamp.fromDate(serverKept)},
  );

  test('the tracking transaction fails: the engine still has the server '
      'time', () async {
    await serverLog();
    db.failTransaction = true;
    await source.syncTrackingAfterOfflineCheckIn(action);
    expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(serverKept), isTrue);
    expect(DelegateTrackingEngine.debugHoldActive, isFalse);
  });

  test('the branch read fails: the engine still has the server time', () async {
    await serverLog();
    db.failCollections.add('organizations');
    await source.syncTrackingAfterOfflineCheckIn(action);
    expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(serverKept), isTrue);
  });

  test('no server time: the last shift\'s doc is held, and after the check-in '
      'leaves the queue the engine goes on', () async {
    await source.syncTrackingAfterOfflineCheckIn(action);
    expect(DelegateTrackingEngine.debugHoldActive, isTrue);
    expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(captured), isTrue);
    DelegateTrackingEngine.pendingOfflineCheckIn = (_) => false;
    await db.collection('delegate_tracking').doc('del_1').update({
      'lastUpdated': Timestamp.fromDate(now),
    });
    await pumpEventQueue();
    expect(engine.isTracking, isTrue);
  });

  test('the server time read throws: the doc is held too', () async {
    db.failCollections.add('attendance_logs');
    await source.syncTrackingAfterOfflineCheckIn(action);
    expect(DelegateTrackingEngine.debugHoldActive, isTrue);
  });

  test(
    'a later action waits behind it (adoptTime false): no time, no hold',
    () async {
      await serverLog();
      await source.syncTrackingAfterOfflineCheckIn(action, adoptTime: false);
      expect(engine.debugShiftCheckInTime!.isAtSameMomentAs(captured), isTrue);
      db.failCollections.add('attendance_logs');
      await source.syncTrackingAfterOfflineCheckIn(action, adoptTime: false);
      expect(DelegateTrackingEngine.debugHoldActive, isFalse);
    },
  );
}
