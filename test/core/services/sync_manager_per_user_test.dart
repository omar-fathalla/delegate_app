import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/models/captured_photo_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRemote extends Mock implements PhotoPermissionRemoteDataSource {}

/// In-memory queue with the same contract as the SQLite one.
class _FakeQueue extends PhotoOfflineDataSource {
  final rows = <Map<String, dynamic>>[];
  final failures = <int, int>{};

  @override
  Future<List<Map<String, dynamic>>> getPendingPhotos() async => rows;

  @override
  Future<List<Map<String, dynamic>>> getPendingPhotosForDelegates(Set<String> ids) async => rows
      .where((r) => ids.contains(r['delegateUID']))
      .map((r) => {...r, 'attempts': failures[r['id']] ?? 0})
      .toList();

  @override
  Future<void> recordFailure(int id, String error, {required bool countAttempt}) async {
    if (countAttempt) failures[id] = (failures[id] ?? 0) + 1;
  }

  @override
  Future<void> resetAttempts(Set<String> ids) async => failures.clear();

  @override
  Future<void> deletePendingPhoto(int id) async => rows.removeWhere((r) => r['id'] == id);

  final claims = <int, int>{};
  final released = <String>[];

  /// Same compare-and-set as the SQLite one, on the in-memory row.
  bool failClaims = false;

  @override
  Future<bool> claimRow(int id, int untilMs, String by, {int? nowMs}) async {
    if (failClaims) throw StateError('db busy');
    final r = rows.firstWhere((r) => r['id'] == id);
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
    for (final r in rows.where((r) => r['claimedBy'] == by && !except.contains(r['id']))) {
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

  void uploadsOk() => when(() => remote.uploadPhoto(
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
      )).thenAnswer((_) async => _FakePhoto());

  test('uploads only the signed-in delegate rows; a colleague rows stay', () async {
    queue.rows.addAll([row(1, 'del-1'), row(2, 'del-2')]);
    uploadsOk();
    final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
        selfIds: () => {'del-1'});
    await sync.syncPendingPhotos();
    expect(queue.rows.map((r) => r['id']), [2], reason: 'del-2 photo waits for its owner');
    expect(sync.statusNotifier.value.pendingCount, 0, reason: 'the count is per user');
  });

  test('signed out: nothing uploads, nothing is deleted', () async {
    queue.rows.addAll([row(1, 'del-1')]);
    final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
        selfIds: () => <String>{});
    await sync.syncPendingPhotos();
    expect(queue.rows, hasLength(1));
    verifyNever(() => remote.uploadPhoto(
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
          watermarkFailed: any(named: 'watermarkFailed'),
          photoId: any(named: 'photoId'),
        ));
  });

  test('permission-denied counts toward the limit; then the row waits for retry', () async {
    queue.rows.add(row(1, 'del-1'));
    when(() => remote.uploadPhoto(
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
        )).thenThrow(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
    final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
        selfIds: () => {'del-1'});
    for (var i = 0; i < kPhotoSyncMaxAttempts + 2; i++) {
      await sync.syncPendingPhotos();
    }
    expect(queue.failures[1], kPhotoSyncMaxAttempts, reason: 'stops retrying at the limit');
    expect(sync.statusNotifier.value.failedCount, 1);
    expect(queue.rows, hasLength(1), reason: 'never deleted');

    uploadsOk();
    await sync.retryFailed();
    expect(queue.rows, isEmpty);
  });

