import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/models/captured_photo_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../features/photo_permission/photo_queue_claim_cases.dart';

class _MockRemote extends Mock implements PhotoPermissionRemoteDataSource {}

/// In-memory queue with the same contract as the SQLite one.
class _FakeQueue extends PhotoOfflineDataSource {
  final rows = <Map<String, dynamic>>[];
  final failures = <int, int>{};

  @override
  Future<List<Map<String, dynamic>>> getPendingPhotos() async => rows;

  /// TAS-648: how many times the queue was read (each sync reads it).
  int reads = 0;

  @override
  Future<List<Map<String, dynamic>>> getPendingPhotosForDelegates(
    Set<String> ids,
  ) async {
    reads++;
    return rows
        .where((r) => ids.contains(r['delegateUID']))
        .map((r) => {...r, 'attempts': failures[r['id']] ?? 0})
        .toList();
  }

  @override
  Future<void> recordFailure(
    int id,
    String error, {
    required bool countAttempt,
  }) async {
    if (countAttempt) failures[id] = (failures[id] ?? 0) + 1;
  }

  @override
  Future<void> resetAttempts(Set<String> ids) async => failures.clear();

  @override
  Future<void> deletePendingPhoto(int id) async =>
      rows.removeWhere((r) => r['id'] == id);

  final claims = <int, int>{};
  final released = <String>[];

  /// Same compare-and-set as the SQLite one, on the in-memory row.
  bool failClaims = false;

  @override
  Future<bool> claimRow(int id, int untilMs, String by, {int? nowMs}) async {
    if (failClaims) throw StateError('db busy');
    // TAS-646: like the SQL (rawUpdate = 0), an unknown id is not claimed.
    final r = rows.where((r) => r['id'] == id).firstOrNull;
    if (r == null) return false;
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final until = r['claimedUntilMs'] as int?;
    if (until != null && until > now && r['claimedBy'] != by) return false;
    r['claimedUntilMs'] = untilMs;
    r['claimedBy'] = by;
    claims[id] = untilMs;
    return true;
  }

  @override
  Future<void> releaseClaims(String by, {Set<int> except = const {}}) async {
    released.add(by);
    for (final r in rows.where(
      (r) => r['claimedBy'] == by && !except.contains(r['id']),
    )) {
      r['claimedUntilMs'] = null;
      r['claimedBy'] = null;
    }
  }

  @override
  Future<String> ensurePhotoId(int id, String candidate) async {
    final r = rows.firstWhere((r) => r['id'] == id);
    return (r['photoId'] as String?) ?? (r['photoId'] = candidate);
  }
}

