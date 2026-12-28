import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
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

/// TAS-648: the Workmanager task's whole time (main.dart cuts it here).
const Duration kBackgroundTaskLimit = Duration(seconds: 25);

/// TAS-648: kept free before [kBackgroundTaskLimit] so the run's `finally`
/// (letting go of its claims) runs before the task is cut.
const Duration kBackgroundFinallyMargin = Duration(seconds: 3);

/// TAS-648: the last moment a background run may still be busy, counted
/// from the task's start (before Firebase init).
DateTime backgroundSyncDeadline(DateTime taskStart) =>
    taskStart.add(kBackgroundTaskLimit - kBackgroundFinallyMargin);

/// TAS-594 review: how long a sign-in waits for Firebase to restore the
/// user (auto-login timeout path) before giving up until the next event.
const Duration kSignInUserWait = Duration(seconds: 30);

/// TAS-649: starts watching for the open app coming back to the screen and
/// returns how to stop. Needs the widgets binding (DI, never in unit tests).
typedef AppResumeWatcher = void Function() Function(void Function() onResume);

/// TAS-649: the real [AppResumeWatcher] ([AppLifecycleListener]).
void Function() watchAppLifecycleResume(void Function() onResume) {
  final listener = AppLifecycleListener(onResume: onResume);
  return listener.dispose;
}

/// TAS-537: when a queued photo was taken. Rows saved before the capture
/// time was kept (`capturedAtMs` null) fall back to the time they were
/// queued (`timestamp`, device clock). TAS-555: a row with neither (should
/// not happen, `timestamp` is NOT NULL) uses now instead of throwing.
DateTime pendingPhotoCapturedAt(Map<String, dynamic> row) {
  final ms =
      (row['capturedAtMs'] as int?) ??
      (row['timestamp'] as int?) ??
      DateTime.now().millisecondsSinceEpoch;
  return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}

/// TAS-556: whether a queued photo's capture time came from the server's
/// clock. A row from before v7 (`timeTrusted` null), or one that falls back
/// to the queue time (`capturedAtMs` null), is written as not trusted.
bool pendingPhotoTimeTrusted(Map<String, dynamic> row) {
  if (row['capturedAtMs'] == null) return false;
  final v = row['timeTrusted'];
  return v is int && v != 0;
}

class SyncManager {
  final PhotoOfflineDataSource offlineDataSource;
  final PhotoPermissionRemoteDataSource remoteDataSource;
  StreamSubscription? _connectivitySubscription;
  final ValueNotifier<SyncState> statusNotifier = ValueNotifier(
    const SyncState(),
  );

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
  /// run (row id → photo id); their claim is kept when the run lets go of
  /// the others. TAS-648: kept across runs in one background isolate only,
  /// and a row leaves it when its upload is no longer running. TAS-649:
  /// every Workmanager task starts a new engine with an empty map; between
  /// tasks the guard is the long claim written before the put (TAS-645).
  final Map<int, String> _stillUploading = {};

  @visibleForTesting
  Set<int> get stillUploading => Set.unmodifiable(_stillUploading.keys);

  /// TAS-648: device clock; tests drive it.
  final DateTime Function() _now;

  /// TAS-649: stops the app-resume watcher (null in the background/tests).
  void Function()? _stopResumeWatch;
  bool _disposed = false;

  /// TAS-648: in the open app, wakes a sync when the nearest claim held by
  /// the background (or by an unknown owner, v5) ends; nothing else would.
  Timer? _claimTimer;
  DateTime? _claimTimerDue;

  @visibleForTesting
  DateTime? get claimTimerDue => _claimTimerDue;

  /// TAS-643: `fg` (open app: this sync and the camera's online try, which
  /// share one upload map) or `bg` (Workmanager).
  String get _me => _isBackground ? 'bg' : 'fg';

  /// TAS-643: a sync was asked for while one was running (a late upload
  /// finished); run again when this one ends.
  bool _rerunRequested = false;

  /// TAS-594: reads the signed-in delegate's id from the token claims, so
  /// [_selfIds] holds the `delegateId` before the queue is read.
  final Future<String?> Function() _refreshIdentity;