  // TAS-537: the upload stores when the photo was taken, not the sync time.
  group('capture time and watermark flag (TAS-537)', () {
    DateTime? sentAt;
    bool? sentFlag;
    void captureUpload() => when(() => remote.uploadPhoto(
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
        )).thenAnswer((inv) async {
          sentAt = inv.namedArguments[#capturedAt] as DateTime;
          sentFlag = inv.namedArguments[#watermarkFailed] as bool;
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
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sentAt?.millisecondsSinceEpoch, shot, reason: 'capture time, not queue/sync time');
      expect(sentFlag, isTrue);
      expect(queue.rows, isEmpty);
    });

    test('old row without capturedAtMs falls back to timestamp, flag false', () async {
      queue.rows.add({...row(1, 'del-1'), 'timestamp': 1764450000000});
      captureUpload();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sentAt?.millisecondsSinceEpoch, 1764450000000);
      expect(sentFlag, isFalse);
    });

    test('pendingPhotoCapturedAt prefers capturedAtMs', () {
      expect(pendingPhotoCapturedAt({'timestamp': 5, 'capturedAtMs': 3}).millisecondsSinceEpoch, 3);
      expect(pendingPhotoCapturedAt({'timestamp': 5, 'capturedAtMs': null}).millisecondsSinceEpoch, 5);
      expect(pendingPhotoCapturedAt({'timestamp': 5}).isUtc, isTrue);
    });

    // TAS-555: a row with neither time does not throw.
    test('pendingPhotoCapturedAt without any time falls back to now', () {
      final before = DateTime.now().millisecondsSinceEpoch;
      final t = pendingPhotoCapturedAt({'capturedAtMs': null, 'timestamp': null});
      expect(t.millisecondsSinceEpoch, greaterThanOrEqualTo(before));
    });
  });

  // TAS-554: every try of a queued photo uses one fixed id.
  group('fixed photo id (TAS-554)', () {
    final sentIds = <String>[];
    void recordIds({Object? error}) => when(() => remote.uploadPhoto(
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
        )).thenAnswer((inv) async {
          sentIds.add(inv.namedArguments[#photoId] as String);
          if (error != null) throw error;
          return _FakePhoto();
        });

    setUp(sentIds.clear);

    test('a row with photoId sends that id', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'uuid-a'});
      recordIds();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'}, newPhotoId: () => fail('no new id for a row that has one'))
          .syncPendingPhotos();
      expect(sentIds, ['uuid-a']);
    });

    test('an old row (v3, no photoId) gets one id, stored before the first try and kept', () async {
      queue.rows.add(row(1, 'del-1'));
      var made = 0;
      final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
          selfIds: () => {'del-1'}, newPhotoId: () => 'uuid-${++made}');
      recordIds(error: const SocketException('offline'));
      await sync.syncPendingPhotos();
      expect(queue.rows.single['photoId'], 'uuid-1', reason: 'saved in the row');
      recordIds();
      await sync.syncPendingPhotos();
      expect(sentIds, ['uuid-1', 'uuid-1'], reason: 'the retry reuses the id');
      expect(queue.rows, isEmpty);
    });

