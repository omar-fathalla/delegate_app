import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/services/clock/boot_clock.dart';
import 'package:delegate_app/core/services/trusted_time_service.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:delegate_app/features/attendance/data/models/attendance_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fake_attendance_server.dart';

class _BootClock implements BootClock {
  _BootClock(this.ms);
  int? ms;
  @override
  int? elapsedMs() => ms;
}

void main() {
  late AttendanceRemoteDataSourceImpl dataSource;
  late FakeFirebaseFirestore fakeFirestore;
  // TAS-361: check-in / check-out are written by the server callables only.
  late FakeAttendanceServer server;

  setUp(() {
    fakeFirestore = FakeFirebaseFirestore();
    server = FakeAttendanceServer(fakeFirestore);
    dataSource = AttendanceRemoteDataSourceImpl(
      firestore: fakeFirestore,
      serverApi: server,
    );
  });

  group('supervisor attendance alerts (TAS-71)', () {
    test(
      'check-in writes one supervisor_<company> broadcast with createdBy, no users reads',
      () async {
        dataSource = AttendanceRemoteDataSourceImpl(
          firestore: fakeFirestore,
          auth: MockFirebaseAuth(
            signedIn: true,
            mockUser: MockUser(uid: 'auth_user1'),
          ),
          serverApi: server,
        );
        await dataSource.checkIn(
          'user1',
          10.0,
          20.0,
          companyId: 'company1',
          organizationId: 'org1',
          deviceInfo: 'device1',
          branchId: 'b1',
          branchName: 'branchA',
        );
        // The alert is fire-and-forget; let it finish.
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        final notifs = await fakeFirestore.collection('notifications').get();
        expect(notifs.docs, hasLength(1));
        final n = notifs.docs.single.data();
        expect(n['delegateUid'], 'supervisor_company1');
        expect(n['createdBy'], 'auth_user1');
        expect(n['companyUID'], 'company1');
        expect(n['companyId'], 'company1');
        expect(n['organizationUID'], 'org1');
        expect(n['type'], 'attendance_check_in');
        expect(n['attendanceType'], 'check_in');
        expect(n['targetDelegateId'], 'user1');
        expect(n['senderRole'], 'delegate');
      },
    );

    // TAS-849: the alert's clock came from TrustedTimeService.now (server
    // sync + a Dart Stopwatch that stops in deep sleep), so after the phone
    // slept it said e.g. 12:14 ص for a 10:58 ص check-in.
    for (final type in ['check_in', 'check_out']) {
      test(
        '$type alert shows the real time after the phone slept 2 h',
        () async {
          String clock(DateTime t) {
            final h = t.hour == 0 ? 12 : (t.hour > 12 ? t.hour - 12 : t.hour);
            final p = t.hour < 12 ? 'ص' : 'م';
            return '${h.toString().padLeft(2, '0')}:'
                '${t.minute.toString().padLeft(2, '0')} $p';
          }

          await di.sl.reset();
          addTearDown(di.sl.reset);
          final boot = _BootClock(5 * 3600 * 1000);
          final time = TrustedTimeService(
            firestore: FakeFirebaseFirestore(),
            bootClock: boot,
            autoSync: false,
          );
          addTearDown(time.dispose);
          await time.syncServerTime();
          expect(time.isSynced, isTrue);
          final synced = time.syncPairForTest.baseServerMs;
          di.sl.registerSingleton<TrustedTimeService>(time);

          boot.ms = boot.ms! + 2 * 3600 * 1000; // 2 h of deep sleep
          final real = DateTime.fromMillisecondsSinceEpoch(
            synced + 2 * 3600 * 1000,
          );
          final stale = DateTime.fromMillisecondsSinceEpoch(synced);

          final checkIn = await dataSource.checkIn(
            'user1',
            10.0,
            20.0,
            companyId: 'company1',
            organizationId: 'org1',
            deviceInfo: 'device1',
            branchId: 'b1',
            branchName: 'branchA',
          );
          if (type == 'check_out') {
            await dataSource.checkOut(checkIn.id, 'org1', 10.0, 20.0);
          }
          await Future<void>.delayed(Duration.zero);
          await Future<void>.delayed(Duration.zero);

          final notifs = (await fakeFirestore.collection('notifications').get())
              .docs
              .map((d) => d.data())
              .where((n) => n['attendanceType'] == type)
              .toList();
          expect(notifs, hasLength(1));
          final body = notifs.single['body'] as String;
          expect(body, contains('الساعة ${clock(real)}'));
          expect(body, isNot(contains('الساعة ${clock(stale)}')));
        },
      );
    }

    test('createdBy falls back to the delegate user id without auth', () async {
      await dataSource.checkIn(
        'user1',
        10.0,
        20.0,
        companyId: 'company1',
        organizationId: 'org1',
        deviceInfo: 'device1',
        branchId: 'b1',
        branchName: 'branchA',
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final n = (await fakeFirestore.collection('notifications').get())
          .docs
          .single
          .data();
      expect(n['createdBy'], 'user1');
    });

    test('no company means no alert', () async {
      await dataSource.checkIn(
        'user1',
        10.0,
        20.0,
        companyId: '',
        organizationId: 'org1',
        deviceInfo: 'device1',
        branchId: 'b1',
        branchName: 'branchA',
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        (await fakeFirestore.collection('notifications').get()).docs,
        isEmpty,
      );
    });
  });

  test('checkIn should create a document', () async {
    // Act
    final result = await dataSource.checkIn(
      'user1',
      10.0,
      20.0,
      companyId: 'company1',
      organizationId: 'org1',
      deviceInfo: 'device1',
      branchId: 'b1',
      branchName: 'branchA',
    );

    // Assert
    expect(result, isA<AttendanceModel>());
    expect(result.userId, 'user1');
    expect(result.latitude, 10.0);
    expect(result.longitude, 20.0);
    expect(result.branchName, 'branchA');

    // Verify document creation in fake firestore
    // Verify document creation in fake firestore
    final snapshot = await fakeFirestore
        .collection(kAttendanceCollection)
        .get();
    expect(snapshot.docs.length, 1);
    final doc = snapshot.docs.first;
    expect(doc.data()['delegateId'], 'user1');
    expect(doc.data()['branchName'], 'branchA');
    expect(doc.data()['location']['latitude'], 10.0);
    expect(doc.data()['location']['longitude'], 20.0);
    expect(doc.data()['timestamp'], isNotNull);
    expect(doc.data()['companyId'], 'company1');
    expect(doc.data()['organizationId'], 'org1');
    expect(doc.data()['deviceInfo'], 'device1');
    expect(doc.data()['type'], 'check_in');
  });

  test(
    'checkIn denormalizes delegateName phone companyName personalPhotoURL',
    () async {
      server.uid = 'user_denorm';
      final result = await dataSource.checkIn(
        'user_denorm',
        10.0,
        20.0,
        companyId: 'company1',
        organizationId: 'org1',
        deviceInfo: 'device1',
        branchId: 'b1',
        branchName: 'branchA',
        delegateName: 'أحمد محمد',
        phoneNumber: '01012345678',
        companyName: 'شركة الاختبار',
        personalPhotoURL: 'https://example.com/photo.jpg',
      );
      expect(result.userId, 'user_denorm');
      final doc = await fakeFirestore
          .collection(kAttendanceCollection)
          .doc(result.id)
          .get();
      expect(doc.data()!['delegateName'], 'أحمد محمد');
      expect(doc.data()!['phoneNumber'], '01012345678');
      expect(doc.data()!['companyName'], 'شركة الاختبار');
      expect(doc.data()!['personalPhotoURL'], 'https://example.com/photo.jpg');
    },
  );

  test(
    'checkOut should create a check-out log and stamp checkOutTime on check-in',
    () async {
      // 1. Arrange - perform a check-in first
      final checkInResult = await dataSource.checkIn(
        'user1',
        10.0,
        20.0,
        companyId: 'company1',
        organizationId: 'org1',
        deviceInfo: 'device1',
        branchId: 'b1',
        branchName: 'branchA',
      );

      // 2. Act - perform check-out
      final checkOutResult = await dataSource.checkOut(
        checkInResult.id,
        'org1',
        11.0,
        21.0,
      );

      // 3. Assert - check returned model
      expect(checkOutResult.id, checkInResult.id);
      expect(checkOutResult.checkOutTime, isNotNull);
      expect(
        checkOutResult.latitude,
        10.0,
      ); // Should return check-in lat by current impl

      // 4. Verify - check Firestore logs
      final snapshot = await fakeFirestore
          .collection(kAttendanceCollection)
          .where('type', isEqualTo: 'check_out')
          .get();

      expect(snapshot.docs.length, 1);
      final doc = snapshot.docs.first;
      expect(doc.data()['delegateId'], 'user1');
      expect(doc.data()['relatedCheckInId'], checkInResult.id);
      expect(doc.data()['location']['latitude'], 11.0);
      expect(doc.data()['location']['longitude'], 21.0);

      // 5. Fix2: check-in doc carries denormalized checkout fields
      final checkInDoc = await fakeFirestore
          .collection(kAttendanceCollection)
          .doc(checkInResult.id)
          .get();
      expect(checkInDoc.data()!['checkOutTime'], isNotNull);
      expect(checkInDoc.data()!['checkOutDocId'], doc.id);
      expect(checkInDoc.data()!['checkOutLocation']['latitude'], 11.0);
      expect(checkInDoc.data()!['checkOutLocation']['longitude'], 21.0);
    },
  );

  test('getHistory should return merged check-in/out records', () async {
    // Arrange
    final checkIn = await dataSource.checkIn(
      'user1',
      10.0,
      20.0,
      companyId: 'company1',
      organizationId: 'org1',
      deviceInfo: 'device1',
      branchId: 'b1',
    );
    await dataSource.checkOut(checkIn.id, 'org1', 11.0, 21.0);

    // Act
    final history = await dataSource.getHistory('user1', 'org1');

    // Assert
    expect(history.length, 1);
    expect(history[0].checkOutTime, isNotNull);
  });

  test(
    'findActiveAttendance should return most recent check-in if not checked out',
    () async {
      // Arrange
      await dataSource.checkIn(
        'user1',
        10.0,
        20.0,
        companyId: 'company1',
        organizationId: 'org1',
        deviceInfo: 'device1',
        branchId: 'b1',
      );

      // Act
      final active = await dataSource.findActiveAttendance('user1', 'org1');

      // Assert
      expect(active, isNotNull);
      expect(active!.userId, 'user1');
    },
  );

  test(
    'findActiveAttendance should return null if most recent log is check-out',
    () async {
      // Arrange
      final checkIn = await dataSource.checkIn(
        'user1',
        10.0,
        20.0,
        companyId: 'company1',
        organizationId: 'org1',
        deviceInfo: 'device1',
        branchId: 'b1',
      );
      // Small delay to ensure check-out timestamp is strictly after check-in
      await Future.delayed(const Duration(milliseconds: 10));
      await dataSource.checkOut(checkIn.id, 'org1', 11.0, 21.0);

      // Act
      final active = await dataSource.findActiveAttendance('user1', 'org1');

      // Assert
      expect(active, isNull);
    },
  );

  test(
    'findActiveAttendance returns null when check-in already has checkOutTime',
    () async {
      final checkIn = await dataSource.checkIn(
        'user1',
        10.0,
        20.0,
        companyId: 'company1',
        organizationId: 'org1',
        deviceInfo: 'device1',
        branchId: 'b1',
      );
      // Simulate stamp-only close (no newer check_out log as latest).
      await fakeFirestore
          .collection(kAttendanceCollection)
          .doc(checkIn.id)
          .update({'checkOutTime': Timestamp.now(), 'checkOutDocId': 'out1'});

      final active = await dataSource.findActiveAttendance('user1', 'org1');
      expect(active, isNull);
    },
  );

  group('cross-chain history keeps the branch reference (TAS-248)', () {
    Future<AttendanceModel> checkInAtBranch() => dataSource.checkIn(
      'user1',
      10.0,
      20.0,
      companyId: 'company1',
      organizationId: 'org_b',
      deviceInfo: 'device1',
      branchName: 'فرع تجريبي DEV',
      branchId: 'br_1',
      branchOrganizationUID: 'org_b',
    );

    test(
      'open session loaded with organizationId "" keeps org and branch',
      () async {
        await checkInAtBranch();

        // The attendance tab loads history for all chains with org ''.
        final history = await dataSource.getHistory('user1', '');
        final active = history.singleWhere((a) => a.checkOutTime == null);

        expect(active.organizationId, 'org_b');
        expect(active.branchId, 'br_1');
        expect(active.branchOrganizationUID, 'org_b');
        expect(active.branchName, 'فرع تجريبي DEV');
      },
    );

    test('closed session loaded with organizationId "" keeps branch', () async {
      final checkIn = await checkInAtBranch();
      await dataSource.checkOut(checkIn.id, 'org_b', 11.0, 21.0);

      final history = await dataSource.getHistory('user1', '');
      expect(history.single.organizationId, 'org_b');
      expect(history.single.branchId, 'br_1');
      expect(history.single.branchOrganizationUID, 'org_b');
    });
  });

  // TAS-451 review (Codex 2): the check-out is saved; an old check-in log
  // without location / timestamp must still return a model, not a failure.
  test(
    'checkOut of an old log without location or timestamp still succeeds',
    () async {
      final ref = fakeFirestore
          .collection(kAttendanceCollection)
          .doc('old-log');
      await ref.set({
        'delegateId': 'user1',
        'organizationId': 'org1',
        'type': 'check_in',
        'branchName': 'branchA',
      });
      final result = await dataSource.checkOut('old-log', 'org1', 11.0, 21.0);
      expect(result.id, 'old-log');
      expect(result.checkOutTime, isNotNull);
      final saved = await ref.get();
      expect(saved.data()!['checkOutTime'], isNotNull);
      final outs = await fakeFirestore
          .collection(kAttendanceCollection)
          .where('type', isEqualTo: 'check_out')
          .get();
      expect(outs.docs.length, 1);
    },
  );

  // TAS-467 (Grok on #639): the retry path, a check-out that already landed.
  test(
    'a landed check-out of an old log without timestamp/location returns a model, no new record',
    () async {
      final ref = fakeFirestore
          .collection(kAttendanceCollection)
          .doc('old-log');
      await ref.set({
        'delegateId': 'user1',
        'organizationId': 'org1',
        'type': 'check_in',
        'checkOutTime': Timestamp.now(),
        'checkOutDocId': 'old-log_out',
      });
      final result = await dataSource.checkOut('old-log', 'org1', 11.0, 21.0);
      expect(result.id, 'old-log');
      expect(result.checkInTime, result.checkOutTime);
      final outs = await fakeFirestore
          .collection(kAttendanceCollection)
          .where('type', isEqualTo: 'check_out')
          .get();
      expect(outs.docs, isEmpty);
    },
  );

  test('checkInCoord reads only a map of numbers', () {
    expect(
      checkInCoord({
        'location': {'latitude': 30.1},
      }, 'latitude'),
      30.1,
    );
    expect(
      checkInCoord({'location': const GeoPoint(30, 31)}, 'latitude'),
      isNull,
    );
    expect(
      checkInCoord({
        'location': {'latitude': 'x'},
      }, 'latitude'),
      isNull,
    );
    expect(checkInCoord({}, 'latitude'), isNull);
  });
}