  /// TAS-594 review: Firebase users as they change (signed out = null).
  final Stream<Object?> Function() _authUsers;

  /// TAS-594: the delegate the last [onSignedIn] synced for; the same id
  /// again (another `AuthAuthenticated` in the same session) does nothing.
  String? _signedInAs;

  /// TAS-594 review: set by [onSignedOut] until the next [onSignedIn]. The
  /// bloc says signed out before Firebase signs out, so while this is set
  /// the queue counts as nobody's: a run stops, and no late read (a run's
  /// `finally`, the claim timer, the network) puts the count back.
  bool _signedOut = false;

  /// TAS-594 review: a sign-in still waiting is dropped when the state
  /// changes meanwhile.
  int _authEpoch = 0;

  Set<String> _selfIdsNow() => _signedOut ? const <String>{} : _selfIds();

  Future<String?> _readIdentity() async {
    try {
      return await _refreshIdentity();
    } catch (_) {
      return null;
    }
  }

  /// TAS-594: the app counts a delegate as signed in at `AuthAuthenticated`
  /// (not when a Firebase user exists: that happens before the device check
  /// and the organization choice). Called from the `AuthBloc` listener; it
  /// shows the delegate's queued photos and uploads them at once, instead of
  /// waiting for the network to change or the app to come back.
  Future<void> onSignedIn() async {
    if (_disposed) return;
    _signedOut = false;
    final epoch = ++_authEpoch;
    // TAS-594 review: the local count first; the claims may need the network.
    await refreshPendingCount();
    var id = await _readIdentity();
    if (id == null || id.isEmpty) {
      // TAS-594 review: the auto-login timeout says signed in from the
      // cached delegate, maybe before Firebase has restored the user.
      try {
        await _authUsers()
            .firstWhere((u) => u != null)
            .timeout(kSignInUserWait);
      } catch (_) {
        return;
      }
      if (_disposed || epoch != _authEpoch) return;
      id = await _readIdentity();
      await refreshPendingCount();
    }
    if (_disposed || epoch != _authEpoch) return;
    if (id == null || id.isEmpty || id == _signedInAs) return;
    _signedInAs = id;
    await requestSync();
  }

  /// TAS-594: the bloc says signed out before Firebase signs out (the user
  /// is still there for a moment), so the counts are cleared here instead of
  /// reading the queue; the next [onSignedIn] reads it again.
  void onSignedOut() {
    _authEpoch++;
    _signedInAs = null;
    _signedOut = true;
    if (_disposed) return;
    _cancelClaimTimer();
    statusNotifier.value = statusNotifier.value.copyWith(
      pendingCount: 0,
      failedCount: 0,
    );
  }

  /// TAS-594 review: some paths sign Firebase out without
  /// `AuthUnauthenticated` (device mismatch from auto-login, an incomplete
  /// session). Any state other than signed in forgets the last delegate, so
  /// the same delegate signing in again syncs again.
  void forgetSignedIn() {
    _signedInAs = null;
  }

  /// TAS-643: runs a sync now, or right after the running one. The future
  /// ends with the sync it started (at once when it only asked for a rerun).
  Future<void> requestSync() {
    // TAS-649: a late upload or a timer firing after dispose does nothing.
    if (_disposed) return Future.value();
    if (_running || statusNotifier.value.isSyncing) {
      _rerunRequested = true;
      return Future.value();
    }
    return syncPendingPhotos();
  }

