import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';
import 'package:flutter/foundation.dart';
import 'photo_cache_manager.dart';

class SyncState {
  final int pendingCount;
  final bool isSyncing;
  final int syncedCount;
  final int totalToSync;

  /// TAS-369: rows that hit the attempt limit; they wait for «إعادة المحاولة».
  final int failedCount;

  const SyncState({
    this.pendingCount = 0,
    this.isSyncing = false,
    this.syncedCount = 0,
    this.totalToSync = 0,
    this.failedCount = 0,
  });

  SyncState copyWith({
    int? pendingCount,
    bool? isSyncing,
    int? syncedCount,
    int? totalToSync,
    int? failedCount,
  }) {
    return SyncState(
      pendingCount: pendingCount ?? this.pendingCount,
      isSyncing: isSyncing ?? this.isSyncing,
      syncedCount: syncedCount ?? this.syncedCount,
      totalToSync: totalToSync ?? this.totalToSync,
      failedCount: failedCount ?? this.failedCount,
    );
  }
}

/// TAS-369: after this many counted failures a row stops retrying on its
/// own (network errors are not counted).
const int kPhotoSyncMaxAttempts = 5;

/// True when retrying will not help (rules refused, bad data), so the
/// attempt counts toward [kPhotoSyncMaxAttempts].
bool photoSyncErrorCounts(Object error) {
  // TAS-554 review: Storage refuses an upload with `unauthorized`
  // (Firestore says `permission-denied`); both are final.
  const refusals = {
    'permission-denied',
    'unauthorized',
    'invalid-argument',
    'failed-precondition',
    'not-found',
  };
  if (error is FirebaseException) return refusals.contains(error.code);
  // TAS-554: uploadPhoto turns a FirebaseException into a failure; before,
  // the code was lost and a refused row retried forever.
  if (error is CodedServerFailure) return refusals.contains(error.code);
  return false;
}

/// TAS-629: true while the online try that saved [row] still holds it.
bool photoRowClaimed(Map<String, dynamic> row, DateTime now) {
  final until = row['claimedUntilMs'] as int?;
  return until != null && until > now.millisecondsSinceEpoch;
}

/// TAS-643: true while someone other than [me] (`fg` / `bg`) holds [row].
/// A claim with no `claimedBy` (a v5 row) has an unknown owner: both sides
/// leave it alone until it ends.
bool photoRowClaimedByOther(Map<String, dynamic> row, String me, DateTime now) {
  if (!photoRowClaimed(row, now)) return false;
  return row['claimedBy'] != me;
}

/// TAS-643 review: how long one photo's upload is waited for in a run.
const Duration kPhotoSyncWait = Duration(seconds: 12);

/// TAS-643 review: the part of the Workmanager task (25 s, main.dart, of
/// which Firebase init may take 8 s) a background run may use. A new upload
/// starts only if a whole [kPhotoSyncWait] still fits, so the task is not
/// cut in the middle of a put.
const Duration kPhotoBackgroundBudget = Duration(seconds: 15);

/// TAS-537: when a queued photo was taken. Rows saved before the capture
/// time was kept (`capturedAtMs` null) fall back to the time they were
/// queued (`timestamp`, device clock). TAS-555: a row with neither (should
/// not happen, `timestamp` is NOT NULL) uses now instead of throwing.
DateTime pendingPhotoCapturedAt(Map<String, dynamic> row) {
  final ms = (row['capturedAtMs'] as int?) ??
      (row['timestamp'] as int?) ??
      DateTime.now().millisecondsSinceEpoch;
  return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}

class SyncManager {
  final PhotoOfflineDataSource offlineDataSource;
  final PhotoPermissionRemoteDataSource remoteDataSource;
  StreamSubscription? _connectivitySubscription;
  final ValueNotifier<SyncState> statusNotifier = ValueNotifier(const SyncState());

  /// Ids of the signed-in delegate (uid + delegateId claim). Empty = signed
  /// out: nothing is uploaded and the rows wait for their owner (TAS-369).
  final Set<String> Function() _selfIds;

  /// TAS-554: set before the first `await`, so a second call (connection
  /// back + «مزامنة الآن» at the same moment) returns at once instead of
  /// uploading the same rows again. [SyncState.isSyncing] is set later and
  /// only for the screen.
  bool _running = false;

  /// TAS-554: the fixed id of a queued photo; rows saved before v4 get one
  /// stored before their first try. Overridable in tests.
  final String Function() _newPhotoId;

  /// TAS-629: the Workmanager sync runs in its own isolate, with its own
  /// upload map, so it skips rows the online try still holds
  /// (`claimedUntilMs`). The foreground sync shares the map with that try.
  final bool _isBackground;

