import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/models/delegate_tracking_session_model.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// TAS-529: the staff screen fills tracking sessions without undoing the
/// supervisor's pause in the same shift or clearing the fake-GPS flag; the
/// flag is marked again once per shift; supervisors clear it with an audit
/// log.
void main() {
  setUpAll(() => initializeDateFormatting('ar'));
  final today = DateTime.utc(2026, 12, 6, 7);
  final yesterday = DateTime.utc(2026, 12, 5, 7);

  group('trackingSessionSeedFor', () {
    test('no doc: create', () {
      expect(trackingSessionSeedFor(null, today), TrackingSessionSeed.create);
    });

    test('doc already holds this open check-in: keep', () {
      expect(
        trackingSessionSeedFor({
          'checkInTime': Timestamp.fromDate(today),
        }, today),
        TrackingSessionSeed.keep,
      );
      // Written a few seconds apart on check-in.
      expect(
        trackingSessionSeedFor({
          'checkInTime': Timestamp.fromDate(
            today.subtract(const Duration(seconds: 20)),
          ),
        }, today),
        TrackingSessionSeed.keep,
      );
    });

    test('older shift, checked out, or no check-in time: refresh', () {
      expect(
        trackingSessionSeedFor({
          'checkInTime': Timestamp.fromDate(yesterday),
        }, today),
        TrackingSessionSeed.refresh,
      );
      expect(
        trackingSessionSeedFor({
          'checkInTime': Timestamp.fromDate(today),
          'checkOutTime': Timestamp.fromDate(
            today.add(const Duration(hours: 2)),
          ),
        }, today),
        TrackingSessionSeed.refresh,
      );
      expect(
        trackingSessionSeedFor({'delegateName': 'x'}, today),
        TrackingSessionSeed.refresh,
      );
    });
  });

  group('shouldMarkMockLocation', () {
    DelegateTrackingSession s({
      required bool flag,
      DateTime? at,
      DateTime? checkIn,
      DateTime? serverNow,
    }) => DelegateTrackingSession(
      delegateId: 'd',
      delegateName: 'n',
      delegatePhone: '',
      companyId: 'c',
      organizationId: 'o',
      branchId: 'b',
      branchName: 'b',
      branchLat: 0,
      branchLng: 0,
      geofenceRadius: 100,
      isTrackingEnabled: true,
      currentStatus: TrackingStatus.insideZone,
      currentDistanceMeters: 0,
      lastUpdated: serverNow ?? today,
      checkInTime: checkIn ?? today,
      isMockLocationDetected: flag,
      mockDetectedAt: at,
    );

    test(
      'no flag: mark',
      () => expect(shouldMarkMockLocation(s(flag: false)), isTrue),
    );
    test('flag from an older shift or with no time: mark again', () {
      expect(shouldMarkMockLocation(s(flag: true, at: yesterday)), isTrue);
      expect(shouldMarkMockLocation(s(flag: true)), isTrue);
    });
    test('flag already marked this shift: no second alert', () {
      expect(
        shouldMarkMockLocation(
          s(flag: true, at: today.add(const Duration(minutes: 5))),
        ),
        isFalse,
      );
    });
    test('phone clock ahead of the server: one alert, not one per point', () {
      // Check-in time from a phone 2 hours ahead; the flag was just marked
      // by the server, so it is still "before the check-in".
      final serverNow = today.add(const Duration(minutes: 1));
      expect(
        shouldMarkMockLocation(
          s(
            flag: true,
            at: today,
            checkIn: today.add(const Duration(hours: 2)),
            serverNow: serverNow,
          ),
        ),
        isFalse,
      );
      // Under a minute of clock difference is not a new shift either.
      expect(
        shouldMarkMockLocation(
          s(
            flag: true,
            at: yesterday,
            checkIn: yesterday.add(const Duration(seconds: 30)),
          ),
        ),
        isFalse,
      );
    });
  });

  group('initializeTrackingSession / clearMockLocationFlag', () {
    late FakeFirebaseFirestore db;
    late DelegateTrackingService service;
    DocumentReference<Map<String, dynamic>> doc() =>
        db.collection('delegate_tracking').doc('del_1');

    Future<void> init(DateTime checkIn) => service.initializeTrackingSession(
      delegateId: 'del_1',
      delegateName: 'اسم جديد',
      delegatePhone: '01000000000',
      companyId: 'comp_1',
      organizationId: 'org_1',
      branchId: 'br_1',
      branchName: 'فرع',
      branchLat: 30,
      branchLng: 31,
      geofenceRadius: 100,
      currentLat: 30,
      currentLng: 31,
      checkInTime: checkIn,
    );

    Map<String, dynamic> existing(DateTime checkIn, {DateTime? checkOut}) => {
      'delegateId': 'del_1',
      'delegateName': 'اسم قديم',
      'companyId': 'comp_1',
      'organizationId': 'org_1',
      'branchName': 'فرع قديم',
      'isTrackingEnabled': false,
      'isMockLocationDetected': true,
      'mockDetectedAt': Timestamp.fromDate(
        checkIn.add(const Duration(minutes: 10)),
      ),
      'currentStatus': checkOut == null ? 'outside' : 'checked_out',
      'checkInTime': Timestamp.fromDate(checkIn),
      'checkOutTime': ?(checkOut == null ? null : Timestamp.fromDate(checkOut)),
    };

    setUp(() {
      db = FakeFirebaseFirestore();
      service = DelegateTrackingService(
        firestore: db,
        auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'hr_1')),
      );
    });

    test('no doc: created with tracking on and no flag', () async {
      await init(today);
      final d = (await doc().get()).data()!;
      expect(d['isTrackingEnabled'], isTrue);
      expect(d['isMockLocationDetected'], isFalse);
      expect(d['delegateName'], 'اسم جديد');
    });

    test(
      'same shift: the pause and the flag stay, only names change',
      () async {
        await doc().set(existing(today));
        await init(today);
        final d = (await doc().get()).data()!;
        expect(d['isTrackingEnabled'], isFalse);
        expect(d['isMockLocationDetected'], isTrue);
        expect(d['currentStatus'], 'outside');
        expect(d['branchName'], 'فرع قديم');
        expect(d['delegateName'], 'اسم جديد');
        expect(
          await doc().collection('breadcrumbs').get().then((s) => s.docs),
          isEmpty,
        );
      },
    );

    test('older shift: new session, the pause and the flag kept', () async {
      // The pause lasts until the supervisor resumes it (TAS-707 decision).
      await doc().set(
        existing(yesterday, checkOut: yesterday.add(const Duration(hours: 8))),
      );
      await init(today);
      final d = (await doc().get()).data()!;
      expect(d['isTrackingEnabled'], isFalse);
      expect(d['isMockLocationDetected'], isTrue);
      expect(d.containsKey('checkOutTime'), isFalse);
      expect((d['checkInTime'] as Timestamp).toDate().toUtc(), today);
      expect(d['branchName'], 'فرع');
    });

    // TAS-713: the alert itself is the server's (onDelegateTrackingWritten),
    // fired by this new mockDetectedAt.
    test(
      'a new shift with an old flag marks it again (new mockDetectedAt)',
      () async {
        await doc().set({
          ...existing(yesterday),
          'isTrackingEnabled': true,
          'checkInTime': Timestamp.fromDate(today),
          'lastUpdated': Timestamp.fromDate(today),
          'mockDetectedAt': Timestamp.fromDate(yesterday),
        });
        await service.updateLocationAndCheckGeofence(
          delegateId: 'del_1',
          currentLat: 30,
          currentLng: 31,
          isMocked: true,
        );
        expect((await db.collection('notifications').get()).docs, isEmpty);
        final at = (await doc().get()).data()!['mockDetectedAt'] as Timestamp;
        expect(at.toDate().isAfter(today), isTrue);
      },
    );

    test('same shift, flag already marked: no second alert', () async {
      await doc().set({
        ...existing(today),
        'isTrackingEnabled': true,
        'lastUpdated': Timestamp.fromDate(today),
      });
      await service.updateLocationAndCheckGeofence(
        delegateId: 'del_1',
        currentLat: 30,
        currentLng: 31,
        isMocked: true,
      );
      expect((await db.collection('notifications').get()).docs, isEmpty);
    });

    test('supervisor clears the flag and an audit log is written', () async {
      await doc().set(
        DelegateTrackingSessionModel.fromJson(existing(today), 'del_1').toJson()
          ..['isMockLocationDetected'] = true,
      );
      await service.clearMockLocationFlag(
        delegateId: 'del_1',
        supervisorId: 'hr_1',
        supervisorName: 'HR',
      );
      final d = (await doc().get()).data()!;
      expect(d['isMockLocationDetected'], isFalse);
      expect(d['mockClearedBy'], 'hr_1');
      final logs = (await db.collection('security_audit_logs').get()).docs;
      expect(logs.single.data()['action'], 'clear_mock_location_flag');
      expect(logs.single.data()['delegateId'], 'del_1');
    });

    test('clearing a deleted doc does not make a partial doc', () async {
      await expectLater(
        service.clearMockLocationFlag(
          delegateId: 'del_1',
          supervisorId: 'hr_1',
          supervisorName: 'HR',
        ),
        throwsA(anything),
      );
      expect((await doc().get()).exists, isFalse);
      expect((await db.collection('security_audit_logs').get()).docs, isEmpty);
    });

    test('offline point (no server transaction): no flag write', () async {
      await doc().set({
        ...existing(yesterday),
        'isTrackingEnabled': true,
        'isMockLocationDetected': false,
        'checkInTime': Timestamp.fromDate(today),
        'lastUpdated': Timestamp.fromDate(today),
      });
      service.debugBeforeStatusTransaction = () async =>
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
          );
      for (var i = 0; i < 3; i++) {
        await service.updateLocationAndCheckGeofence(
          delegateId: 'del_1',
          currentLat: 30,
          currentLng: 31,
          isMocked: true,
        );
      }
      expect((await db.collection('notifications').get()).docs, isEmpty);
      expect((await doc().get()).data()!['isMockLocationDetected'], isFalse);
      // Back online: one flag write (the server alerts on it), then the
      // next points leave mockDetectedAt alone.
      service.debugBeforeStatusTransaction = null;
      Timestamp? firstMark;
      for (var i = 0; i < 3; i++) {
        await service.updateLocationAndCheckGeofence(
          delegateId: 'del_1',
          currentLat: 30,
          currentLng: 31,
          isMocked: true,
        );
        final at = (await doc().get()).data()!['mockDetectedAt'] as Timestamp?;
        expect(at, isNotNull);
        firstMark ??= at;
        expect(at, firstMark, reason: 'one mark per shift');
      }
      expect((await doc().get()).data()!['isMockLocationDetected'], isTrue);
      expect((await db.collection('notifications').get()).docs, isEmpty);
    });
  });
}
