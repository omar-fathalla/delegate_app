import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_sync_outcome.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/messages/delegate_problem.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_local_data_source.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:delegate_app/features/attendance/data/models/attendance_model.dart';
import 'package:delegate_app/core/models/pagination_response.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/attendance/attendance_branch_resolve.dart';
import 'package:delegate_app/features/attendance/data/offline_rejections.dart';
import 'package:delegate_app/features/attendance/data/repositories/attendance_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/core/services/trusted_time_anchor.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_server_api.dart';
import 'package:delegate_app/features/attendance/data/datasources/offline_branch_cache.dart';
import 'package:delegate_app/features/attendance/domain/attendance_action_messages.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';

// --- Mock Remote Data Source ---
class MockAttendanceRemoteDataSource implements AttendanceRemoteDataSource {
  Future<AttendanceModel> Function(
    String,
    double,
    double, {
    required String companyId,
    required String organizationId,
    required String deviceInfo,
    String? branchName,
    String? branchId,
    String? branchOrganizationUID,
    String? delegateName,
    String? phoneNumber,
    String? companyName,
    String? personalPhotoURL,
  })?
  checkInStub;
  Future<AttendanceModel> Function(String, String, double, double)?
  checkOutStub;
  Future<List<AttendanceModel>> Function(String, String)? getHistoryStub;
  Future<PaginationResponse<AttendanceModel>> Function(
    String,
    String, {
    int limit,
    DocumentSnapshot? startAfter,
  })?
  getHistoryPaginatedStub;
  Future<AttendanceModel?> Function(String, String)? findActiveAttendanceStub;
  Future<void> Function(OfflineAttendanceAction)? sendOfflineActionStub;
  final List<bool> adoptTimes = [];
  final List<OfflineAttendanceAction> sentOffline = [];
  Future<Map<String, dynamic>?> Function(String)? getBranchByNameStub;
  Future<ResolvedBranchDocument?> Function({
    String? branchId,
    String? organizationUID,
    String? branchName,
  })?
  resolveBranchStub;
  Future<void> Function({
    required String branchName,
    required double latitude,
    required double longitude,
    required double geofenceRadius,
    String? branchId,
    String? organizationUID,
  })?
  saveBranchStub;

  int getHistoryCallCount = 0;
  int syncCallCount = 0;
  Map<String, dynamic>? lastQrProof;

  @override
  Future<AttendanceModel> checkIn(
    String userId,
    double lat,
    double long, {
    required String companyId,
    required String organizationId,
    required String deviceInfo,
    String? branchName,
    String? branchId,
    String? branchOrganizationUID,
    String? delegateName,
    String? phoneNumber,
    String? companyName,
    String? personalPhotoURL,
    Map<String, dynamic>? qrProof,
  }) {
    lastQrProof = qrProof;
    if (checkInStub != null) {
      return checkInStub!(
        userId,
        lat,
        long,
        companyId: companyId,
        organizationId: organizationId,
        deviceInfo: deviceInfo,
        branchName: branchName,
        branchId: branchId,
        branchOrganizationUID: branchOrganizationUID,
        delegateName: delegateName,
        phoneNumber: phoneNumber,
        companyName: companyName,
        personalPhotoURL: personalPhotoURL,
      );
    }
    throw UnimplementedError();
  }

  @override
  Future<AttendanceModel> checkOut(
    String attendanceId,
    String organizationId,
    double lat,
    double long,
  ) {
    if (checkOutStub != null) {
      return checkOutStub!(attendanceId, organizationId, lat, long);
    }
    throw UnimplementedError();
  }

  @override
  Future<List<AttendanceModel>> getHistory(
    String userId,
    String organizationId, {
    String? nationalityID,
    String? phoneNumber,
  }) {
    getHistoryCallCount++;
    if (getHistoryStub != null) return getHistoryStub!(userId, organizationId);
    throw UnimplementedError();
  }

  @override
  Future<List<AttendanceModel>> getHistoryForMonth(
    String userId, {
    required DateTime month,
    String? nationalityID,
    String? phoneNumber,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<PaginationResponse<AttendanceModel>> getHistoryPaginated(
    String userId,
    String organizationId, {
    int limit = 20,
    String? nationalityID,
    String? phoneNumber,
    DocumentSnapshot? startAfter,
  }) {
    if (getHistoryPaginatedStub != null) {
      return getHistoryPaginatedStub!(
        userId,
        organizationId,
        limit: limit,
        startAfter: startAfter,
      );
    }
    throw UnimplementedError();
  }

  @override
  Future<List<AttendanceModel>> getRecentSessionsAcrossOrgs(
    String userId, {
    String? nationalityID,
    String? phoneNumber,
    int limit = 6,
  }) async => [];

  @override
  Future<AttendanceModel?> findActiveAttendance(
    String userId,
    String organizationId,
  ) {
    if (findActiveAttendanceStub != null) {
      return findActiveAttendanceStub!(userId, organizationId);
    }
    throw UnimplementedError();
  }

  @override
  Future<DateTime?> repairTrackingForOpenShift({
    required String delegateId,
    required String attendanceId,
  }) async => null;

  @override
  Future<void> sendOfflineAction(
    OfflineAttendanceAction action, {
    bool adoptTime = true,
  }) async {
    adoptTimes.add(adoptTime);
    syncCallCount++;
    if (sendOfflineActionStub != null) await sendOfflineActionStub!(action);
    sentOffline.add(action);
  }

  @override
  Future<Map<String, dynamic>?> getBranchByName(String branchName) {
    if (getBranchByNameStub != null) return getBranchByNameStub!(branchName);
    throw UnimplementedError();
  }

  @override
  Future<ResolvedBranchDocument?> resolveBranch({
    String? branchId,
    String? organizationUID,
    String? branchName,
  }) {
    if (resolveBranchStub != null) {
      return resolveBranchStub!(
        branchId: branchId,
        organizationUID: organizationUID,
        branchName: branchName,
      );
    }
    throw UnimplementedError();
  }

  @override
  Future<void> saveBranch({
    required String branchName,
    required double latitude,
    required double longitude,
    required double geofenceRadius,
    String? branchId,
    String? organizationUID,
  }) {
    if (saveBranchStub != null) {
      return saveBranchStub!(
        branchName: branchName,
        latitude: latitude,
        longitude: longitude,
        geofenceRadius: geofenceRadius,
      );
    }
    throw UnimplementedError();
  }

  @override
  Stream<AttendanceModel?> streamActiveAttendance(
    String userId,
    String organizationId,
  ) {
    return const Stream.empty();
  }
}

// --- Mock Local Data Source ---
class MockAttendanceLocalDataSource implements AttendanceLocalDataSource {
  List<AttendanceModel> history = [];
  int cacheCallCount = 0;
  int overwriteCallCount = 0;

  @override
  Future<void> cacheAttendance(
    AttendanceModel attendanceToCache, [
    String? organizationId,
    String? userId,
  ]) async {
    cacheCallCount++;
    history.add(attendanceToCache);
  }

  @override
  Future<List<AttendanceModel>> getLastAttendanceHistory([
    String? organizationId,
    String? userId,
  ]) async {
    return history;
  }

  @override
  Future<void> updateAttendance(
    AttendanceModel attendanceToUpdate, [
    String? organizationId,
    String? userId,
  ]) async {
    final index = history.indexWhere((e) => e.id == attendanceToUpdate.id);
    if (index != -1) history[index] = attendanceToUpdate;
  }

  @override
  Future<void> overwriteHistory(
    List<AttendanceModel> newHistory, [
    String? organizationId,
    String? userId,
  ]) async {
    overwriteCallCount++;
    history = List.from(newHistory);
  }

  @override
  Future<void> clearAttendanceCache([String? userId]) async {
    history.clear();
  }
}

void main() {
  late AttendanceRepositoryImpl repository;
  late MockAttendanceRemoteDataSource mockRemote;
  late MockAttendanceLocalDataSource mockLocal;
  late AttendanceOfflineQueueImpl mockQueue;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    mockRemote = MockAttendanceRemoteDataSource();
    mockLocal = MockAttendanceLocalDataSource();
    mockQueue = AttendanceOfflineQueueImpl(
      sharedPreferences: await SharedPreferences.getInstance(),
    );
    repository = AttendanceRepositoryImpl(
      remoteDataSource: mockRemote,
      localDataSource: mockLocal,
      offlineQueue: mockQueue,
    );
  });