  SyncManager({
    required this.offlineDataSource,
    required this.remoteDataSource,
    bool isBackground = false,
    Set<String> Function()? selfIds,
    String Function()? newPhotoId,
    Duration backgroundBudget = kPhotoBackgroundBudget,
    Stream<List<ConnectivityResult>>? connectivityChanges,
    AppResumeWatcher? watchAppResume,
    DateTime Function()? now,
    Future<String?> Function()? refreshIdentity,
    Stream<Object?> Function()? authUsers,
  }) : _selfIds = selfIds ?? DelegateIdentity.selfIds,
       _refreshIdentity = refreshIdentity ?? DelegateIdentity.refresh,
       _authUsers =
           authUsers ?? (() => FirebaseAuth.instance.authStateChanges()),
       _backgroundBudget = backgroundBudget,
       _newPhotoId = newPhotoId ?? newCapturedPhotoId,
       _isBackground = isBackground,
       _now = now ?? DateTime.now {
    refreshPendingCount();

    if (!isBackground) {
      // Listen for internet connection restoration when the app is in foreground
      _connectivitySubscription =
          (connectivityChanges ?? Connectivity().onConnectivityChanged).listen((
            List<ConnectivityResult> results,
          ) {
            if (results.contains(ConnectivityResult.mobile) ||
                results.contains(ConnectivityResult.wifi)) {
              // TAS-647: not lost when a sync is already running.
              unawaited(requestSync());
            }
          });
      // TAS-648: Dart timers do not run while the app is frozen; a claim
      // that ended meanwhile is picked up when the app is back.
      _stopResumeWatch = watchAppResume?.call(() => unawaited(requestSync()));
    }
  }

  void dispose() {
    _disposed = true;
    _cancelClaimTimer();
    _connectivitySubscription?.cancel();
    _stopResumeWatch?.call();
    _stopResumeWatch = null;
    statusNotifier.dispose();
  }

  void _cancelClaimTimer() {
    _claimTimer?.cancel();
    _claimTimer = null;
    _claimTimerDue = null;
  }

  /// TAS-648: one timer on the nearest end of a claim this side does not
  /// own; re-armed after every read of the queue (the background may have
  /// renewed it). Capped at [kPhotoOnlineClaim] against clock changes.
  void _armClaimTimer(List<Map<String, dynamic>> rows) {
    if (_isBackground || _disposed) return;
    _cancelClaimTimer();
    if (_selfIdsNow().isEmpty) return;
    final now = _now();
    int? next;
    for (final r in rows) {
      if (_attempts(r) >= kPhotoSyncMaxAttempts) continue;
      if (!photoRowClaimedByOther(r, _me, now)) continue;
      final until = r['claimedUntilMs'] as int;
      if (next == null || until < next) next = until;
    }
    if (next == null) return;
    var delay = Duration(milliseconds: next - now.millisecondsSinceEpoch);
    if (delay > kPhotoOnlineClaim) delay = kPhotoOnlineClaim;
    _claimTimerDue = now.add(delay);
    _claimTimer = Timer(delay, () {
      _claimTimer = null;
      _claimTimerDue = null;
      if (!_disposed) unawaited(requestSync());
    });
  }

  bool _ownerSignedIn(Map<String, dynamic> row) =>
      _selfIdsNow().contains(row['delegateUID']);

  Future<List<Map<String, dynamic>>> _mine() =>
      offlineDataSource.getPendingPhotosForDelegates(_selfIdsNow());

  static int _attempts(Map<String, dynamic> row) =>
      (row['attempts'] as int?) ?? 0;

  Future<void> refreshPendingCount() async {
    try {
      final pending = await _mine();
      _armClaimTimer(pending);
      if (_disposed) return;
      statusNotifier.value = statusNotifier.value.copyWith(
        pendingCount: pending.length,
        failedCount: pending
            .where((r) => _attempts(r) >= kPhotoSyncMaxAttempts)
            .length,
      );
    } catch (_) {}
  }

  /// «فشلت، اضغط لإعادة المحاولة»: clears the attempt counter, then syncs.
  /// TAS-648: through [requestSync], so it is not lost while a sync runs.
  Future<void> retryFailed() async {
    await offlineDataSource.resetAttempts(_selfIdsNow());
    await requestSync();
  }