  /// TAS-643 review: see [kPhotoBackgroundBudget]; tests shorten it.
  final Duration _backgroundBudget;

  /// TAS-643 review: rows whose background upload timed out but may still
  /// run; their claim is kept when the run lets go of the others.
  final Set<int> _stillUploading = {};

  @visibleForTesting
  Set<int> get stillUploading => Set.unmodifiable(_stillUploading);

  /// TAS-643: `fg` (open app: this sync and the camera's online try, which
  /// share one upload map) or `bg` (Workmanager).
  String get _me => _isBackground ? 'bg' : 'fg';

  /// TAS-643: a sync was asked for while one was running (a late upload
  /// finished); run again when this one ends.
  bool _rerunRequested = false;

  /// TAS-643: runs a sync now, or right after the running one.
  void requestSync() {
    if (_running || statusNotifier.value.isSyncing) {
      _rerunRequested = true;
      return;
    }
    unawaited(syncPendingPhotos());
  }

  SyncManager({
    required this.offlineDataSource,
    required this.remoteDataSource,
    bool isBackground = false,
    Set<String> Function()? selfIds,
    String Function()? newPhotoId,
    Duration backgroundBudget = kPhotoBackgroundBudget,
  })  : _selfIds = selfIds ?? DelegateIdentity.selfIds,
        _backgroundBudget = backgroundBudget,
        _newPhotoId = newPhotoId ?? newCapturedPhotoId,
        _isBackground = isBackground {
    refreshPendingCount();

    if (!isBackground) {
      // Listen for internet connection restoration when the app is in foreground
      _connectivitySubscription = Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> results) {
        if (results.contains(ConnectivityResult.mobile) || results.contains(ConnectivityResult.wifi)) {
          // TAS-647: not lost when a sync is already running.
          requestSync();
        }
      });
    }
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    statusNotifier.dispose();
  }

  Future<List<Map<String, dynamic>>> _mine() =>
      offlineDataSource.getPendingPhotosForDelegates(_selfIds());

  static int _attempts(Map<String, dynamic> row) => (row['attempts'] as int?) ?? 0;

  Future<void> refreshPendingCount() async {
    try {
      final pending = await _mine();
      statusNotifier.value = statusNotifier.value.copyWith(
        pendingCount: pending.length,
        failedCount: pending.where((r) => _attempts(r) >= kPhotoSyncMaxAttempts).length,
      );
    } catch (_) {}
  }

  /// «فشلت، اضغط لإعادة المحاولة»: clears the attempt counter, then syncs.
  Future<void> retryFailed() async {
    await offlineDataSource.resetAttempts(_selfIds());
    await syncPendingPhotos();
  }

  Future<void> syncPendingPhotos() async {
    if (_running || statusNotifier.value.isSyncing) return;
    _running = true;

    try {
      // TAS-369: the signed-in delegate's rows only, and not the ones that
      // already failed too often (they wait for «إعادة المحاولة»).
      final pendingPhotos = (await _mine())
          .where((r) => _attempts(r) < kPhotoSyncMaxAttempts)
          .where((r) => !photoRowClaimedByOther(r, _me, DateTime.now()))
          .toList();

      if (pendingPhotos.isEmpty) {
        await refreshPendingCount();
        return;
      }

      final total = pendingPhotos.length;
      statusNotifier.value = statusNotifier.value.copyWith(
        isSyncing: true,
        pendingCount: total,
        totalToSync: total,
        syncedCount: 0,
      );

      debugPrint('SyncManager: Found $total pending photos to sync.');

      int completed = 0;
      final started = DateTime.now();
      _stillUploading.clear();
      for (var photoData in pendingPhotos) {
        final id = photoData['id'] as int;
        // TAS-643 review: in the background, do not start an upload the
        // task's time cannot finish.
        if (_isBackground &&
            DateTime.now().difference(started) + kPhotoSyncWait >
                _backgroundBudget) {
          break;
        }
        try {
          File? file = await PhotoCacheManager.resolveLocalPhotoFile(photoData['imagePath']);
          file ??= File(photoData['imagePath']);
          if (!await file.exists()) {
            debugPrint('SyncManager: File not found for pending photo ID $id. Deleting record.');
            await offlineDataSource.deletePendingPhoto(id);
            completed++;
            statusNotifier.value = statusNotifier.value.copyWith(
              syncedCount: completed,
              pendingCount: total - completed,
            );
            continue;
          }

          // TAS-554: the same id on every try of this row.
          final stored = photoData['photoId'] as String?;
          final photoId = (stored != null && stored.isNotEmpty)
              ? stored
              : await offlineDataSource.ensurePhotoId(id, _newPhotoId());

          // TAS-643: hold the row (compare-and-set). If the other side took
          // it after this run read the queue, leave it to them: no second
          // upload of the same object (a new token, TAS-606), no failure.
          // TAS-643 review: this side's own upload of the photo is still
          // running (an earlier run timed out on it): do not wait on it
          // again; stop the run, its late success carries on the queue.
          if (remoteDataSource.isUploading(photoId)) {
            // TAS-647: in the background, that upload's row stays held when
            // this run lets go of the others (finally).
            if (_isBackground) _stillUploading.add(id);
            break;
          }

          // TAS-645: both sides hold a row as long as an upload can last.
          // The background task can be cut at any moment (25 s, main.dart);
          // a long claim written BEFORE the put means a cut task leaves the
          // row held, never free while its put may still run. A background
          // run lets go of the rows it finished or failed in `finally`.
          final hold = kPhotoOnlineClaim;
          bool mine;
          try {
            mine = await offlineDataSource.claimRow(
              id,
              DateTime.now().add(hold).millisecondsSinceEpoch,
              _me,
            );
          } catch (_) {
            // TAS-643 review: no claim, no upload (never upload unheld).
            mine = false;
          }
          if (!mine) continue;

          // Attempt to upload with strict timeout
          final upload = remoteDataSource.uploadPhoto(
            organizationUID: photoData['organizationUID'],
            companyUID: photoData['companyUID'],
            companyName: (photoData['companyName'] as String?) ?? '',
            companyCode: photoData['companyCode'] as int?,
            permissionId: photoData['permissionId'],
            branchId: photoData['branchId'],
            branchName: photoData['branchName'],
            delegateUID: photoData['delegateUID'],
            delegateName: photoData['delegateName'],
            imageFile: file,
            comment: photoData['comment'] ?? '',
            latitude: photoData['latitude'] ?? 0.0,
            longitude: photoData['longitude'] ?? 0.0,
            capturedAt: pendingPhotoCapturedAt(photoData),
            watermarkFailed: ((photoData['watermarkFailed'] as int?) ?? 0) != 0,
            photoId: photoId,
          );
          try {
            await upload.timeout(kPhotoSyncWait);
          } on TimeoutException {
            // TAS-643: the upload keeps running (same future in the upload
            // map). When it lands, drop the row and carry on with the queue;
            // a failure does not re-run (no loop on a weak network).
            if (_isBackground) {
              // TAS-643 review: the put may outlive this task; the row stays
              // held (its long claim was written before the put), so the open
              // app does not put the same object again (TAS-606).
              _stillUploading.add(id);
            } else {
              final f = file;
              upload.then((_) async {
                await _dropRow(id, f);
                requestSync();
              }, onError: (_) {});
            }
            rethrow;
          }

          // If upload succeeds, delete the local record and the local file
          await _dropRow(id, file);
          completed++;
          statusNotifier.value = statusNotifier.value.copyWith(
            syncedCount: completed,
            pendingCount: total - completed,
          );
          debugPrint('SyncManager: Successfully synced photo ID $id');
        } catch (e) {
          debugPrint('SyncManager: Failed to sync photo ID $id: $e');
          // Kept for the next try; a non-network error counts toward the limit.
          try {
            await offlineDataSource.recordFailure(id, '$e', countAttempt: photoSyncErrorCounts(e));
          } catch (_) {}
          // TAS-641 review: the network is too weak for this photo; its
          // upload keeps running. Starting the next one now would only add a
          // second upload on the same link: stop this run, the next run (or
          // the network coming back) carries on.
          if (e is TimeoutException) break;
        }
      }
    } catch (e) {
      debugPrint('SyncManager: Error in sync process: $e');
    } finally {
      // TAS-643: a background run lets go of what it held (its task ends).
      if (_isBackground) {
        try {
          await offlineDataSource.releaseClaims('bg', except: _stillUploading);
        } catch (_) {}
      }
      _running = false;
      List<Map<String, dynamic>> remaining = const [];
      try {
        remaining = await _mine();
      } catch (_) {}
      statusNotifier.value = SyncState(
        pendingCount: remaining.length,
        isSyncing: false,
        syncedCount: 0,
        totalToSync: 0,
        failedCount: remaining.where((r) => _attempts(r) >= kPhotoSyncMaxAttempts).length,
      );
      if (_rerunRequested) {
        _rerunRequested = false;
        unawaited(syncPendingPhotos());
      }
    }
  }

  /// Deletes an uploaded row and its phone copy.
  Future<void> _dropRow(int id, File file) async {
    await offlineDataSource.deletePendingPhoto(id);
    try {
      await file.delete();
    } catch (e) {
      debugPrint('SyncManager: Failed to delete local image file after sync: $e');
    }
  }
}