  final tCheckInTime = DateTime(2024, 6, 15, 9, 0);
  final tAttendance = AttendanceModel(
    id: 'a1',
    userId: 'u1',
    organizationId: 'org1',
    checkInTime: tCheckInTime,
    latitude: 30.0444,
    longitude: 31.2357,
    branchName: 'الفرع الرئيسي',
  );

  group('getHistory', () {
    test('should return history from remote on success', () async {
      mockRemote.getHistoryStub = (userId, orgId) async => [tAttendance];

      final result = await repository.getHistory('u1', 'org1');

      expect(mockRemote.getHistoryCallCount, 1);
      result.fold((failure) => fail('Should have returned Right'), (history) {
        expect(history.length, 1);
        expect(history.first.id, 'a1');
      });
    });

    test('should cache remote history locally', () async {
      mockRemote.getHistoryStub = (userId, orgId) async => [tAttendance];

      await repository.getHistory('u1', 'org1');

      expect(mockLocal.overwriteCallCount, 1);
    });
  });

  group('syncPendingAttendance', () {
    test('nothing queued: nothing sent', () async {
      final result = await repository.syncPendingAttendance(userId: 'u1');

      expect(result, equals(const Right(AttendanceSyncOutcome.nothing)));
      expect(mockRemote.syncCallCount, 0);
    });

    test('no user: nothing sent', () async {
      final result = await repository.syncPendingAttendance();
      expect(result, equals(const Right(AttendanceSyncOutcome.nothing)));
      expect(mockRemote.syncCallCount, 0);
    });
  });

  group('findActiveAttendance', () {
    test('should return attendance when found', () async {
      mockRemote.findActiveAttendanceStub = (userId, orgId) async =>
          tAttendance;

      final result = await repository.findActiveAttendance('u1', 'org1');

      result.fold(
        (failure) => fail('Should have returned Right'),
        (attendance) => expect(attendance, equals(tAttendance)),
      );
    });

    test('should return Right(null) when no active attendance', () async {
      mockRemote.findActiveAttendanceStub = (userId, orgId) async => null;

      final result = await repository.findActiveAttendance('u1', 'org1');

      result.fold(
        (failure) => fail('Should have returned Right'),
        (attendance) => expect(attendance, isNull),
      );
    });
  });

  group('saveBranch', () {
    test('should return Right(null) on success', () async {
      mockRemote.saveBranchStub =
          ({
            required String branchName,
            required double latitude,
            required double longitude,
            required double geofenceRadius,
            String? branchId,
            String? organizationUID,
          }) async {};

      final result = await repository.saveBranch(
        branchName: 'فرع جديد',
        latitude: 30.0,
        longitude: 31.0,
        geofenceRadius: 200.0,
      );

      expect(result, equals(const Right(null)));
    });

    test(
      'should return Left(Failure) when data source throws Failure',
      () async {
        const tFailure = ServerFailure('Save failed');
        mockRemote.saveBranchStub =
            ({
              required String branchName,
              required double latitude,
              required double longitude,
              required double geofenceRadius,
              String? branchId,
              String? organizationUID,
            }) => throw tFailure;

        final result = await repository.saveBranch(
          branchName: 'فرع جديد',
          latitude: 30.0,
          longitude: 31.0,
          geofenceRadius: 200.0,
        );

        expect(result, equals(const Left(tFailure)));
      },
    );
  });