  /// TAS-648: [deadline] (the background task, [backgroundSyncDeadline]):
  /// a new upload starts only if its whole wait ends before it. Without
  /// one, a background run keeps to [kPhotoBackgroundBudget].
  Future<void> syncPendingPhotos({DateTime? deadline}) async {
    if (_running || statusNotifier.value.isSyncing) return;
    _running = true;

    try {
      // TAS-369: the signed-in delegate's rows only, and not the ones that
      // already failed too often (they wait for «إعادة المحاولة»).
      final mine = await _mine();
      _armClaimTimer(mine);
      final pendingPhotos = mine
          .where((r) => _attempts(r) < kPhotoSyncMaxAttempts)
          .where((r) => !photoRowClaimedByOther(r, _me, _now()))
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
      final started = _now();
      for (var photoData in pendingPhotos) {
        final id = photoData['id'] as int;
        // TAS-594: the delegate signed out (or another one signed in) while
        // this run was busy: the rest waits for its owner, no failure.
        if (!_ownerSignedIn(photoData)) break;
        // TAS-643 review: in the background, do not start an upload the
        // task's time cannot finish. TAS-648: counted from the task's start.
        final now = _now();
        if (deadline != null) {
          if (now.add(kPhotoSyncWait).isAfter(deadline)) break;
        } else if (_isBackground &&
            now.difference(started) + kPhotoSyncWait > _backgroundBudget) {
          break;
        }
        try {
          File? file = await PhotoCacheManager.resolveLocalPhotoFile(
            photoData['imagePath'],
          );
          file ??= File(photoData['imagePath']);
          if (!await file.exists()) {
            debugPrint(
              'SyncManager: File not found for pending photo ID $id. Deleting record.',
            );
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
            if (_isBackground) _stillUploading[id] = photoId;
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
              _now().add(hold).millisecondsSinceEpoch,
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
            timeTrusted: pendingPhotoTimeTrusted(photoData),
            watermarkFailed: ((photoData['watermarkFailed'] as int?) ?? 0) != 0,
            photoId: photoId,
            altitude: (photoData['altitude'] as num?)?.toDouble(),
            locationAccuracy: (photoData['locationAccuracy'] as num?)
                ?.toDouble(),
            locationMocked: ((photoData['locationMocked'] as int?) ?? 0) != 0,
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
              _stillUploading[id] = photoId;
            } else {
              final f = file;
              upload.then((_) async {
                await _dropRow(id, f);
                unawaited(requestSync());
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
          // TAS-594: the owner signed out while this upload ran; the rules
          // refused it for that reason, not for the photo: not counted.
          // TAS-594 review: checked only for a refusal (one identity read).
          final counts = photoSyncErrorCounts(e);
          final ownerLeft = counts && !_ownerSignedIn(photoData);
          // Kept for the next try; a non-network error counts toward the limit.
          try {
            await offlineDataSource.recordFailure(
              id,
              '$e',
              countAttempt: counts && !ownerLeft,
            );
          } catch (_) {}
          if (ownerLeft) break;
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
        // TAS-648: a row stays held while its upload still runs, even when
        // this run stopped before reaching it.
        _stillUploading.removeWhere(
          (_, photoId) => !remoteDataSource.isUploading(photoId),
        );
        try {
          await offlineDataSource.releaseClaims(
            'bg',
            except: _stillUploading.keys.toSet(),
          );
        } catch (_) {}
      }
      _running = false;
      List<Map<String, dynamic>> remaining = const [];
      try {
        remaining = await _mine();
      } catch (_) {}
      _armClaimTimer(remaining);
      if (!_disposed) {
        statusNotifier.value = SyncState(
          pendingCount: remaining.length,
          isSyncing: false,
          syncedCount: 0,
          totalToSync: 0,
          failedCount: remaining
              .where((r) => _attempts(r) >= kPhotoSyncMaxAttempts)
              .length,
        );
        if (_rerunRequested) {
          _rerunRequested = false;
          unawaited(syncPendingPhotos(deadline: deadline));
        }
      }
    }
  }

  /// Deletes an uploaded row and its phone copy.
  Future<void> _dropRow(int id, File file) async {
    await offlineDataSource.deletePendingPhoto(id);
    try {
      await file.delete();
    } catch (e) {
      debugPrint(
        'SyncManager: Failed to delete local image file after sync: $e',
      );
    }
  }
}