/// TAS-369: the photo queue belongs to the delegate who took the photos.
void main() {
  // TAS-646: the fake runs the same claim cases as the real SQLite.
  runQueueClaimCases(
    label: 'fake queue',
    open: (rows) async => _FakeQueue()..rows.addAll(rows.map((r) => {...r})),
    read: (q, id) async {
      final r = (q as _FakeQueue).rows.where((r) => r['id'] == id).firstOrNull;
      return r == null
          ? null
          : {
              'claimedUntilMs': r['claimedUntilMs'],
              'claimedBy': r['claimedBy'],
            };
    },
  );

  late Directory tmp;
  late _FakeQueue queue;
  late _MockRemote remote;

  Map<String, dynamic> row(int id, String owner) {
    final f = File('${tmp.path}/p$id.jpg')..writeAsBytesSync([1, 2, 3]);
    return {
      'id': id,
      'organizationUID': 'o1',
      'companyUID': 'c1',
      'permissionId': 'perm',
      'branchId': 'b1',
      'branchName': 'Fake Alpha',
      'delegateUID': owner,
      'delegateName': owner,
      'imagePath': f.path,
      'comment': '',
      'latitude': 0.0,
      'longitude': 0.0,
      'timestamp': id,
    };
  }

  setUpAll(() {
    registerFallbackValue(File('x'));
    registerFallbackValue(DateTime.utc(2000));
  });

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tas369');
    queue = _FakeQueue();
    remote = _MockRemote();
    when(() => remote.isUploading(any())).thenReturn(false);
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  void uploadsOk() => when(
    () => remote.uploadPhoto(
      organizationUID: any(named: 'organizationUID'),
      companyUID: any(named: 'companyUID'),
      companyName: any(named: 'companyName'),
      companyCode: any(named: 'companyCode'),
      permissionId: any(named: 'permissionId'),
      branchId: any(named: 'branchId'),
      branchName: any(named: 'branchName'),
      delegateUID: any(named: 'delegateUID'),
      delegateName: any(named: 'delegateName'),
      imageFile: any(named: 'imageFile'),
      comment: any(named: 'comment'),
      latitude: any(named: 'latitude'),
      longitude: any(named: 'longitude'),
      capturedAt: any(named: 'capturedAt'),
      timeTrusted: any(named: 'timeTrusted'),
      watermarkFailed: any(named: 'watermarkFailed'),
      photoId: any(named: 'photoId'),
    ),
  ).thenAnswer((_) async => _FakePhoto());

  test(
    'uploads only the signed-in delegate rows; a colleague rows stay',
    () async {
      queue.rows.addAll([row(1, 'del-1'), row(2, 'del-2')]);
      uploadsOk();
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      );
      await sync.syncPendingPhotos();
      expect(queue.rows.map((r) => r['id']), [
        2,
      ], reason: 'del-2 photo waits for its owner');
      expect(
        sync.statusNotifier.value.pendingCount,
        0,
        reason: 'the count is per user',
      );
    },
  );

  test('signed out: nothing uploads, nothing is deleted', () async {
    queue.rows.addAll([row(1, 'del-1')]);
    final sync = SyncManager(
      offlineDataSource: queue,
      remoteDataSource: remote,
      isBackground: true,
      selfIds: () => <String>{},
    );
    await sync.syncPendingPhotos();
    expect(queue.rows, hasLength(1));
    verifyNever(
      () => remote.uploadPhoto(
        organizationUID: any(named: 'organizationUID'),
        companyUID: any(named: 'companyUID'),
        permissionId: any(named: 'permissionId'),
        branchId: any(named: 'branchId'),
        branchName: any(named: 'branchName'),
        delegateUID: any(named: 'delegateUID'),
        delegateName: any(named: 'delegateName'),
        imageFile: any(named: 'imageFile'),
        comment: any(named: 'comment'),
        latitude: any(named: 'latitude'),
        longitude: any(named: 'longitude'),
        capturedAt: any(named: 'capturedAt'),
        timeTrusted: any(named: 'timeTrusted'),
        watermarkFailed: any(named: 'watermarkFailed'),
        photoId: any(named: 'photoId'),
      ),
    );
  });

  test(
    'permission-denied counts toward the limit; then the row waits for retry',
    () async {
      queue.rows.add(row(1, 'del-1'));
      when(
        () => remote.uploadPhoto(
          organizationUID: any(named: 'organizationUID'),
          companyUID: any(named: 'companyUID'),
          companyName: any(named: 'companyName'),
          companyCode: any(named: 'companyCode'),
          permissionId: any(named: 'permissionId'),
          branchId: any(named: 'branchId'),
          branchName: any(named: 'branchName'),
          delegateUID: any(named: 'delegateUID'),
          delegateName: any(named: 'delegateName'),
          imageFile: any(named: 'imageFile'),
          comment: any(named: 'comment'),
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          capturedAt: any(named: 'capturedAt'),
          timeTrusted: any(named: 'timeTrusted'),
          watermarkFailed: any(named: 'watermarkFailed'),
          photoId: any(named: 'photoId'),
        ),
      ).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      );
      for (var i = 0; i < kPhotoSyncMaxAttempts + 2; i++) {
        await sync.syncPendingPhotos();
      }
      expect(
        queue.failures[1],
        kPhotoSyncMaxAttempts,
        reason: 'stops retrying at the limit',
      );
      expect(sync.statusNotifier.value.failedCount, 1);
      expect(queue.rows, hasLength(1), reason: 'never deleted');

      uploadsOk();
      await sync.retryFailed();
      expect(queue.rows, isEmpty);
    },
  );

  // TAS-537: the upload stores when the photo was taken, not the sync time.
  group('capture time and watermark flag (TAS-537)', () {
    DateTime? sentAt;
    bool? sentFlag;
    bool? sentTrusted;
    void captureUpload() =>
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) async {
          sentAt = inv.namedArguments[#capturedAt] as DateTime;
          sentFlag = inv.namedArguments[#watermarkFailed] as bool;
          sentTrusted = inv.namedArguments[#timeTrusted] as bool;
          return _FakePhoto();
        });

    test('row with capturedAtMs and watermarkFailed passes both on', () async {
      final shot = DateTime.utc(2026, 11, 29, 21, 50).millisecondsSinceEpoch;
      queue.rows.add({
        ...row(1, 'del-1'),
        'timestamp': shot + 30 * 3600 * 1000,
        'capturedAtMs': shot,
        'watermarkFailed': 1,
      });
      captureUpload();
      await SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      ).syncPendingPhotos();
      expect(
        sentAt?.millisecondsSinceEpoch,
        shot,
        reason: 'capture time, not queue/sync time',
      );
      expect(sentFlag, isTrue);
      expect(queue.rows, isEmpty);
    });

    test(
      'old row without capturedAtMs falls back to timestamp, flag false',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'timestamp': 1764450000000});
        captureUpload();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sentAt?.millisecondsSinceEpoch, 1764450000000);
        expect(sentFlag, isFalse);
        expect(
          sentTrusted,
          isFalse,
          reason: 'TAS-556: queue time is not trusted',
        );
      },
    );

    // TAS-556: the flag goes from the row to the upload; a row from before
    // v7 (no column / null) or one using the queue time is not trusted.
    test('row timeTrusted 1 / 0 passes on as true / false', () async {
      final shot = DateTime.utc(2026, 12, 10, 9).millisecondsSinceEpoch;
      for (final v in [1, 0]) {
        sentTrusted = null;
        queue.rows.add({
          ...row(1, 'del-1'),
          'capturedAtMs': shot,
          'timeTrusted': v,
        });
        captureUpload();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sentTrusted, v == 1, reason: 'timeTrusted $v');
        expect(queue.rows, isEmpty);
      }
    });

    test(
      'row from before v7 (no timeTrusted column) uploads as not trusted',
      () async {
        final r = {...row(1, 'del-1'), 'capturedAtMs': 1764450000000}
          ..remove('timeTrusted');
        queue.rows.add(r);
        captureUpload();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sentTrusted, isFalse);
        expect(queue.rows, isEmpty);
      },
    );

    test('pendingPhotoTimeTrusted', () {
      expect(
        pendingPhotoTimeTrusted({'capturedAtMs': 3, 'timeTrusted': 1}),
        isTrue,
      );
      expect(
        pendingPhotoTimeTrusted({'capturedAtMs': 3, 'timeTrusted': 0}),
        isFalse,
      );
      expect(
        pendingPhotoTimeTrusted({'capturedAtMs': 3, 'timeTrusted': null}),
        isFalse,
      );
      expect(pendingPhotoTimeTrusted({'capturedAtMs': 3}), isFalse);
      // Falls back to the queue time (device clock): never trusted.
      expect(
        pendingPhotoTimeTrusted({'capturedAtMs': null, 'timeTrusted': 1}),
        isFalse,
      );
      expect(
        pendingPhotoTimeTrusted({'timestamp': 5, 'timeTrusted': 1}),
        isFalse,
      );
    });

    test('pendingPhotoCapturedAt prefers capturedAtMs', () {
      expect(
        pendingPhotoCapturedAt({
          'timestamp': 5,
          'capturedAtMs': 3,
        }).millisecondsSinceEpoch,
        3,
      );
      expect(
        pendingPhotoCapturedAt({
          'timestamp': 5,
          'capturedAtMs': null,
        }).millisecondsSinceEpoch,
        5,
      );
      expect(pendingPhotoCapturedAt({'timestamp': 5}).isUtc, isTrue);
    });

    // TAS-555: a row with neither time does not throw.
    test('pendingPhotoCapturedAt without any time falls back to now', () {
      final before = DateTime.now().millisecondsSinceEpoch;
      final t = pendingPhotoCapturedAt({
        'capturedAtMs': null,
        'timestamp': null,
      });
      expect(t.millisecondsSinceEpoch, greaterThanOrEqualTo(before));
    });
  });

  // TAS-554: every try of a queued photo uses one fixed id.
  group('fixed photo id (TAS-554)', () {
    final sentIds = <String>[];
    void recordIds({Object? error}) =>
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) async {
          sentIds.add(inv.namedArguments[#photoId] as String);
          if (error != null) throw error;
          return _FakePhoto();
        });

    setUp(sentIds.clear);

    test('a row with photoId sends that id', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'uuid-a'});
      recordIds();
      await SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
        newPhotoId: () => fail('no new id for a row that has one'),
      ).syncPendingPhotos();
      expect(sentIds, ['uuid-a']);
    });

    test(
      'an old row (v3, no photoId) gets one id, stored before the first try and kept',
      () async {
        queue.rows.add(row(1, 'del-1'));
        var made = 0;
        final sync = SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
          newPhotoId: () => 'uuid-${++made}',
        );
        recordIds(error: const SocketException('offline'));
        await sync.syncPendingPhotos();
        expect(
          queue.rows.single['photoId'],
          'uuid-1',
          reason: 'saved in the row',
        );
        recordIds();
        await sync.syncPendingPhotos();
        expect(sentIds, [
          'uuid-1',
          'uuid-1',
        ], reason: 'the retry reuses the id');
        expect(queue.rows, isEmpty);
      },
    );

    test('two syncs at the same moment upload a row once', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'uuid-a'});
      final gate = Completer<void>();
      when(
        () => remote.uploadPhoto(
          organizationUID: any(named: 'organizationUID'),
          companyUID: any(named: 'companyUID'),
          companyName: any(named: 'companyName'),
          companyCode: any(named: 'companyCode'),
          permissionId: any(named: 'permissionId'),
          branchId: any(named: 'branchId'),
          branchName: any(named: 'branchName'),
          delegateUID: any(named: 'delegateUID'),
          delegateName: any(named: 'delegateName'),
          imageFile: any(named: 'imageFile'),
          comment: any(named: 'comment'),
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          capturedAt: any(named: 'capturedAt'),
          timeTrusted: any(named: 'timeTrusted'),
          watermarkFailed: any(named: 'watermarkFailed'),
          photoId: any(named: 'photoId'),
        ),
      ).thenAnswer((inv) async {
        sentIds.add(inv.namedArguments[#photoId] as String);
        await gate.future;
        return _FakePhoto();
      });
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      );
      // Connection back + «مزامنة الآن»: both calls start before any await.
      final first = sync.syncPendingPhotos();
      final second = sync.syncPendingPhotos();
      gate.complete();
      await Future.wait([first, second]);
      expect(sentIds, ['uuid-a'], reason: 'the second call returns at once');
      expect(queue.rows, isEmpty);
    });
  });

  // TAS-554 review: uploadPhoto turns a FirebaseException into a failure;
  // the code must survive, or a refused row retries forever.
  group('refusals from uploadPhoto count (TAS-554)', () {
    test('throwFirestoreFailure keeps the code', () {
      expect(
        () => throwFirestoreFailure(
          FirebaseException(plugin: 'x', code: 'invalid-argument'),
          'm',
        ),
        throwsA(
          isA<CodedServerFailure>().having(
            (f) => f.code,
            'code',
            'invalid-argument',
          ),
        ),
      );
    });

    test('a coded refusal counts; a plain or network failure does not', () {
      expect(
        photoSyncErrorCounts(
          const CodedServerFailure('m', 'permission-denied'),
        ),
        isTrue,
      );
      expect(
        photoSyncErrorCounts(const CodedServerFailure('m', 'unavailable')),
        isFalse,
      );
      // TAS-554 review (minor 2): Storage's refusal code counts too.
      expect(
        photoSyncErrorCounts(const CodedServerFailure('m', 'unauthorized')),
        isTrue,
      );
      expect(
        photoSyncErrorCounts(const CodedServerFailure('m', 'unauthenticated')),
        isFalse,
      );
      expect(
        photoSyncErrorCounts(
          const CodedServerFailure('m', 'retry-limit-exceeded'),
        ),
        isFalse,
      );
      expect(photoSyncErrorCounts(const ServerFailure('m')), isFalse);
    });

    test('a row the rules refuse stops at the limit', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'uuid-a'});
      when(
        () => remote.uploadPhoto(
          organizationUID: any(named: 'organizationUID'),
          companyUID: any(named: 'companyUID'),
          companyName: any(named: 'companyName'),
          companyCode: any(named: 'companyCode'),
          permissionId: any(named: 'permissionId'),
          branchId: any(named: 'branchId'),
          branchName: any(named: 'branchName'),
          delegateUID: any(named: 'delegateUID'),
          delegateName: any(named: 'delegateName'),
          imageFile: any(named: 'imageFile'),
          comment: any(named: 'comment'),
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          capturedAt: any(named: 'capturedAt'),
          timeTrusted: any(named: 'timeTrusted'),
          watermarkFailed: any(named: 'watermarkFailed'),
          photoId: any(named: 'photoId'),
        ),
      ).thenThrow(
        const CodedServerFailure('m (خطأ في الصلاحيات)', 'permission-denied'),
      );
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      );
      for (var i = 0; i < kPhotoSyncMaxAttempts + 2; i++) {
        await sync.syncPendingPhotos();
      }
      expect(queue.failures[1], kPhotoSyncMaxAttempts);
      expect(sync.statusNotifier.value.failedCount, 1);
    });
  });

  test('network errors do not count', () {
    expect(
      photoSyncErrorCounts(FirebaseException(plugin: 'x', code: 'unavailable')),
      isFalse,
    );
    expect(photoSyncErrorCounts(const SocketException('offline')), isFalse);
    expect(
      photoSyncErrorCounts(
        FirebaseException(plugin: 'x', code: 'permission-denied'),
      ),
      isTrue,
    );
  });

  test('queue migration v2 -> v3 adds the new columns and keeps the rows', () {
    final v2 = PhotoOfflineDataSource.upgradeStatements(2).take(4).toList();
    expect(
      v2.every((s) => s.startsWith('ALTER TABLE pending_photos ADD COLUMN')),
      isTrue,
    );
    expect(
      v2.join(),
      allOf(
        contains('capturedAtMs'),
        contains('watermarkFailed'),
        contains('attempts'),
        contains('lastError'),
      ),
    );
    expect(PhotoOfflineDataSource.upgradeStatements(1), hasLength(13));
    expect(PhotoOfflineDataSource.upgradeStatements(8), isEmpty);
  });

  // TAS-554: v3 -> v4 adds the photo's fixed id.
  test('queue migration v3 -> v4 adds photoId first', () {
    expect(
      PhotoOfflineDataSource.upgradeStatements(3).first,
      'ALTER TABLE pending_photos ADD COLUMN photoId TEXT',
    );
    expect(PhotoOfflineDataSource.upgradeStatements(2), hasLength(11));
  });

  // TAS-629: v4 -> v5 adds the online try's claim, nothing else.
  test('queue migration v4 -> v5 adds claimedUntilMs only', () {
    expect(
      PhotoOfflineDataSource.upgradeStatements(4).first,
      'ALTER TABLE pending_photos ADD COLUMN claimedUntilMs INTEGER',
    );
    expect(PhotoOfflineDataSource.upgradeStatements(3), hasLength(7));
  });

  // TAS-643: v5 -> v6 adds who holds the claim, nothing else.
  test('queue migration v5 -> v6 adds claimedBy only', () {
    expect(
      PhotoOfflineDataSource.upgradeStatements(5).first,
      'ALTER TABLE pending_photos ADD COLUMN claimedBy TEXT',
    );
    expect(PhotoOfflineDataSource.upgradeStatements(5), hasLength(5));
  });

  // TAS-556: v6 -> v7 adds whether the capture time is trusted, nullable
  // (null = unknown, uploaded as false), and every older version gets it.
  test('queue migration v6 -> v7 adds timeTrusted, from every version', () {
    const add = 'ALTER TABLE pending_photos ADD COLUMN timeTrusted INTEGER';
    expect(PhotoOfflineDataSource.upgradeStatements(6).first, add);
    for (var v = 1; v <= 6; v++) {
      expect(
        PhotoOfflineDataSource.upgradeStatements(v).where((s) => s == add),
        hasLength(1),
        reason: 'from v$v',
      );
    }
  });

  // TAS-1149: v7 -> v8 adds the photo's altitude, accuracy and mock flag.
  test('queue migration v7 -> v8 adds the position columns', () {
    const add = [
      'ALTER TABLE pending_photos ADD COLUMN altitude REAL',
      'ALTER TABLE pending_photos ADD COLUMN locationAccuracy REAL',
      'ALTER TABLE pending_photos ADD COLUMN locationMocked INTEGER',
    ];
    expect(PhotoOfflineDataSource.schemaVersion, 8);
    expect(PhotoOfflineDataSource.upgradeStatements(7), add);
    for (var v = 1; v <= 6; v++) {
      final sql = PhotoOfflineDataSource.upgradeStatements(v);
      expect(sql.sublist(sql.length - 3), add, reason: 'from v$v');
    }
    expect(PhotoOfflineDataSource.upgradeStatements(8), isEmpty);
  });

  // TAS-629: the background sync (own isolate) leaves a row alone while the
  // online try that saved it may still run; the foreground sync does not.
  group('claimed rows (TAS-629)', () {
    final sent = <String>[];
    void record() =>
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) async {
          sent.add(inv.namedArguments[#photoId] as String);
          return _FakePhoto();
        });
    setUp(sent.clear);

    Map<String, dynamic> claimed(
      int id,
      String photoId,
      Duration left, {
      String? by,
    }) => {
      ...row(id, 'del-1'),
      'photoId': photoId,
      'claimedUntilMs': DateTime.now().add(left).millisecondsSinceEpoch,
      'claimedBy': by,
    };

    test('background skips a claimed row and uploads an expired one', () async {
      queue.rows.addAll([
        claimed(1, 'held', const Duration(minutes: 5)),
        claimed(2, 'expired', const Duration(minutes: -1)),
      ]);
      record();
      await SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      ).syncPendingPhotos();
      expect(sent, ['expired']);
      expect(queue.rows.map((r) => r['photoId']), ['held']);
    });

    test(
      'foreground uploads a row it holds itself (shares the upload map)',
      () async {
        queue.rows.add(
          claimed(1, 'held', const Duration(minutes: 5), by: 'fg'),
        );
        record();
        final sync = SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          selfIds: () => {'del-1'},
        );
        await sync.syncPendingPhotos();
        expect(sent, ['held']);
      },
    );

    // TAS-643: the claim protects both ways.
    test(
      'foreground skips a row the background holds; background skips fg',
      () async {
        queue.rows.addAll([
          claimed(1, 'bg-held', const Duration(seconds: 50), by: 'bg'),
          claimed(2, 'fg-held', const Duration(minutes: 5), by: 'fg'),
        ]);
        record();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sent, ['fg-held'], reason: 'fg left the bg row alone');
        sent.clear();
        queue.rows.add(
          claimed(3, 'fg-held-2', const Duration(minutes: 5), by: 'fg'),
        );
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(
          sent,
          isNot(contains('fg-held-2')),
          reason: 'bg left the fg row alone',
        );
      },
    );

    test(
      'an old v5 claim (no owner) is left alone by both until it ends',
      () async {
        queue.rows.add(claimed(1, 'v5', const Duration(minutes: 5)));
        record();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sent, isEmpty);
        expect(
          photoRowClaimedByOther(queue.rows.single, 'fg', DateTime.now()),
          isTrue,
        );
      },
    );

    test(
      'a row the other side took after the queue was read is skipped, not failed',
      () async {
        queue.rows.addAll([
          {...row(1, 'del-1'), 'photoId': 'a'},
          {...row(2, 'del-1'), 'photoId': 'b'},
        ]);
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) async {
          sent.add(inv.namedArguments[#photoId] as String);
          // While photo a uploads, the open app takes photo b.
          final b = queue.rows.firstWhere((r) => r['photoId'] == 'b');
          b['claimedUntilMs'] = DateTime.now()
              .add(const Duration(minutes: 5))
              .millisecondsSinceEpoch;
          b['claimedBy'] = 'fg';
          return _FakePhoto();
        });
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sent, ['a'], reason: 'compare-and-set refused b');
        expect(queue.failures[2], isNull, reason: 'skipped, not a failure');
      },
    );

    // TAS-643: after a timeout, the open app carries on with the queue as
    // soon as the slow upload lands (and only if it lands).
    void slowFirst(Completer<CapturedPhotoModel> slow) =>
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) {
          final id = inv.namedArguments[#photoId] as String;
          sent.add(id);
          return id == 'slow' ? slow.future : Future.value(_FakePhoto());
        });

    test('a late success drops its row and the queue carries on', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'slow'},
        {...row(2, 'del-1'), 'photoId': 'next'},
      ]);
      final slow = Completer<CapturedPhotoModel>();
      slowFirst(slow);
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        selfIds: () => {'del-1'},
      );
      await sync.syncPendingPhotos();
      expect(sent, ['slow'], reason: 'the run stopped at the timeout');
      slow.complete(_FakePhoto());
      // TAS-1095: wait for the queue to drain, not a fixed 200 ms (the late
      // path does real file I/O, slow on a loaded Mac).
      await _settle(() => sent.length >= 2 && queue.rows.isEmpty);
      expect(sent, [
        'slow',
        'next',
      ], reason: 'carried on without «مزامنة الآن»');
      expect(queue.rows, isEmpty);
    }, timeout: const Timeout(Duration(seconds: 40)));

    test('a late failure does not re-run (no loop on a weak link)', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'slow'},
        {...row(2, 'del-1'), 'photoId': 'next'},
      ]);
      final slow = Completer<CapturedPhotoModel>();
      slowFirst(slow);
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        selfIds: () => {'del-1'},
      );
      await sync.syncPendingPhotos();
      slow.completeError(
        FirebaseException(plugin: 'firebase_storage', code: 'canceled'),
      );
      // TAS-1095: first make sure the failure reached SyncManager's handler,
      // then leave a re-run (if any) time to show up. A negative check, so no
      // long poll here.
      await slow.future.then((_) {}, onError: (_) {});
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(sent, ['slow']);
      expect(queue.rows, hasLength(2));
    }, timeout: const Timeout(Duration(seconds: 40)));

    // TAS-643 review (2): the background never frees a row whose put may
    // still be running, never starts a put its task cannot finish, never
    // uploads a row it could not claim; the open app does not wait twice
    // on its own running upload.
    void hang() =>
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) {
          sent.add(inv.namedArguments[#photoId] as String);
          return Completer<CapturedPhotoModel>().future;
        });

    test(
      'a background timeout keeps that row held as long as an upload can last',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'slow'});
        hang();
        // The timed-out put stays in the upload map.
        when(
          () => remote.isUploading('slow'),
        ).thenAnswer((_) => sent.contains('slow'));
        final bg = SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        );
        await bg.syncPendingPhotos();
        expect(bg.stillUploading, {
          1,
        }, reason: 'TAS-647: kept as still uploading');
        final held = queue.rows.single;
        expect(
          held['claimedBy'],
          'bg',
          reason: 'not released at the end of the run',
        );
        expect(
          held['claimedUntilMs'] as int,
          // TAS-645: written before the 12 s wait, so it counts from then.
          greaterThan(
            DateTime.now().add(kPhotoOnlineClaim).millisecondsSinceEpoch -
                15000,
          ),
        );
        sent.clear();
        record();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sent, isEmpty, reason: 'the open app leaves it alone');
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );

    // TAS-647: a second background run on the same SyncManager that stops
    // on its own running upload keeps that row held.
    test(
      'a background run stopping on its running upload keeps the row held',
      () async {
        queue.rows.add({
          ...row(1, 'del-1'),
          'photoId': 'running',
          'claimedBy': 'bg',
          'claimedUntilMs': DateTime.now()
              .add(kPhotoOnlineClaim)
              .millisecondsSinceEpoch,
        });
        when(() => remote.isUploading('running')).thenReturn(true);
        record();
        final bg = SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        );
        await bg.syncPendingPhotos();
        expect(sent, isEmpty);
        expect(queue.released, ['bg']);
        expect(
          queue.rows.single['claimedBy'],
          'bg',
          reason: 'not released: its put may still run',
        );
        expect(bg.stillUploading, {1});
      },
    );

    test(
      'the background starts no upload its task time cannot finish',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        record();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
          backgroundBudget: const Duration(seconds: 11),
        ).syncPendingPhotos();
        expect(sent, isEmpty);
        expect(queue.rows, hasLength(1));
      },
    );

    test('a row whose claim cannot be written is not uploaded', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      queue.failClaims = true;
      record();
      await SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        selfIds: () => {'del-1'},
      ).syncPendingPhotos();
      expect(sent, isEmpty);
      expect(queue.failures[1], isNull);
    });

    test(
      'the open app does not wait again on its own running upload',
      () async {
        queue.rows.addAll([
          {...row(1, 'del-1'), 'photoId': 'running'},
          {...row(2, 'del-1'), 'photoId': 'next'},
        ]);
        when(() => remote.isUploading('running')).thenReturn(true);
        record();
        final t0 = DateTime.now();
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(
          sent,
          isEmpty,
          reason: 'stopped: no second upload on the weak link',
        );
        expect(
          DateTime.now().difference(t0),
          lessThan(const Duration(seconds: 2)),
        );
        expect(queue.failures[1], isNull);
      },
    );

    // TAS-645: the long claim is on the row before the put starts, so a
    // task cut in the middle of the put leaves the row held.
    test('the background claim is long before its upload starts', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      int? claimAtPut;
      when(
        () => remote.uploadPhoto(
          organizationUID: any(named: 'organizationUID'),
          companyUID: any(named: 'companyUID'),
          companyName: any(named: 'companyName'),
          companyCode: any(named: 'companyCode'),
          permissionId: any(named: 'permissionId'),
          branchId: any(named: 'branchId'),
          branchName: any(named: 'branchName'),
          delegateUID: any(named: 'delegateUID'),
          delegateName: any(named: 'delegateName'),
          imageFile: any(named: 'imageFile'),
          comment: any(named: 'comment'),
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          capturedAt: any(named: 'capturedAt'),
          timeTrusted: any(named: 'timeTrusted'),
          watermarkFailed: any(named: 'watermarkFailed'),
          photoId: any(named: 'photoId'),
        ),
      ).thenAnswer((_) async {
        claimAtPut = queue.rows.single['claimedUntilMs'] as int?;
        return _FakePhoto();
      });
      final t0 = DateTime.now().millisecondsSinceEpoch;
      await SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      ).syncPendingPhotos();
      expect(claimAtPut, isNotNull);
      expect(
        claimAtPut! - t0,
        greaterThanOrEqualTo(kPhotoOnlineClaim.inMilliseconds - 1000),
      );
    });

    test(
      'the background holds a row long from the start and lets go when it fails',
      () async {
        queue.rows.addAll([
          {...row(1, 'del-1'), 'photoId': 'a'},
        ]);
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenThrow(const SocketException('offline'));
        final before = DateTime.now().millisecondsSinceEpoch;
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        // TAS-645: held long BEFORE the put (a cut task leaves it held), and
        // let go when the row failed for real.
        expect(
          queue.claims[1]! - before,
          greaterThanOrEqualTo(kPhotoOnlineClaim.inMilliseconds - 1000),
        );
        expect(queue.released, ['bg']);
        expect(
          queue.rows.single['claimedBy'],
          isNull,
          reason: 'free for the open app',
        );
      },
    );

    // TAS-631 / TAS-629: a stuck upload ends with `canceled`; that is the
    // network, not a refusal, so it never pushes the row to «فشلت».
    test('canceled (stuck upload ended) does not count', () {
      expect(
        photoSyncErrorCounts(
          FirebaseException(plugin: 'firebase_storage', code: 'canceled'),
        ),
        isFalse,
      );
      expect(
        photoSyncErrorCounts(const CodedServerFailure('m', 'canceled')),
        isFalse,
      );
    });

    // TAS-641 review: a sync holds the row it uploads, and stops the run
    // after a timeout instead of starting more uploads on a weak link.
    test('the sync claims a row before uploading it', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      record();
      final before = DateTime.now().millisecondsSinceEpoch;
      await SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        selfIds: () => {'del-1'},
      ).syncPendingPhotos();
      expect(
        queue.claims[1],
        greaterThan(before + kPhotoPutMaxDuration.inMilliseconds),
      );
    });

    test(
      'a timeout stops the run; the next photo waits for the next run',
      () async {
        queue.rows.addAll([
          {...row(1, 'del-1'), 'photoId': 'slow'},
          {...row(2, 'del-1'), 'photoId': 'next'},
        ]);
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) {
          sent.add(inv.namedArguments[#photoId] as String);
          return Completer<CapturedPhotoModel>().future;
        });
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        ).syncPendingPhotos();
        expect(sent, [
          'slow',
        ], reason: 'the run stopped after the first timeout');
        expect(queue.failures[1], isNull, reason: 'a timeout is not counted');
        expect(queue.rows, hasLength(2));
      },
      timeout: const Timeout(Duration(seconds: 40)),
    );

    test('photoRowClaimed', () {
      final now = DateTime.utc(2026, 11, 30, 2);
      expect(
        photoRowClaimed({
          'claimedUntilMs': now.millisecondsSinceEpoch + 1,
        }, now),
        isTrue,
      );
      expect(
        photoRowClaimed({'claimedUntilMs': now.millisecondsSinceEpoch}, now),
        isFalse,
      );
      expect(photoRowClaimed({'claimedUntilMs': null}, now), isFalse);
      expect(photoRowClaimed({}, now), isFalse);
    });
  });

  // TAS-648: the background task's deadline, the open app's claim timer,
  // and Grok's notes on TAS-647.
  group('task deadline and claim timer (TAS-648)', () {
    final sent = <String>[];
    setUp(sent.clear);

    void record({void Function()? onUpload}) =>
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            timeTrusted: any(named: 'timeTrusted'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
          ),
        ).thenAnswer((inv) async {
          sent.add(inv.namedArguments[#photoId] as String);
          onUpload?.call();
          return _FakePhoto();
        });

    test('the deadline is the task limit less the finally margin', () {
      final start = DateTime.utc(2026, 11, 30, 3);
      expect(
        backgroundSyncDeadline(start),
        start.add(const Duration(seconds: 22)),
      );
    });

    test('a deadline 11 s away starts no upload', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      record();
      await SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
      ).syncPendingPhotos(
        deadline: DateTime.now().add(const Duration(seconds: 11)),
      );
      expect(sent, isEmpty);
      expect(queue.rows, hasLength(1));
    });

    test(
      'the last upload started still ends its wait before the deadline',
      () async {
        final start = DateTime.utc(2026, 11, 30, 3);
        var t = start;
        queue.rows.addAll([
          {...row(1, 'del-1'), 'photoId': 'a'},
          {...row(2, 'del-1'), 'photoId': 'b'},
          {...row(3, 'del-1'), 'photoId': 'c'},
        ]);
        final startedAt = <DateTime>[];
        record(
          onUpload: () {
            startedAt.add(t);
            t = t.add(const Duration(seconds: 5));
          },
        );
        final deadline = start.add(const Duration(seconds: 20));
        await SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
          now: () => t,
        ).syncPendingPhotos(deadline: deadline);
        expect(sent, ['a', 'b'], reason: 'c would wait past the deadline');
        for (final s in startedAt) {
          expect(s.add(kPhotoSyncWait).isAfter(deadline), isFalse);
        }
        expect(queue.rows.map((r) => r['id']), [3]);
      },
    );

    SyncManager openApp(
      FakeAsync async,
      DateTime start, {
      Set<String> Function()? selfIds,
    }) => SyncManager(
      offlineDataSource: queue,
      remoteDataSource: remote,
      selfIds: selfIds ?? () => {'del-1'},
      connectivityChanges: const Stream.empty(),
      now: () => start.add(async.elapsed),
    );

    Map<String, dynamic> heldRow(int id, DateTime until, String? by) => {
      ...row(id, 'del-1'),
      'photoId': 'p$id',
      'claimedUntilMs': until.millisecondsSinceEpoch,
      'claimedBy': by,
    };

    test(
      'a background claim wakes the open app when it ends, not before; a renewed one re-arms',
      () {
        fakeAsync((async) {
          final start = DateTime.utc(2026, 11, 30, 3);
          final until = start.add(const Duration(minutes: 2));
          queue.rows.add(heldRow(1, until, 'bg'));
          final sync = openApp(async, start);
          async.flushMicrotasks();
          expect(sync.claimTimerDue, until);
          final reads = queue.reads;
          // The background renews its claim before the first one ends.
          final renewed = until.add(const Duration(minutes: 3));
          queue.rows.single['claimedUntilMs'] = renewed.millisecondsSinceEpoch;
          async.elapse(
            const Duration(minutes: 2) - const Duration(milliseconds: 1),
          );
          expect(queue.reads, reads, reason: 'not before the claim ends');
          async.elapse(const Duration(milliseconds: 1));
          expect(
            queue.reads,
            greaterThan(reads),
            reason: 'a sync was asked for',
          );
          expect(
            sync.claimTimerDue,
            renewed,
            reason: 'still held: armed again',
          );
          sync.dispose();
        });
      },
    );

    test('a v5 claim with no owner arms the timer', () {
      fakeAsync((async) {
        final start = DateTime.utc(2026, 11, 30, 3);
        queue.rows.add(heldRow(1, start.add(const Duration(minutes: 1)), null));
        final sync = openApp(async, start);
        async.flushMicrotasks();
        expect(sync.claimTimerDue, start.add(const Duration(minutes: 1)));
        sync.dispose();
      });
    });

    test('the open app\'s own claim does not arm it', () {
      fakeAsync((async) {
        final start = DateTime.utc(2026, 11, 30, 3);
        queue.rows.add(heldRow(1, start.add(const Duration(minutes: 1)), 'fg'));
        final sync = openApp(async, start);
        async.flushMicrotasks();
        expect(sync.claimTimerDue, isNull);
        sync.dispose();
      });
    });

    test('a far claim (clock moved back) waits at most kPhotoOnlineClaim', () {
      fakeAsync((async) {
        final start = DateTime.utc(2026, 11, 30, 3);
        queue.rows.add(heldRow(1, start.add(const Duration(hours: 5)), 'bg'));
        final sync = openApp(async, start);
        async.flushMicrotasks();
        expect(sync.claimTimerDue, start.add(kPhotoOnlineClaim));
        sync.dispose();
      });
    });

    test('dispose cancels it; signed out never arms it', () {
      fakeAsync((async) {
        final start = DateTime.utc(2026, 11, 30, 3);
        queue.rows.add(heldRow(1, start.add(const Duration(minutes: 1)), 'bg'));
        final sync = openApp(async, start);
        async.flushMicrotasks();
        expect(sync.claimTimerDue, isNotNull);
        sync.dispose();
        expect(sync.claimTimerDue, isNull);
        final reads = queue.reads;
        async.elapse(const Duration(minutes: 2));
        expect(queue.reads, reads);

        final out = openApp(async, start, selfIds: () => <String>{});
        async.flushMicrotasks();
        expect(out.claimTimerDue, isNull);
        out.dispose();
      });
    });

    test(
      'a row still uploading stays held across runs, and leaves when its put ends',
      () async {
        final now = DateTime.now();
        queue.rows.add(heldRow(1, now.add(kPhotoOnlineClaim), 'bg'));
        final uploading = {'p1'};
        when(() => remote.isUploading(any())).thenAnswer(
          (inv) => uploading.contains(inv.positionalArguments.first),
        );
        record();
        final bg = SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => {'del-1'},
        );
        await bg.syncPendingPhotos();
        expect(bg.stillUploading, {1});

        // A later run stops on an older row before it reaches row 1.
        queue.rows.insert(0, {...row(0, 'del-1'), 'photoId': 'p0'});
        uploading.add('p0');
        await bg.syncPendingPhotos();
        expect(bg.stillUploading, {0, 1});
        expect(
          queue.rows.firstWhere((r) => r['id'] == 1)['claimedBy'],
          'bg',
          reason: 'its put still runs: not released',
        );

        uploading.clear();
        queue.rows.removeAt(0);
        queue.rows.single['claimedUntilMs'] = null;
        await bg.syncPendingPhotos();
        expect(
          bg.stillUploading,
          isEmpty,
          reason: 'left the set when its put ended',
        );
        expect(sent, ['p1']);
      },
    );

    Future<void> rerunsOnce(
      Future<void> Function(
        SyncManager sync,
        StreamController<List<ConnectivityResult>> net,
        void Function() resume,
      )
      poke,
    ) async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'first'});
      final gate = Completer<void>();
      when(
        () => remote.uploadPhoto(
          organizationUID: any(named: 'organizationUID'),
          companyUID: any(named: 'companyUID'),
          companyName: any(named: 'companyName'),
          companyCode: any(named: 'companyCode'),
          permissionId: any(named: 'permissionId'),
          branchId: any(named: 'branchId'),
          branchName: any(named: 'branchName'),
          delegateUID: any(named: 'delegateUID'),
          delegateName: any(named: 'delegateName'),
          imageFile: any(named: 'imageFile'),
          comment: any(named: 'comment'),
          latitude: any(named: 'latitude'),
          longitude: any(named: 'longitude'),
          capturedAt: any(named: 'capturedAt'),
          timeTrusted: any(named: 'timeTrusted'),
          watermarkFailed: any(named: 'watermarkFailed'),
          photoId: any(named: 'photoId'),
        ),
      ).thenAnswer((inv) async {
        sent.add(inv.namedArguments[#photoId] as String);
        if (sent.length == 1) await gate.future;
        return _FakePhoto();
      });
      final net = StreamController<List<ConnectivityResult>>();
      void Function() resume = () {};
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        selfIds: () => {'del-1'},
        connectivityChanges: net.stream,
        watchAppResume: (onResume) {
          resume = onResume;
          return () {};
        },
      );
      final run = sync.syncPendingPhotos();
      await _settle(() => sent.isNotEmpty);
      // A new photo is queued while the first run is busy; that run's list
      // is fixed, so only a rerun uploads it.
      queue.rows.add({...row(2, 'del-1'), 'photoId': 'second'});
      await poke(sync, net, resume);
      await poke(sync, net, resume);
      gate.complete();
      await run;
      await _settle(() => queue.rows.isEmpty);
      expect(sent, [
        'first',
        'second',
      ], reason: 'one rerun, not lost, not doubled');
      expect(queue.rows, isEmpty);
      await net.close();
      sync.dispose();
    }

    test('«إعادة المحاولة» during a sync is not lost', () async {
      await rerunsOnce((sync, _, _) => sync.retryFailed());
    });

    test('the network coming back during a sync is not lost', () async {
      await rerunsOnce((_, net, _) async {
        net.add([ConnectivityResult.wifi]);
        await Future<void>.delayed(Duration.zero);
      });
    });

    // TAS-649: the open app coming back to the screen.
    test('the app coming back during a sync is not lost', () async {
      await rerunsOnce((_, _, resume) async => resume());
    });

    test(
      'the app coming back syncs once; after dispose nothing, and the watcher stops',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        record();
        void Function()? resume;
        var stops = 0;
        final sync = SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          selfIds: () => {'del-1'},
          connectivityChanges: const Stream.empty(),
          watchAppResume: (onResume) {
            resume = onResume;
            return () => stops++;
          },
        );
        expect(resume, isNotNull, reason: 'the open app watches');
        resume!();
        await _settle(() => queue.rows.isEmpty);
        expect(sent, ['a']);

        queue.rows.add({...row(2, 'del-1'), 'photoId': 'b'});
        sync.dispose();
        expect(stops, 1, reason: 'dispose stops the watcher');
        resume!();
        await sync.requestSync();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(sent, ['a'], reason: 'nothing after dispose');
        expect(queue.rows, hasLength(1));
      },
    );

    test('the background never watches the app', () {
      var watched = false;
      SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => {'del-1'},
        watchAppResume: (_) {
          watched = true;
          return () {};
        },
      );
      expect(watched, isFalse);
    });
  });

  // TAS-594: after signing in again, the queued photos show and upload at
  // once, without waiting for the network to change.
  group('sign in / sign out (TAS-594)', () {
    final sent = <String>[];
    setUp(sent.clear);

    void record({
      Future<void> Function(String photoId)? during,
      Object? error,
    }) =>
        when(
          () => remote.uploadPhoto(
            organizationUID: any(named: 'organizationUID'),
            companyUID: any(named: 'companyUID'),
            companyName: any(named: 'companyName'),
            companyCode: any(named: 'companyCode'),
            permissionId: any(named: 'permissionId'),
            branchId: any(named: 'branchId'),
            branchName: any(named: 'branchName'),
            delegateUID: any(named: 'delegateUID'),
            delegateName: any(named: 'delegateName'),
            imageFile: any(named: 'imageFile'),
            comment: any(named: 'comment'),
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            capturedAt: any(named: 'capturedAt'),
            watermarkFailed: any(named: 'watermarkFailed'),
            photoId: any(named: 'photoId'),
            timeTrusted: any(named: 'timeTrusted'),
          ),
        ).thenAnswer((inv) async {
          final id = inv.namedArguments[#photoId] as String;
          sent.add(id);
          await during?.call(id);
          if (error != null) throw error;
          return _FakePhoto();
        });

    // The open app, with a signed-in set the test changes, and the id the
    // token claims give on sign-in.
    late Set<String> ids;
    late String? claimId;
    late int identityReads;
    late StreamController<Object?> users;
    SyncManager openApp() => SyncManager(
      offlineDataSource: queue,
      remoteDataSource: remote,
      selfIds: () => ids,
      connectivityChanges: const Stream.empty(),
      refreshIdentity: () async {
        identityReads++;
        return claimId;
      },
      authUsers: () => users.stream,
    );

    setUp(() {
      ids = <String>{};
      claimId = null;
      identityReads = 0;
      users = StreamController<Object?>.broadcast();
    });
    tearDown(() => users.close());

    test(
      'signed out sync zeroes the count; signing in shows it and uploads',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        record();
        final sync = openApp();
        // Step 3: the network comes back while signed out.
        await sync.requestSync();
        expect(sync.statusNotifier.value.pendingCount, 0);
        expect(sent, isEmpty);

        ids = {'del-1'};
        claimId = 'del-1';
        final counts = <int>[];
        sync.statusNotifier.addListener(
          () => counts.add(sync.statusNotifier.value.pendingCount),
        );
        await sync.onSignedIn();
        expect(identityReads, 1, reason: 'claims read before the sync');
        expect(
          counts.first,
          1,
          reason: 'the banner shows the photo before the upload',
        );
        expect(sent, ['a']);
        expect(queue.rows, isEmpty);
        expect(sync.statusNotifier.value.pendingCount, 0);
        sync.dispose();
      },
    );

    test(
      'the same delegate twice syncs once; after sign-out it syncs again',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        record();
        final sync = openApp();
        ids = {'del-1'};
        claimId = 'del-1';
        await sync.onSignedIn();
        queue.rows.add({
          ...row(3, 'del-1'),
          'photoId': 'c',
          'claimedUntilMs': null,
        });
        // Same id again: a count refresh only, no sync.
        await sync.onSignedIn();
        expect(sent, ['a'], reason: 'same id: no second sync');
        queue.rows.removeWhere((r) => r['id'] == 3);

        sync.onSignedOut();
        queue.rows.add({...row(2, 'del-1'), 'photoId': 'b'});
        await sync.onSignedIn();
        expect(sent, ['a', 'b']);
        sync.dispose();
      },
    );

    test(
      'no Firebase user yet (auto-login timeout): waits for it, then syncs',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        record();
        final sync = openApp();
        final signingIn = sync.onSignedIn();
        await Future<void>.delayed(Duration.zero);
        expect(sent, isEmpty, reason: 'no user, no id: nothing uploads');
        // Firebase restores the user a moment later.
        ids = {'del-1'};
        claimId = 'del-1';
        users.add(Object());
        await signingIn;
        expect(sent, ['a']);
        expect(queue.rows, isEmpty);
        sync.dispose();
      },
    );

    test(
      'signed out while waiting for the user: the late user does nothing',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        record();
        final sync = openApp();
        final signingIn = sync.onSignedIn();
        await Future<void>.delayed(Duration.zero);
        sync.onSignedOut();
        ids = {'del-1'};
        claimId = 'del-1';
        users.add(Object());
        await signingIn;
        expect(sent, isEmpty);
        sync.dispose();
      },
    );

    test(
      'forgetSignedIn: the same delegate signing in again syncs again',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        record();
        final sync = openApp();
        ids = {'del-1'};
        claimId = 'del-1';
        await sync.onSignedIn();
        // Auto-login's device mismatch signed Firebase out (no AuthUnauthenticated).
        sync.forgetSignedIn();
        queue.rows.add({...row(2, 'del-1'), 'photoId': 'b'});
        await sync.onSignedIn();
        expect(sent, ['a', 'b']);
        sync.dispose();
      },
    );

    test('a colleague row is not uploaded on sign-in', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'mine'},
        {...row(2, 'del-2'), 'photoId': 'theirs'},
      ]);
      record();
      final sync = openApp();
      ids = {'del-1'};
      claimId = 'del-1';
      await sync.onSignedIn();
      expect(sent, ['mine']);
      expect(queue.rows.map((r) => r['id']), [2]);
      sync.dispose();
    });

    test(
      'sign-out clears the counts at once, and a late read keeps them at 0',
      () async {
        queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
        ids = {'del-1'};
        final sync = openApp();
        await sync.refreshPendingCount();
        expect(sync.statusNotifier.value.pendingCount, 1);
        // The bloc emits AuthUnauthenticated first; Firebase signs out later,
        // so the Firebase ids still hold del-1 here.
        sync.onSignedOut();
        expect(sync.statusNotifier.value.pendingCount, 0);
        expect(sync.statusNotifier.value.failedCount, 0);
        await sync.refreshPendingCount();
        await sync.requestSync();
        expect(
          sync.statusNotifier.value.pendingCount,
          0,
          reason: 'no late read puts it back',
        );
        sync.dispose();
      },
    );

    test(
      'sign-out during a run stops it before the next row, while Firebase still has the user',
      () async {
        queue.rows.addAll([
          {...row(1, 'del-1'), 'photoId': 'a'},
          {...row(2, 'del-1'), 'photoId': 'b'},
        ]);
        ids = {'del-1'};
        claimId = 'del-1';
        late SyncManager sync;
        record(during: (_) async => sync.onSignedOut());
        sync = openApp();
        await sync.syncPendingPhotos();
        expect(sent, ['a'], reason: 'b waits for its owner');
        expect(queue.rows.map((r) => r['id']), [2]);
        expect(queue.failures, isEmpty);
        expect(
          sync.statusNotifier.value.pendingCount,
          0,
          reason: 'the run end does not put it back',
        );
        sync.dispose();
      },
    );

    test(
      'signing out during a run stops it; no failure is counted, not even for the running row',
      () async {
        queue.rows.addAll([
          {...row(1, 'del-1'), 'photoId': 'running'},
          {...row(2, 'del-1'), 'photoId': 'next'},
        ]);
        ids = {'del-1'};
        // The delegate signs out while photo "running" uploads: the rules then
        // refuse it with permission-denied.
        record(
          during: (_) async => ids = <String>{},
          error: FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
        final sync = SyncManager(
          offlineDataSource: queue,
          remoteDataSource: remote,
          isBackground: true,
          selfIds: () => ids,
        );
        await sync.syncPendingPhotos();
        expect(sent, ['running'], reason: 'the next row waits for its owner');
        expect(queue.failures, isEmpty, reason: 'not counted toward the limit');
        expect(queue.rows, hasLength(2));
      },
    );

    test('a refusal while still signed in still counts', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      ids = {'del-1'};
      record(
        error: FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
        ),
      );
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => ids,
      );
      await sync.syncPendingPhotos();
      expect(queue.failures[1], 1);
    });

    test('another delegate signs in during a run: the old rows stop', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'a'},
        {...row(2, 'del-1'), 'photoId': 'b'},
      ]);
      ids = {'del-1'};
      record(during: (_) async => ids = {'del-2'});
      final sync = SyncManager(
        offlineDataSource: queue,
        remoteDataSource: remote,
        isBackground: true,
        selfIds: () => ids,
      );
      await sync.syncPendingPhotos();
      expect(sent, ['a']);
      expect(queue.rows.map((r) => r['id']), [2]);
      expect(queue.failures, isEmpty);
    });
  });
}

class _FakePhoto extends Fake implements CapturedPhotoModel {}

/// Polls [done] every 20 ms until it holds or [max] passes (TAS-1095). Used
/// instead of a fixed delay where the code under test does real file I/O.
Future<void> _settle(
  bool Function() done, {
  Duration max = const Duration(seconds: 10),
}) async {
  final end = DateTime.now().add(max);
  while (!done() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