  // TAS-333: two chains with a branch at the same place. The QR check-in
  // checks and records the scanned branch only.
  group('checkIn with a scanned QR branch (TAS-333)', () {
    const ownOrg = 'seed-fake-tas112-org';
    const foreignOrg = 'seed-fake-hr-org';
    Map<String, dynamic> branchDoc(String org, String name, num radius) => {
      'branchName': name,
      'organizationUID': org,
      'latitude': 30.1001,
      'longitude': 31.2001,
      'geofenceRadius': radius,
    };

    late List<Map<String, String?>> resolveCalls;
    late Map<String, String?> written;

    void stubBranches({required num ownRadius}) {
      resolveCalls = [];
      mockRemote.resolveBranchStub =
          ({
            String? branchId,
            String? organizationUID,
            String? branchName,
          }) async {
            resolveCalls.add({'id': branchId, 'org': organizationUID});
            if (branchId == 'seed-fake-tas112-br-qr' &&
                organizationUID == ownOrg) {
              return ResolvedBranchDocument(
                documentId: branchId!,
                data: branchDoc(ownOrg, 'Fake Branch QR', ownRadius),
              );
            }
            if (branchId == 'seed-fake-br-alpha' &&
                organizationUID == foreignOrg) {
              return ResolvedBranchDocument(
                documentId: branchId!,
                data: branchDoc(foreignOrg, 'Fake Branch Alpha', 100),
              );
            }
            return null;
          };
      mockRemote.checkInStub =
          (
            String userId,
            double lat,
            double long, {
            required String companyId,
            required String organizationId,
            required String deviceInfo,
            String? branchName,
            String? branchId,
            String? branchOrganizationUID,
            String? delegateName,
            String? phoneNumber,
            String? companyName,
            String? personalPhotoURL,
            Map<String, dynamic>? qrProof,
          }) async {
            written = {
              'organizationId': organizationId,
              'branchId': branchId,
              'branchOrganizationUID': branchOrganizationUID,
              'branchName': branchName,
            };
            return AttendanceModel(
              id: 'log1',
              userId: userId,
              organizationId: organizationId,
              checkInTime: DateTime(2026, 11, 25, 9),
              latitude: lat,
              longitude: long,
              branchName: branchName,
              branchId: branchId,
              branchOrganizationUID: branchOrganizationUID,
            );
          };
    }

    // ~200 m north of both branches: outside Alpha (150), inside 300 + 50.
    Future<Either<Failure, dynamic>> scanOwnQr() => repository.checkIn(
      'seed-fake-tas320-pro',
      30.1019,
      31.2001,
      companyId: 'seed-fake-tas112-co',
      organizationId: ownOrg,
      deviceInfo: 'test',
      branchName: 'Fake Branch QR',
      branchId: 'seed-fake-tas112-br-qr',
      branchOrganizationUID: ownOrg,
    );

    test('records the scanned branch and checks its own radius', () async {
      stubBranches(ownRadius: 300);
      final result = await scanOwnQr();
      expect(result.isRight(), isTrue, reason: '$result');
      expect(resolveCalls, [
        {'id': 'seed-fake-tas112-br-qr', 'org': ownOrg},
      ]);
      expect(written, {
        'organizationId': ownOrg,
        'branchId': 'seed-fake-tas112-br-qr',
        'branchOrganizationUID': ownOrg,
        'branchName': 'Fake Branch QR',
      });
    });

    test('out of range message uses the scanned branch radius', () async {
      stubBranches(ownRadius: 120);
      final result = await scanOwnQr();
      result.fold(
        (f) => expect(f.message, contains('170')),
        (_) => fail('should be out of range'),
      );
      expect(resolveCalls.single['id'], 'seed-fake-tas112-br-qr');
    });

    // TAS-1151: a QR printed before the branch id has the branch name only.
    group('old printed QR, name only', () {
      Future<Either<Failure, dynamic>> scan(String name, {String? id}) =>
          repository.checkIn(
            'seed-fake-tas320-pro',
            30.1002,
            31.2001,
            companyId: 'seed-fake-tas112-co',
            organizationId: ownOrg,
            deviceInfo: 'test',
            branchName: name,
            branchId: id,
            branchOrganizationUID: ownOrg,
            qrProof: const {'legacy': true},
          );

      void stubByName() {
        stubBranches(ownRadius: 100);
        mockRemote.resolveBranchStub =
            ({branchId, organizationUID, branchName}) async =>
                branchName == 'Fake Branch QR' && organizationUID == ownOrg
                ? ResolvedBranchDocument(
                    documentId: 'seed-fake-tas112-br-qr',
                    data: branchDoc(ownOrg, 'Fake Branch QR', 100),
                  )
                : null;
      }

      for (final id in [null, '', ' ']) {
        test('id "$id": sends the id found by name, QR untouched', () async {
          stubByName();
          final result = await scan('Fake Branch QR', id: id);
          expect(result.isRight(), isTrue, reason: '$result');
          expect(written['branchId'], 'seed-fake-tas112-br-qr');
          expect(written['branchName'], 'Fake Branch QR');
          expect(mockRemote.lastQrProof, {'legacy': true});
        });
      }

      test('an unknown name is still refused', () async {
        stubByName();
        final failure = (await scan(
          'No such branch',
        )).fold((f) => f, (_) => null);
        expect(
          (failure! as DelegateProblemFailure).problem,
          DelegateMessage.notBranchCode,
        );
      });
    });
  });