    test('two syncs at the same moment upload a row once', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'uuid-a'});
      final gate = Completer<void>();
      when(() => remote.uploadPhoto(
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
          )).thenAnswer((inv) async {
        sentIds.add(inv.namedArguments[#photoId] as String);
        await gate.future;
        return _FakePhoto();
      });
      final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
          selfIds: () => {'del-1'});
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
        () => throwFirestoreFailure(FirebaseException(plugin: 'x', code: 'invalid-argument'), 'm'),
        throwsA(isA<CodedServerFailure>().having((f) => f.code, 'code', 'invalid-argument')),
      );
    });

    test('a coded refusal counts; a plain or network failure does not', () {
      expect(photoSyncErrorCounts(const CodedServerFailure('m', 'permission-denied')), isTrue);
      expect(photoSyncErrorCounts(const CodedServerFailure('m', 'unavailable')), isFalse);
      // TAS-554 review (minor 2): Storage's refusal code counts too.
      expect(photoSyncErrorCounts(const CodedServerFailure('m', 'unauthorized')), isTrue);
      expect(photoSyncErrorCounts(const CodedServerFailure('m', 'unauthenticated')), isFalse);
      expect(photoSyncErrorCounts(const CodedServerFailure('m', 'retry-limit-exceeded')), isFalse);
      expect(photoSyncErrorCounts(const ServerFailure('m')), isFalse);
    });

    test('a row the rules refuse stops at the limit', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'uuid-a'});
      when(() => remote.uploadPhoto(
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
          )).thenThrow(const CodedServerFailure('m (خطأ في الصلاحيات)', 'permission-denied'));
      final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
          selfIds: () => {'del-1'});
      for (var i = 0; i < kPhotoSyncMaxAttempts + 2; i++) {
        await sync.syncPendingPhotos();
      }
      expect(queue.failures[1], kPhotoSyncMaxAttempts);
      expect(sync.statusNotifier.value.failedCount, 1);
    });
  });

  test('network errors do not count', () {
    expect(photoSyncErrorCounts(FirebaseException(plugin: 'x', code: 'unavailable')), isFalse);
    expect(photoSyncErrorCounts(const SocketException('offline')), isFalse);
    expect(photoSyncErrorCounts(FirebaseException(plugin: 'x', code: 'permission-denied')), isTrue);
  });

  test('queue migration v2 -> v3 adds the new columns and keeps the rows', () {
    final v2 = PhotoOfflineDataSource.upgradeStatements(2).take(4).toList();
    expect(v2.every((s) => s.startsWith('ALTER TABLE pending_photos ADD COLUMN')), isTrue);
    expect(v2.join(), allOf(contains('capturedAtMs'), contains('watermarkFailed'), contains('attempts'), contains('lastError')));
    expect(PhotoOfflineDataSource.upgradeStatements(1), hasLength(9));
    expect(PhotoOfflineDataSource.upgradeStatements(6), isEmpty);
  });

  // TAS-554: v3 -> v4 adds the photo's fixed id.
  test('queue migration v3 -> v4 adds photoId first', () {
    expect(PhotoOfflineDataSource.upgradeStatements(3).first,
        'ALTER TABLE pending_photos ADD COLUMN photoId TEXT');
    expect(PhotoOfflineDataSource.upgradeStatements(2), hasLength(7));
  });

  // TAS-629: v4 -> v5 adds the online try's claim, nothing else.
  test('queue migration v4 -> v5 adds claimedUntilMs only', () {
    expect(PhotoOfflineDataSource.upgradeStatements(4).first,
        'ALTER TABLE pending_photos ADD COLUMN claimedUntilMs INTEGER');
    expect(PhotoOfflineDataSource.upgradeStatements(3), hasLength(3));
  });

  // TAS-643: v5 -> v6 adds who holds the claim, nothing else.
  test('queue migration v5 -> v6 adds claimedBy only', () {
    expect(PhotoOfflineDataSource.upgradeStatements(5),
        ['ALTER TABLE pending_photos ADD COLUMN claimedBy TEXT']);
    expect(PhotoOfflineDataSource.schemaVersion, 6);
  });

  // TAS-629: the background sync (own isolate) leaves a row alone while the
  // online try that saved it may still run; the foreground sync does not.
  group('claimed rows (TAS-629)', () {
    final sent = <String>[];
    void record() => when(() => remote.uploadPhoto(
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
        )).thenAnswer((inv) async {
          sent.add(inv.namedArguments[#photoId] as String);
          return _FakePhoto();
        });
    setUp(sent.clear);

    Map<String, dynamic> claimed(int id, String photoId, Duration left, {String? by}) => {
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
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, ['expired']);
      expect(queue.rows.map((r) => r['photoId']), ['held']);
    });

    test('foreground uploads a row it holds itself (shares the upload map)', () async {
      queue.rows.add(claimed(1, 'held', const Duration(minutes: 5), by: 'fg'));
      record();
      final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote,
          selfIds: () => {'del-1'});
      await sync.syncPendingPhotos();
      expect(sent, ['held']);
    });

    // TAS-643: the claim protects both ways.
    test('foreground skips a row the background holds; background skips fg', () async {
      queue.rows.addAll([
        claimed(1, 'bg-held', const Duration(seconds: 50), by: 'bg'),
        claimed(2, 'fg-held', const Duration(minutes: 5), by: 'fg'),
      ]);
      record();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, ['fg-held'], reason: 'fg left the bg row alone');
      sent.clear();
      queue.rows.add(claimed(3, 'fg-held-2', const Duration(minutes: 5), by: 'fg'));
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, isNot(contains('fg-held-2')), reason: 'bg left the fg row alone');
    });

    test('an old v5 claim (no owner) is left alone by both until it ends', () async {
      queue.rows.add(claimed(1, 'v5', const Duration(minutes: 5)));
      record();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, isEmpty);
      expect(photoRowClaimedByOther(queue.rows.single, 'fg', DateTime.now()), isTrue);
    });

    test('a row the other side took after the queue was read is skipped, not failed', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'a'},
        {...row(2, 'del-1'), 'photoId': 'b'},
      ]);
      when(() => remote.uploadPhoto(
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
          )).thenAnswer((inv) async {
        sent.add(inv.namedArguments[#photoId] as String);
        // While photo a uploads, the open app takes photo b.
        final b = queue.rows.firstWhere((r) => r['photoId'] == 'b');
        b['claimedUntilMs'] = DateTime.now().add(const Duration(minutes: 5)).millisecondsSinceEpoch;
        b['claimedBy'] = 'fg';
        return _FakePhoto();
      });
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, ['a'], reason: 'compare-and-set refused b');
      expect(queue.failures[2], isNull, reason: 'skipped, not a failure');
    });

    // TAS-643: after a timeout, the open app carries on with the queue as
    // soon as the slow upload lands (and only if it lands).
    void slowFirst(Completer<CapturedPhotoModel> slow) => when(() => remote.uploadPhoto(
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
        )).thenAnswer((inv) {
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
      final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote,
          selfIds: () => {'del-1'});
      await sync.syncPendingPhotos();
      expect(sent, ['slow'], reason: 'the run stopped at the timeout');
      slow.complete(_FakePhoto());
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(sent, ['slow', 'next'], reason: 'carried on without «مزامنة الآن»');
      expect(queue.rows, isEmpty);
    }, timeout: const Timeout(Duration(seconds: 40)));

    test('a late failure does not re-run (no loop on a weak link)', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'slow'},
        {...row(2, 'del-1'), 'photoId': 'next'},
      ]);
      final slow = Completer<CapturedPhotoModel>();
      slowFirst(slow);
      final sync = SyncManager(offlineDataSource: queue, remoteDataSource: remote,
          selfIds: () => {'del-1'});
      await sync.syncPendingPhotos();
      slow.completeError(FirebaseException(plugin: 'firebase_storage', code: 'canceled'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(sent, ['slow']);
      expect(queue.rows, hasLength(2));
    }, timeout: const Timeout(Duration(seconds: 40)));

    // TAS-643 review (2): the background never frees a row whose put may
    // still be running, never starts a put its task cannot finish, never
    // uploads a row it could not claim; the open app does not wait twice
    // on its own running upload.
    void hang() => when(() => remote.uploadPhoto(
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
        )).thenAnswer((inv) {
          sent.add(inv.namedArguments[#photoId] as String);
          return Completer<CapturedPhotoModel>().future;
        });

    test('a background timeout keeps that row held as long as an upload can last', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'slow'});
      hang();
      final bg = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
          selfIds: () => {'del-1'});
      await bg.syncPendingPhotos();
      expect(bg.stillUploading, {1}, reason: 'TAS-647: kept as still uploading');
      final held = queue.rows.single;
      expect(held['claimedBy'], 'bg', reason: 'not released at the end of the run');
      expect(held['claimedUntilMs'] as int,
          // TAS-645: written before the 12 s wait, so it counts from then.
          greaterThan(DateTime.now().add(kPhotoOnlineClaim).millisecondsSinceEpoch - 15000));
      sent.clear();
      record();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, isEmpty, reason: 'the open app leaves it alone');
    }, timeout: const Timeout(Duration(seconds: 40)));

    // TAS-647: a second background run on the same SyncManager that stops
    // on its own running upload keeps that row held.
    test('a background run stopping on its running upload keeps the row held', () async {
      queue.rows.add({
        ...row(1, 'del-1'),
        'photoId': 'running',
        'claimedBy': 'bg',
        'claimedUntilMs': DateTime.now().add(kPhotoOnlineClaim).millisecondsSinceEpoch,
      });
      when(() => remote.isUploading('running')).thenReturn(true);
      record();
      final bg = SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
          selfIds: () => {'del-1'});
      await bg.syncPendingPhotos();
      expect(sent, isEmpty);
      expect(queue.released, ['bg']);
      expect(queue.rows.single['claimedBy'], 'bg', reason: 'not released: its put may still run');
      expect(bg.stillUploading, {1});
    });

    test('the background starts no upload its task time cannot finish', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      record();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'}, backgroundBudget: const Duration(seconds: 11))
          .syncPendingPhotos();
      expect(sent, isEmpty);
      expect(queue.rows, hasLength(1));
    });

    test('a row whose claim cannot be written is not uploaded', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      queue.failClaims = true;
      record();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, isEmpty);
      expect(queue.failures[1], isNull);
    });

    test('the open app does not wait again on its own running upload', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'running'},
        {...row(2, 'del-1'), 'photoId': 'next'},
      ]);
      when(() => remote.isUploading('running')).thenReturn(true);
      record();
      final t0 = DateTime.now();
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, isEmpty, reason: 'stopped: no second upload on the weak link');
      expect(DateTime.now().difference(t0), lessThan(const Duration(seconds: 2)));
      expect(queue.failures[1], isNull);
    });

    // TAS-645: the long claim is on the row before the put starts, so a
    // task cut in the middle of the put leaves the row held.
    test('the background claim is long before its upload starts', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      int? claimAtPut;
      when(() => remote.uploadPhoto(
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
          )).thenAnswer((_) async {
        claimAtPut = queue.rows.single['claimedUntilMs'] as int?;
        return _FakePhoto();
      });
      final t0 = DateTime.now().millisecondsSinceEpoch;
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(claimAtPut, isNotNull);
      expect(claimAtPut! - t0, greaterThanOrEqualTo(kPhotoOnlineClaim.inMilliseconds - 1000));
    });

    test('the background holds a row long from the start and lets go when it fails', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'a'},
      ]);
      when(() => remote.uploadPhoto(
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
          )).thenThrow(const SocketException('offline'));
      final before = DateTime.now().millisecondsSinceEpoch;
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      // TAS-645: held long BEFORE the put (a cut task leaves it held), and
      // let go when the row failed for real.
      expect(queue.claims[1]! - before,
          greaterThanOrEqualTo(kPhotoOnlineClaim.inMilliseconds - 1000));
      expect(queue.released, ['bg']);
      expect(queue.rows.single['claimedBy'], isNull, reason: 'free for the open app');
    });

    // TAS-631 / TAS-629: a stuck upload ends with `canceled`; that is the
    // network, not a refusal, so it never pushes the row to «فشلت».
    test('canceled (stuck upload ended) does not count', () {
      expect(photoSyncErrorCounts(FirebaseException(plugin: 'firebase_storage', code: 'canceled')),
          isFalse);
      expect(photoSyncErrorCounts(const CodedServerFailure('m', 'canceled')), isFalse);
    });

    // TAS-641 review: a sync holds the row it uploads, and stops the run
    // after a timeout instead of starting more uploads on a weak link.
    test('the sync claims a row before uploading it', () async {
      queue.rows.add({...row(1, 'del-1'), 'photoId': 'a'});
      record();
      final before = DateTime.now().millisecondsSinceEpoch;
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(queue.claims[1], greaterThan(before + kPhotoPutMaxDuration.inMilliseconds));
    });

    test('a timeout stops the run; the next photo waits for the next run', () async {
      queue.rows.addAll([
        {...row(1, 'del-1'), 'photoId': 'slow'},
        {...row(2, 'del-1'), 'photoId': 'next'},
      ]);
      when(() => remote.uploadPhoto(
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
          )).thenAnswer((inv) {
        sent.add(inv.namedArguments[#photoId] as String);
        return Completer<CapturedPhotoModel>().future;
      });
      await SyncManager(offlineDataSource: queue, remoteDataSource: remote, isBackground: true,
              selfIds: () => {'del-1'})
          .syncPendingPhotos();
      expect(sent, ['slow'], reason: 'the run stopped after the first timeout');
      expect(queue.failures[1], isNull, reason: 'a timeout is not counted');
      expect(queue.rows, hasLength(2));
    }, timeout: const Timeout(Duration(seconds: 40)));

    test('photoRowClaimed', () {
      final now = DateTime.utc(2026, 11, 30, 2);
      expect(photoRowClaimed({'claimedUntilMs': now.millisecondsSinceEpoch + 1}, now), isTrue);
      expect(photoRowClaimed({'claimedUntilMs': now.millisecondsSinceEpoch}, now), isFalse);
      expect(photoRowClaimed({'claimedUntilMs': null}, now), isFalse);
      expect(photoRowClaimed({}, now), isFalse);
    });
  });
}

class _FakePhoto extends Fake implements CapturedPhotoModel {}