  // --- TAS-363: attendance without network ---
  group('offline (TAS-363)', () {
    late SharedPreferences prefs;
    late OfflineBranchCache branchCache;
    late bool online;
    late OfflineTimeCapture time;
    late AttendanceRepositoryImpl offlineRepo;
    var ids = 0;

    setUp(() async {
      prefs = await SharedPreferences.getInstance();
      branchCache = OfflineBranchCache(prefs);
      await branchCache.saveAll('org1', const [
        Branch(
          id: 'b1',
          branchName: 'فرع تجريبي',
          latitude: 30.0444,
          longitude: 31.2357,
          geofenceRadius: 100,
          organizationUID: 'org1',
        ),
      ]);
      online = false;
      ids = 0;
      time = OfflineTimeCapture(
        atMs: DateTime(2026, 11, 28, 9).millisecondsSinceEpoch,
        trusted: true,
        syncedAtMs: DateTime(2026, 11, 28, 7).millisecondsSinceEpoch,
      );
      offlineRepo = AttendanceRepositoryImpl(
        remoteDataSource: mockRemote,
        localDataSource: mockLocal,
        offlineQueue: mockQueue,
        branchCache: branchCache,
        captureTime: () => time,
        hasConnection: () async => online,
        newId: () => 'key-${++ids}-0000',
      );
    });

    Future<Either<Failure, Attendance>> checkIn({
      double lat = 30.0449,
      String? branchId = 'b1',
      String? branchName = 'فرع تجريبي',
      Map<String, dynamic>? qrProof,
    }) => offlineRepo.checkIn(
      'u1',
      lat,
      31.2357,
      companyId: 'c1',
      organizationId: 'org1',
      deviceInfo: 'test',
      branchName: branchName,
      branchId: branchId,
      branchOrganizationUID: 'org1',
      qrProof: qrProof,
    );

    // --- TAS-422: the scanned QR is kept on every offline path ---
    const qr = {
      'v': 2,
      'branchId': 'b1',
      'organizationUID': 'org1',
      'qrVersion': 3,
      'sig': 'fake-sig',
    };

    test('QR mode, no network: the queued check-in sends the QR', () async {
      expect((await checkIn(qrProof: qr)).isRight(), isTrue);
      expect(mockQueue.pending('u1').single.toCallableData()['qr'], qr);
    });

    test('geofence mode, no network: no qr is sent', () async {
      expect((await checkIn()).isRight(), isTrue);
      expect(
        mockQueue.pending('u1').single.toCallableData().containsKey('qr'),
        isFalse,
      );
    });

    test(
      'QR mode, network but a check-in still queued: the new one keeps the QR',
      () async {
        await checkIn();
        await offlineRepo.checkOut(
          'key-1-0000',
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        online = true;
        mockRemote.sendOfflineActionStub = (a) async =>
            throw const AttendanceServerUncertain();
        expect((await checkIn(qrProof: qr)).isRight(), isTrue);
        final queued = mockQueue.pending('u1');
        expect(queued.map((a) => a.id), [
          'key-1-0000',
          'key-1-0000_out',
          'key-2-0000',
        ]);
        expect(queued.last.toCallableData()['qr'], qr);
      },
    );

    test(
      'QR mode, server not reached (kCheckInOfflineMessage): saved with the QR',
      () async {
        online = true;
        mockRemote.checkInStub =
            (
              userId,
              lat,
              long, {
              required companyId,
              required organizationId,
              required deviceInfo,
              branchName,
              branchId,
              branchOrganizationUID,
              delegateName,
              phoneNumber,
              companyName,
              personalPhotoURL,
            }) async =>
                throw const AttendanceOfflineFailure(kCheckInOfflineMessage);
        // No branch name: skips the online geofence lookup (QR mode sends
        // the branch id), so the remote call is what fails.
        final result = await checkIn(branchName: null, qrProof: qr);
        expect(result.isRight(), isTrue, reason: '$result');
        expect(mockQueue.pending('u1').single.toCallableData()['qr'], qr);
      },
    );

    test(
      'check-in without network is saved on the phone with the trusted time',
      () async {
        final result = await checkIn();
        final a = result.getOrElse(() => throw 'left: $result');
        expect(a.isSynced, isFalse);
        expect(a.id, 'key-1-0000');
        expect(a.checkInTime, time.at);
        final queued = mockQueue.pending('u1').single;
        expect(queued.isCheckIn, isTrue);
        expect(queued.timeTrusted, isTrue);
        expect(queued.checkIn['branchId'], 'b1');
        expect(mockRemote.syncCallCount, 0);
      },
    );

    test(
      'a branch found by name gets its id from the saved coordinates',
      () async {
        final result = await checkIn(branchId: null);
        expect(result.isRight(), isTrue);
        expect(mockQueue.pending('u1').single.checkIn['branchId'], 'b1');
      },
    );

    test('outside the saved branch: refused, nothing queued', () async {
      final result = await checkIn(lat: 30.06);
      expect(result.isLeft(), isTrue);
      // TAS-589: typed like the online refusal (same screen message).
      final failure = result.fold((f) => f, (_) => null);
      expect(failure, isA<GeofenceOutsideFailure>());
      expect((failure! as GeofenceOutsideFailure).distanceMeters, isNotNull);
      expect(mockQueue.pendingCount('u1'), 0);
    });

    test(
      'branch never seen with network: clear message, nothing queued',
      () async {
        final result = await offlineRepo.checkIn(
          'u1',
          30.0449,
          31.2357,
          companyId: 'c1',
          organizationId: 'org1',
          deviceInfo: 'test',
          branchName: 'فرع تاني',
          branchId: 'b9',
          branchOrganizationUID: 'org1',
        );
        // TAS-589: a message that stays on screen, not a snackbar.
        final failure = result.fold((f) => f, (_) => null);
        expect(failure, isA<DelegateProblemFailure>());
        expect(
          (failure! as DelegateProblemFailure).problem,
          DelegateMessage.offlineBranchUnknown,
        );
        expect(failure.message, kOfflineBranchUnknownMessage);
      },
    );

    test('a second offline check-in while one is open is refused', () async {
      await checkIn();
      final failure = (await checkIn()).fold((f) => f, (_) => null);
      expect(failure, isA<DelegateProblemFailure>());
      expect(
        (failure! as DelegateProblemFailure).problem,
        DelegateMessage.offlineOpenSession,
      );
      expect(failure.message, kOfflineOpenSessionMessage);
    });

    // TAS-467: the queue is chosen by the failure type, not its text.
    group('online but the server is unreachable (TAS-467)', () {
      setUp(() {
        mockRemote.resolveBranchStub =
            ({
              String? branchId,
              String? organizationUID,
              String? branchName,
            }) async => ResolvedBranchDocument(
              documentId: 'b1',
              data: const {
                'branchName': 'فرع تجريبي',
                'latitude': 30.0444,
                'longitude': 31.2357,
                'geofenceRadius': 100,
              },
            );
      });

      test(
        'AttendanceOfflineFailure from the server -> saved on the phone',
        () async {
          online = true;
          mockRemote.checkInStub =
              (
                userId,
                lat,
                long, {
                required companyId,
                required organizationId,
                required deviceInfo,
                branchName,
                branchId,
                branchOrganizationUID,
                delegateName,
                phoneNumber,
                companyName,
                personalPhotoURL,
              }) async =>
                  throw const AttendanceOfflineFailure(kCheckInOfflineMessage);
          final result = await checkIn();
          expect(result.isRight(), isTrue, reason: '$result');
          expect(mockQueue.pending('u1').single.isCheckIn, isTrue);
        },
      );

      test(
        'branch read did not reach the server (weak network) -> saved on the phone',
        () async {
          online = true;
          mockRemote.resolveBranchStub =
              ({
                String? branchId,
                String? organizationUID,
                String? branchName,
              }) async => throw const BranchUnreachableFailure(
                'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.',
              );
          final result = await checkIn();
          expect(result.isRight(), isTrue, reason: '$result');
          final a = result.getOrElse(() => throw 'left');
          expect(a.isSynced, isFalse);
          expect(mockQueue.pending('u1').single.isCheckIn, isTrue);
        },
      );

      test('any other branch read failure still refuses, not queued', () async {
        online = true;
        mockRemote.resolveBranchStub =
            ({
              String? branchId,
              String? organizationUID,
              String? branchName,
            }) async => throw const ServerFailure(
              'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.',
            );
        final result = await checkIn();
        expect(result.isLeft(), isTrue);
        expect(mockQueue.pendingCount('u1'), 0);
      });

      test('the same text as a plain ServerFailure is NOT queued', () async {
        online = true;
        mockRemote.checkInStub =
            (
              userId,
              lat,
              long, {
              required companyId,
              required organizationId,
              required deviceInfo,
              branchName,
              branchId,
              branchOrganizationUID,
              delegateName,
              phoneNumber,
              companyName,
              personalPhotoURL,
            }) async => throw const ServerFailure(kCheckInOfflineMessage);
        final result = await checkIn();
        expect(result.isLeft(), isTrue);
        expect(mockQueue.pendingCount('u1'), 0);
      });

      test(
        'check-out: AttendanceOfflineFailure with a user -> saved on the phone',
        () async {
          online = true;
          mockRemote.checkOutStub = (a, o, lat, long) async =>
              throw const AttendanceOfflineFailure(kCheckOutOfflineMessage);
          final out = await offlineRepo.checkOut(
            'att-x',
            30.0444,
            31.2357,
            userId: 'u1',
            organizationId: 'org1',
          );
          expect(out.isRight(), isTrue, reason: '$out');
          expect(
            mockQueue.pending('u1').map((x) => x.id),
            contains('att-x_out'),
          );
        },
      );

      test(
        'check-out: the same text as a plain ServerFailure is NOT queued',
        () async {
          online = true;
          mockRemote.checkOutStub = (a, o, lat, long) async =>
              throw const ServerFailure(kCheckOutOfflineMessage);
          final out = await offlineRepo.checkOut(
            'att-x',
            30.0444,
            31.2357,
            userId: 'u1',
            organizationId: 'org1',
          );
          expect(out.isLeft(), isTrue);
          expect(mockQueue.pendingCount('u1'), 0);
        },
      );

      test(
        'check-out offline with no user id is refused, not queued',
        () async {
          online = true;
          mockRemote.checkOutStub = (a, o, lat, long) async =>
              throw const AttendanceOfflineFailure(kCheckOutOfflineMessage);
          final out = await offlineRepo.checkOut(
            'att-x',
            30.0444,
            31.2357,
            userId: '',
            organizationId: 'org1',
          );
          expect(out.isLeft(), isTrue);
          out.fold(
            (f) => expect(f, isNot(isA<AttendanceOfflineFailure>())),
            (_) => fail('expected a failure'),
          );
          expect(mockQueue.pendingCount(''), 0);
        },
      );
    });

    // TAS-779: an offline check-in alone is an open shift in the history,
    // so the attendance screen keeps tracking (shouldStopTracking).
    test('offline check-in alone shows as an open unsynced shift', () async {
      (await checkIn()).getOrElse(() => throw 'left');
      final page = await offlineRepo.getHistoryPaginated('u1', '');
      final item = page.getOrElse(() => throw 'left').items.single;
      expect(item.id, 'key-1-0000');
      expect(item.checkOutTime, isNull);
      expect(item.isSynced, isFalse);
    });

    test(
      'offline check-out links to the offline check-in and shows in history',
      () async {
        final a = (await checkIn()).getOrElse(() => throw 'left');
        time = OfflineTimeCapture(
          atMs: time.atMs + 3600000,
          trusted: true,
          syncedAtMs: time.syncedAtMs,
        );
        final out = await offlineRepo.checkOut(
          a.id,
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        final closed = out.getOrElse(() => throw 'left');
        expect(closed.checkOutTime, time.at);
        expect(closed.isSynced, isFalse);
        final q = mockQueue.pending('u1');
        expect(q.map((x) => x.id), ['key-1-0000', 'key-1-0000_out']);
        expect(q.last.attendanceId, 'key-1-0000');
        // Same check-out again: not queued twice.
        await offlineRepo.checkOut(
          a.id,
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        expect(mockQueue.pendingCount('u1'), 2);

        final page = await offlineRepo.getHistoryPaginated('u1', '');
        final items = page.getOrElse(() => throw 'left').items;
        expect(items.single.id, 'key-1-0000');
        expect(items.single.checkOutTime, time.at);
      },
    );

    test('TAS-783: queue inA, outA, inB: only the last check-in hands the '
        'engine its time', () async {
      await checkIn();
      await offlineRepo.checkOut(
        'key-1-0000',
        30.0444,
        31.2357,
        userId: 'u1',
        organizationId: 'org1',
      );
      await checkIn();
      expect(mockQueue.pending('u1').length, 3);
      online = true;
      mockRemote.adoptTimes.clear();
      final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(result, const Right(AttendanceSyncOutcome(sent: 3)));
      expect(mockRemote.adoptTimes, [false, false, true]);
    });

    test(
      'sync sends in order and removes each item after its success only',
      () async {
        await checkIn();
        await offlineRepo.checkOut(
          'key-1-0000',
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        online = true;
        var calls = 0;
        mockRemote.sendOfflineActionStub = (a) async {
          calls++;
          if (calls == 2) throw const AttendanceServerUncertain();
        };
        final first = await offlineRepo.syncPendingAttendance(userId: 'u1');
        // TAS-843: still a failure (the check-out waits), with what reached
        // the server before the stop.
        expect(first, const Left(OfflineSyncStopped(sent: 1)));
        expect(offlineSyncSentBefore(first.fold((f) => f, (_) => throw 0)), 1);
        expect(mockQueue.pending('u1').map((a) => a.id), ['key-1-0000_out']);

        mockRemote.sendOfflineActionStub = null;
        final second = await offlineRepo.syncPendingAttendance(userId: 'u1');
        expect(second, const Right(AttendanceSyncOutcome(sent: 1)));
        expect(mockQueue.pendingCount('u1'), 0);
        expect(mockRemote.sentOffline.map((a) => a.id), [
          'key-1-0000',
          'key-1-0000_out',
        ]);
      },
    );

    test('TAS-843: one pass sends 2 of 3 and stops on the network: failure '
        'with sent == 2, one item still queued', () async {
      await checkIn();
      await offlineRepo.checkOut(
        'key-1-0000',
        30.0444,
        31.2357,
        userId: 'u1',
        organizationId: 'org1',
      );
      await checkIn();
      expect(mockQueue.pendingCount('u1'), 3);
      online = true;
      var calls = 0;
      mockRemote.sendOfflineActionStub = (a) async {
        calls++;
        if (calls == 3) throw const ServerFailure('unavailable');
      };
      final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(result, const Left(OfflineSyncStopped(sent: 2)));
      expect(result.fold((f) => f is NetworkFailure, (_) => false), isTrue);
      expect(mockQueue.pendingCount('u1'), 1);
    });

    test('TAS-843: a first pass sends everything, the extra pass finds no '
        'network: failure with the first pass\'s count', () async {
      await checkIn();
      await offlineRepo.checkOut(
        'key-1-0000',
        30.0444,
        31.2357,
        userId: 'u1',
        organizationId: 'org1',
      );
      online = true;
      var calls = 0;
      Future<Object?>? joined;
      mockRemote.sendOfflineActionStub = (a) async {
        calls++;
        if (calls == 1) {
          // A record queued while the run sends, and a second sync that
          // joins the run (it asks for one more pass).
          online = false;
          await checkIn();
          online = true;
          joined = offlineRepo.syncPendingAttendance(userId: 'u1');
        }
        if (calls == 2) online = false; // the network drops after it
      };
      final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(result, const Left(OfflineSyncStopped(sent: 2)));
      expect(await joined, result);
      expect(mockQueue.pendingCount('u1'), 1);
    });

    test('TAS-787: two syncs at once send each item once', () async {
      await checkIn();
      await offlineRepo.checkOut(
        'key-1-0000',
        30.0444,
        31.2357,
        userId: 'u1',
        organizationId: 'org1',
      );
      online = true;
      final gate = Completer<void>();
      mockRemote.sendOfflineActionStub = (a) => gate.future;
      final a = offlineRepo.syncPendingAttendance(userId: 'u1');
      final b = offlineRepo.syncPendingAttendance(userId: 'u1');
      gate.complete();
      expect(await a, const Right(AttendanceSyncOutcome(sent: 2)));
      expect(await b, const Right(AttendanceSyncOutcome(sent: 2)));
      expect(mockRemote.sentOffline.map((x) => x.id), [
        'key-1-0000',
        'key-1-0000_out',
      ]);
      expect(mockQueue.pendingCount('u1'), 0);
    });

    group('TAS-683: offlineSyncRunObserver (offline_sync_done)', () {
      late List<Either<Failure, AttendanceSyncOutcome>> runs;
      setUp(() {
        runs = [];
        offlineSyncRunObserver = runs.add;
      });
      tearDown(() => offlineSyncRunObserver = null);

      test(
        'one run with records waiting: told once, even with a join',
        () async {
          await checkIn();
          online = true;
          final gate = Completer<void>();
          mockRemote.sendOfflineActionStub = (a) => gate.future;
          final shell = offlineRepo.syncPendingAttendance(userId: 'u1');
          final tab = offlineRepo.syncPendingAttendance(userId: 'u1');
          gate.complete();
          await shell;
          await tab;
          expect(runs, [const Right(AttendanceSyncOutcome(sent: 1))]);
        },
      );

      test('empty queue (tab opened, refresh) and no user: not told', () async {
        online = true;
        await offlineRepo.syncPendingAttendance(userId: 'u1');
        await offlineRepo.syncPendingAttendance(userId: '');
        expect(runs, isEmpty);
      });

      test(
        'a failed run with records waiting is told with its failure',
        () async {
          await checkIn();
          online = true;
          mockRemote.sendOfflineActionStub = (a) async =>
              throw const AttendanceServerUncertain();
          final r = await offlineRepo.syncPendingAttendance(userId: 'u1');
          expect(runs, [r]);
          expect(r.isLeft(), isTrue);
        },
      );

      test('an observer that throws does not change the sync', () async {
        offlineSyncRunObserver = (_) => throw StateError('x');
        await checkIn();
        online = true;
        final r = await offlineRepo.syncPendingAttendance(userId: 'u1');
        expect(r, const Right(AttendanceSyncOutcome(sent: 1)));
      });
    });

    test(
      'TAS-787: a sync asked during a run sends what was queued meanwhile',
      () async {
        await checkIn();
        online = true;
        final gate = Completer<void>();
        mockRemote.sendOfflineActionStub = (a) => gate.future;
        final first = offlineRepo.syncPendingAttendance(userId: 'u1');
        await Future<void>.delayed(Duration.zero);
        online = false;
        await offlineRepo.checkOut(
          'key-1-0000',
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        online = true;
        final joined = offlineRepo.syncPendingAttendance(userId: 'u1');
        gate.complete();
        expect(await first, const Right(AttendanceSyncOutcome(sent: 2)));
        expect(await joined, const Right(AttendanceSyncOutcome(sent: 2)));
        expect(mockRemote.sentOffline.map((x) => x.id), [
          'key-1-0000',
          'key-1-0000_out',
        ]);
        expect(mockQueue.pendingCount('u1'), 0);
      },
    );

    test(
      'TAS-787: a refusal is reported once, whoever started the run',
      () async {
        OfflineRejections.latest.value = null;
        await checkIn();
        online = true;
        final gate = Completer<void>();
        mockRemote.sendOfflineActionStub = (a) async {
          await gate.future;
          throw const AttendanceServerRefused(
            'إنت برّه نطاق الفرع.',
            reason: 'outside_branch',
          );
        };
        final reports = <OfflineRejectionNotice?>[];
        void listen() => reports.add(OfflineRejections.latest.value);
        OfflineRejections.latest.addListener(listen);
        addTearDown(() => OfflineRejections.latest.removeListener(listen));
        final a = offlineRepo.syncPendingAttendance(userId: 'u1');
        final b = offlineRepo.syncPendingAttendance(userId: 'u1');
        gate.complete();
        final expected = Left<Failure, void>(
          OfflineAttendanceRejected(
            offlineRecordRejectedMessage('إنت برّه نطاق الفرع.'),
          ),
        );
        expect(await a, expected);
        expect(await b, expected);
        expect(mockRemote.syncCallCount, 1);
        expect(reports.length, 1);
        expect(
          OfflineRejections.take('u1'),
          offlineRecordRejectedMessage('إنت برّه نطاق الفرع.'),
        );
        expect(OfflineRejections.take('u1'), isNull);
      },
    );

    test(
      'a refused check-in is dropped with its check-out, and the delegate told why',
      () async {
        await checkIn();
        await offlineRepo.checkOut(
          'key-1-0000',
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        online = true;
        mockRemote.sendOfflineActionStub = (a) async {
          throw const AttendanceServerRefused(
            'إنت برّه نطاق الفرع.',
            reason: 'outside_branch',
          );
        };
        final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
        expect(
          result,
          Left(
            OfflineAttendanceRejected(
              offlineRecordRejectedMessage('إنت برّه نطاق الفرع.'),
            ),
          ),
        );
        expect(mockQueue.pendingCount('u1'), 0);
        expect(mockRemote.syncCallCount, 1);
      },
    );

    test(
      'outside the branch (GeofenceOutsideFailure, TAS-397) is dropped too',
      () async {
        await checkIn();
        online = true;
        // attendanceServerError maps reason outside_branch to this type.
        mockRemote.sendOfflineActionStub = (a) async {
          throw attendanceServerError('failed-precondition', {
            'reason': 'outside_branch',
            'message': 'إنت برّه نطاق الفرع.',
            'distanceMeters': 300,
            'allowedMeters': 100,
          }, null);
        };
        final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
        expect(
          result,
          Left(
            OfflineAttendanceRejected(
              offlineRecordRejectedMessage('إنت برّه نطاق الفرع.'),
            ),
          ),
        );
        expect(mockQueue.pendingCount('u1'), 0);
      },
    );

    test('TAS-790: a refusal then a network stop in the same pass: the refusal '
        'is kept and the rest is still queued', () async {
      OfflineRejections.latest.value = null;
      // Visit A (refused), then visit B (its send hits the network).
      await checkIn();
      await offlineRepo.checkOut(
        'key-1-0000',
        30.0444,
        31.2357,
        userId: 'u1',
        organizationId: 'org1',
      );
      await checkIn();
      online = true;
      var calls = 0;
      mockRemote.sendOfflineActionStub = (a) async {
        calls++;
        if (calls == 1) {
          throw const AttendanceServerRefused(
            'إنت برّه نطاق الفرع.',
            reason: 'outside_branch',
          );
        }
        throw const ServerFailure('unavailable');
      };
      final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(
        result,
        Left(
          OfflineAttendanceRejected(
            offlineRecordRejectedMessage('إنت برّه نطاق الفرع.'),
            stillQueued: true,
          ),
        ),
      );
      // A's check-out went with A; B's check-in waits.
      expect(mockQueue.pendingCount('u1'), 1);
      expect(mockQueue.pending('u1').single.isCheckIn, isTrue);
      expect(
        OfflineRejections.take('u1'),
        offlineRecordRejectedMessage('إنت برّه نطاق الفرع.'),
      );
    });

    test(
      'TAS-790: a refused check-in takes its check-out off the queue at once, '
      'so a later pass never sends it',
      () async {
        // A queued check-out of another visit sits before A's check-out, and
        // the network stops the pass on it.
        await checkIn();
        await offlineRepo.checkOut(
          'key-1-0000',
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        final items = mockQueue.pending('u1');
        final inA = items.firstWhere((a) => a.isCheckIn);
        final outA = items.firstWhere((a) => !a.isCheckIn);
        // Put an unrelated item between A's check-in and its check-out.
        await mockQueue.remove('u1', outA.id);
        await checkIn();
        await mockQueue.add(outA);
        online = true;
        final sent = <String>[];
        var calls = 0;
        mockRemote.sendOfflineActionStub = (a) async {
          calls++;
          sent.add(a.id);
          if (a.id == inA.id) {
            throw const AttendanceServerRefused(
              'إنت برّه نطاق الفرع.',
              reason: 'outside_branch',
            );
          }
          if (calls == 2) throw const ServerFailure('unavailable');
        };
        await offlineRepo.syncPendingAttendance(userId: 'u1');
        expect(mockQueue.pending('u1').where((a) => a.id == outA.id), isEmpty);
        OfflineRejections.latest.value = null;
        // Next pass: only the other visit goes, no second refusal.
        final second = await offlineRepo.syncPendingAttendance(userId: 'u1');
        expect(
          second,
          const Right<Failure, AttendanceSyncOutcome>(
            AttendanceSyncOutcome.nothing,
          ),
        );
        expect(sent, isNot(contains(outA.id)));
        expect(OfflineRejections.latest.value, isNull);
        expect(mockQueue.pendingCount('u1'), 0);
      },
    );

    test('signed out / other failures keep the queue', () async {
      await checkIn();
      online = true;
      mockRemote.sendOfflineActionStub = (a) async =>
          throw const ServerFailure('سجّل دخول الأول.');
      await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(mockQueue.pendingCount('u1'), 1);
    });

    test('TAS-841: nothing queued and no network: success, nothing sent, '
        'marked offline', () async {
      final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(result, const Right(AttendanceSyncOutcome(offline: true)));
      expect(mockRemote.syncCallCount, 0);
    });

    test('TAS-841: nothing queued and online: success, not offline', () async {
      online = true;
      final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(result, const Right(AttendanceSyncOutcome.nothing));
    });

    test('no network: sync does not try', () async {
      await checkIn();
      final result = await offlineRepo.syncPendingAttendance(userId: 'u1');
      expect(result.isLeft(), isTrue);
      expect(mockRemote.syncCallCount, 0);
      expect(mockQueue.pendingCount('u1'), 1);
    });

    test('online check-in first sends what is queued', () async {
      await checkIn();
      await offlineRepo.checkOut(
        'key-1-0000',
        30.0444,
        31.2357,
        userId: 'u1',
        organizationId: 'org1',
      );
      online = true;
      mockRemote.resolveBranchStub =
          ({branchId, organizationUID, branchName}) async =>
              const ResolvedBranchDocument(
                documentId: 'b1',
                data: {
                  'branchName': 'فرع تجريبي',
                  'latitude': 30.0444,
                  'longitude': 31.2357,
                  'geofenceRadius': 100,
                },
              );
      mockRemote.checkInStub =
          (
            u,
            lat,
            lng, {
            required companyId,
            required organizationId,
            required deviceInfo,
            branchName,
            branchId,
            branchOrganizationUID,
            delegateName,
            phoneNumber,
            companyName,
            personalPhotoURL,
          }) async => tAttendance;
      final result = await checkIn();
      expect(result.isRight(), isTrue);
      expect(mockRemote.sentOffline.length, 2);
      expect(mockQueue.pendingCount('u1'), 0);
    });

    // --- TAS-983: a pass that stops on the network keeps what it sent ---
    group('TAS-983: sent records stay in the offline history', () {
      late AttendanceLocalDataSourceImpl realLocal;
      late AttendanceRepositoryImpl repo;

      setUp(() {
        realLocal = AttendanceLocalDataSourceImpl(sharedPreferences: prefs);
        repo = AttendanceRepositoryImpl(
          remoteDataSource: mockRemote,
          localDataSource: realLocal,
          offlineQueue: mockQueue,
          branchCache: branchCache,
          captureTime: () => time,
          hasConnection: () async => online,
          newId: () => 'key-${++ids}-0000',
        );
      });

      Future<void> queueInOutIn() async {
        Future<void> inAt(int hour) async {
          time = OfflineTimeCapture(
            atMs: DateTime(2026, 11, 28, hour).millisecondsSinceEpoch,
            trusted: true,
            syncedAtMs: DateTime(2026, 11, 28, 7).millisecondsSinceEpoch,
          );
          await repo.checkIn(
            'u1',
            30.0449,
            31.2357,
            companyId: 'c1',
            organizationId: 'org1',
            deviceInfo: 'test',
            branchName: 'فرع تجريبي',
            branchId: 'b1',
            branchOrganizationUID: 'org1',
          );
        }

        await inAt(9);
        time = OfflineTimeCapture(
          atMs: DateTime(2026, 11, 28, 12).millisecondsSinceEpoch,
          trusted: true,
          syncedAtMs: DateTime(2026, 11, 28, 7).millisecondsSinceEpoch,
        );
        await repo.checkOut(
          'key-1-0000',
          30.0444,
          31.2357,
          userId: 'u1',
          organizationId: 'org1',
        );
        await inAt(13);
        expect(mockQueue.pendingCount('u1'), 3);
      }

      Future<List<Attendance>> offlineTab() async {
        online = false;
        final page = await repo.getHistoryPaginated('u1', '');
        return page.getOrElse(() => throw 'left').items;
      }

      test('inA, outA sent, inB stops on the network: offline reload shows '
          'A as sent (with its check-out) and B as waiting', () async {
        await queueInOutIn();
        online = true;
        var calls = 0;
        mockRemote.sendOfflineActionStub = (a) async {
          if (++calls == 3) throw const ServerFailure('unavailable');
        };
        final r = await repo.syncPendingAttendance(userId: 'u1');
        expect(r, const Left(OfflineSyncStopped(sent: 2)));

        final items = await offlineTab();
        expect(items.map((i) => i.id), ['key-2-0000', 'key-1-0000']);
        final a = items.firstWhere((i) => i.id == 'key-1-0000');
        expect(a.isSynced, isTrue);
        expect(a.checkOutTime, DateTime(2026, 11, 28, 12));
        final b = items.firstWhere((i) => i.id == 'key-2-0000');
        expect(b.isSynced, isFalse);
        // The home screen reads the organization key: A is there too.
        final home = await realLocal.getLastAttendanceHistory('org1', 'u1');
        expect(home.single.id, 'key-1-0000');
        expect(home.single.checkOutTime, DateTime(2026, 11, 28, 12));
      });

      test(
        'no duplicates after the next pass and the online overwrite',
        () async {
          await queueInOutIn();
          online = true;
          var calls = 0;
          mockRemote.sendOfflineActionStub = (a) async {
            if (++calls == 3) throw const ServerFailure('unavailable');
          };
          await repo.syncPendingAttendance(userId: 'u1');
          mockRemote.sendOfflineActionStub = null;
          final second = await repo.syncPendingAttendance(userId: 'u1');
          expect(second, const Right(AttendanceSyncOutcome(sent: 1)));

          var items = await offlineTab();
          expect(items.map((i) => i.id), ['key-2-0000', 'key-1-0000']);
          expect(items.every((i) => i.isSynced), isTrue);

          // A record cached twice by id stays one record.
          await realLocal.cacheAttendance(
            (items.last as AttendanceModel),
            '',
            'u1',
          );
          items = await offlineTab();
          expect(items.length, 2);
        },
      );

      test('check-in sent, its check-out still queued: offline reload shows '
          'the check-in sent and the check-out waiting', () async {
        await queueInOutIn();
        online = true;
        var calls = 0;
        mockRemote.sendOfflineActionStub = (a) async {
          if (++calls == 2) throw const ServerFailure('unavailable');
        };
        final r = await repo.syncPendingAttendance(userId: 'u1');
        expect(r, const Left(OfflineSyncStopped(sent: 1)));

        final items = await offlineTab();
        final a = items.firstWhere((i) => i.id == 'key-1-0000');
        // Check-out still waiting: merged from the queue, not synced.
        expect(a.checkOutTime, DateTime(2026, 11, 28, 12));
        expect(a.isSynced, isFalse);
        expect(items.where((i) => i.id == 'key-1-0000').length, 1);
        expect(items.any((i) => i.id == 'key-2-0000'), isTrue);
      });
    });
  });
}
