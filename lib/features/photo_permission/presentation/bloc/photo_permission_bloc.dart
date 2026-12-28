import 'dart:async';
import 'package:delegate_app/features/photo_permission/domain/photo_permission_failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/messages/delegate_problem.dart';
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_geo.dart';
import 'dart:convert';
import 'dart:io';
import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:delegate_app/features/photo_permission/presentation/photo_reports_refresh.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart'
    show newCapturedPhotoId, kPhotoOnlineClaim;
import 'package:delegate_app/features/photo_permission/data/models/captured_photo_model.dart';
import 'package:delegate_app/features/photo_permission/data/models/photo_permission_model.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission_list.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/captured_photo.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/request_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/approve_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/toggle_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_photo_permissions.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_ongoing_photo_permissions.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/upload_captured_photo.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_captured_photos.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_delegate_captured_photos.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_company_captured_photos.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/delete_captured_photo.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/delete_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/update_photo_permission_branches.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/update_photo_permission_dates.dart';

part 'photo_permission_event.dart';
part 'photo_permission_state.dart';

/// TAS-629: the camera waits this long for one photo's online upload, then
/// says it is saved and will upload later (the try keeps running).
const Duration kPhotoOnlineTryTimeout = Duration(seconds: 20);

class PhotoPermissionBloc
    extends Bloc<PhotoPermissionEvent, PhotoPermissionState> {
  static final Map<String, List<PhotoPermission>> _permissionsCache = {};
  static final Map<String, List<PhotoPermission>> _ongoingCache = {};

  /// Clears in-memory caches (useful for testing or session switches).
  static void clearMemoryCache() {
    _permissionsCache.clear();
    _ongoingCache.clear();
  }

  /// Synchronously returns cached permissions if available in memory.
  static List<PhotoPermission>? getCachedPermissionsSync({
    required String organizationUID,
    String? companyUID,
  }) {
    final key = '${organizationUID}_${companyUID ?? "all"}';
    return _permissionsCache[key];
  }

  /// Synchronously returns cached ongoing permissions if available in memory.
  static List<PhotoPermission>? getCachedOngoingPermissionsSync({
    required String organizationUID,
  }) {
    return _ongoingCache[organizationUID];
  }

  static List<PhotoPermission> _deduplicatePermissions(
    List<PhotoPermission> list,
  ) {
    final seen = <String>{};
    final result = <PhotoPermission>[];
    for (final p in list) {
      final key = p.uid.isNotEmpty
          ? '${p.companyUID}_${p.uid}'
          : '${p.companyUID}_${p.createdAt.millisecondsSinceEpoch}';
      if (seen.add(key)) {
        result.add(p);
      }
    }
    return result;
  }

  /// TAS-878: a local-cache answer may miss documents (the Firestore cache
  /// never held them, or was cleared), so it must not replace what is shown.
  /// Merge by id instead: a document the cache has wins (so a permission the
  /// supervisor closed is replaced by its closed version), and the shown ones
  /// the cache does not have stay.
  static List<PhotoPermission> _mergeCacheResult(
    List<PhotoPermission> shown,
    List<PhotoPermission> fromCache,
  ) {
    String keyOf(PhotoPermission p) => p.uid.isNotEmpty
        ? '${p.companyUID}_${p.uid}'
        : '${p.companyUID}_${p.createdAt.millisecondsSinceEpoch}';
    final cacheKeys = {for (final p in fromCache) keyOf(p)};
    return _deduplicatePermissions([
      ...fromCache,
      ...shown.where((p) => !cacheKeys.contains(keyOf(p))),
    ]);
  }

  /// TAS-878: only permissions usable today, for the capture screen.
  static List<PhotoPermission> _activeToday(List<PhotoPermission> list) {
    final now = DateTime.now();
    return list.where((p) => isPhotoPermissionActiveOn(p, now)).toList();
  }

  static Future<List<PhotoPermission>?> _loadDiskCache(
    String storageKey,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (e) => PhotoPermissionModel.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveDiskCache(
    String storageKey,
    List<PhotoPermission> permissions, {
    String? organizationUIDForMetrics,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final capped = permissions
          .take(100)
          .map((p) => PhotoPermissionModel.fromEntity(p).toJson())
          .toList();
      await prefs.setString(storageKey, jsonEncode(capped));

      if (organizationUIDForMetrics != null &&
          organizationUIDForMetrics.isNotEmpty) {
        final now = DateTime.now();
        int pending = 0;
        int active = 0;
        for (final p in permissions) {
          if (p.status == 'pending') {
            pending++;
          } else if (p.status == 'approved' && !now.isAfter(p.endDate)) {
            active++;
          }
        }
        await prefs.setInt(
          'photo_permissions_pending_count_$organizationUIDForMetrics',
          pending,
        );
        await prefs.setInt(
          'photo_permissions_active_count_$organizationUIDForMetrics',
          active,
        );
      }
    } catch (_) {}
  }

  static Future<void> _clearDiskCache(String storageKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (_) {}
  }

  final RequestPhotoPermission requestPhotoPermission;
  final ApprovePhotoPermission approvePhotoPermission;
  final TogglePhotoPermission togglePhotoPermission;
  final GetPhotoPermissions getPhotoPermissions;
  final GetOngoingPhotoPermissions getOngoingPhotoPermissions;
  final UploadCapturedPhoto uploadCapturedPhoto;
  final GetCapturedPhotos getCapturedPhotos;
  final GetDelegateCapturedPhotos getDelegateCapturedPhotos;
  final GetCompanyCapturedPhotos getCompanyCapturedPhotos;
  final DeleteCapturedPhoto deleteCapturedPhoto;
  final DeletePhotoPermission deletePhotoPermission;
  final UpdatePhotoPermissionBranches updatePhotoPermissionBranches;
  final UpdatePhotoPermissionDates updatePhotoPermissionDates;

  /// TAS-554: makes the fixed id of each photo (uuid v4); tests pass their own.
  final String Function() _newPhotoId;

  /// TAS-629: how long the screen waits for one photo's online try.
  final Duration _onlineTryTimeout;

  PhotoPermissionBloc({
    required this.requestPhotoPermission,
    required this.approvePhotoPermission,
    required this.togglePhotoPermission,
    required this.getPhotoPermissions,
    required this.getOngoingPhotoPermissions,
    required this.uploadCapturedPhoto,
    required this.getCapturedPhotos,
    required this.getDelegateCapturedPhotos,
    required this.getCompanyCapturedPhotos,
    required this.deleteCapturedPhoto,
    required this.deletePhotoPermission,
    required this.updatePhotoPermissionBranches,
    required this.updatePhotoPermissionDates,
    String Function()? newPhotoId,
    Duration onlineTryTimeout = kPhotoOnlineTryTimeout,
  }) : _newPhotoId = newPhotoId ?? newCapturedPhotoId,
       _onlineTryTimeout = onlineTryTimeout,
       super(PhotoPermissionInitial()) {
    // TAS-905: a second tap while a request is on its way is dropped (the
    // sheets add the event, then pop). The server still refuses a second
    // open permission for the company; this only saves the extra call.
    on<RequestPermissionRequested>(
      _onRequestPermission,
      transformer: droppable(),
    );
    on<LoadPermissionsRequested>(_onLoadPermissions);
    on<LoadOngoingPermissionsRequested>(_onLoadOngoingPermissions);
    on<ApprovePermissionRequested>(_onApprovePermission);
    on<TogglePermissionRequested>(_onTogglePermission);
    on<UploadBatchPhotosRequested>(_onUploadBatchPhotos);
    on<LoadCapturedPhotosRequested>(_onLoadCapturedPhotos);
    on<LoadDelegateCapturedPhotosRequested>(_onLoadDelegateCapturedPhotos);
    on<LoadCompanyCapturedPhotosRequested>(_onLoadCompanyCapturedPhotos);
    on<DeleteCapturedPhotoRequested>(_onDeleteCapturedPhoto);
    on<DeletePhotoPermissionRequested>(_onDeletePhotoPermission);
    on<UpdatePhotoPermissionBranchesRequested>(
      _onUpdatePhotoPermissionBranches,
    );
    on<UpdatePhotoPermissionDatesRequested>(_onUpdatePhotoPermissionDates);
  }

  Future<void> _onRequestPermission(
    RequestPermissionRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    // TAS-978: not PhotoPermissionLoading: the screens keep their list.
    emit(PhotoPermissionRequestInProgress());
    final result = await requestPhotoPermission(
      RequestPhotoPermissionParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        companyName: event.companyName,
        companyCode: event.companyCode,
        branchIds: event.branchIds,
        branchNames: event.branchNames,
        startDate: event.startDate,
        endDate: event.endDate,
        requestedBy: event.requestedBy,
        department: event.department,
      ),
    );
    result.fold(
      (failure) => emit(
        failure is PhotoPermissionExistsFailure
            // TAS-856: snackbar plus a reload of the list.
            ? PhotoPermissionError(
                message: failure.message,
                alreadyExists: true,
              )
            // TAS-978: any other refusal is a snackbar over the list, never
            // the full error view.
            : PhotoPermissionActionFailure(
                message: failure.message,
                action: PhotoPermissionActionResult.requested,
                unreachable: failure is ServerUnreachableFailure
                    ? failure.reason
                    : null,
              ),
      ),
      // TAS-856: no text here; with `requested` the screens show their own
      // translated line (photoReqSent).
      (permission) => emit(
        PermissionActionSuccess(
          permission: permission,
          result: PhotoPermissionActionResult.requested,
        ),
      ),
    );
  }

  bool _isSecurityFailure(Failure failure) {
    final m = failure.message.toLowerCase();
    return failure is AuthFailure ||
        m.contains('permission-denied') ||
        m.contains('unauthenticated') ||
        failure.message.contains('صلاحيات') ||
        failure.message.contains('غير مصرح') ||
        failure.message.contains('غير مصرّح');
  }

  Future<void> _onLoadPermissions(
    LoadPermissionsRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    final cacheKey =
        '${event.organizationUID}_${event.companyUID.isEmpty ? "all" : event.companyUID}';
    final storageKey = 'photo_permissions_cache_v1_$cacheKey';
    bool hasEmittedCache = false;

    // 1. Instant 0ms In-Memory Cache Emit
    final memCached = _permissionsCache[cacheKey];
    if (memCached != null && memCached.isNotEmpty) {
      emit(PhotoPermissionsLoaded(permissions: memCached));
      hasEmittedCache = true;
    } else {
      // 2. Persistent Disk Cache (SharedPreferences) Emit
      final diskCached = await _loadDiskCache(storageKey);
      if (diskCached != null && diskCached.isNotEmpty) {
        final deduped = _deduplicatePermissions(diskCached);
        _permissionsCache[cacheKey] = deduped;
        emit(PhotoPermissionsLoaded(permissions: deduped));
        hasEmittedCache = true;
      }
    }

    if (!hasEmittedCache) {
      emit(PhotoPermissionLoading());
    }

    // 3. Stale-While-Revalidate Background Network Fetch
    final result = await getPhotoPermissions(
      GetPhotoPermissionsParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
      ),
    );
    await result.fold(
      (failure) async {
        if (_isSecurityFailure(failure) || !hasEmittedCache) {
          _permissionsCache.remove(cacheKey);
          await _clearDiskCache(storageKey);
          emit(PhotoPermissionError(message: failure.message));
        }
      },
      (permissions) async {
        if (PhotoPermissionList.cameFromCache(permissions)) {
          // TAS-878: offline answer. Keep the saved list (and the counters
          // the marketing screens read) and only merge what the cache knows.
          final merged = _mergeCacheResult(
            _permissionsCache[cacheKey] ?? const [],
            permissions,
          );
          _permissionsCache[cacheKey] = merged;
          emit(PhotoPermissionsLoaded(permissions: merged));
          return;
        }
        final deduped = _deduplicatePermissions(permissions);
        _permissionsCache[cacheKey] = deduped;
        await _saveDiskCache(
          storageKey,
          deduped,
          organizationUIDForMetrics: event.companyUID.isEmpty
              ? event.organizationUID
              : null,
        );
        emit(PhotoPermissionsLoaded(permissions: deduped));
      },
    );
  }

  Future<void> _onLoadOngoingPermissions(
    LoadOngoingPermissionsRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    final cacheKey = event.organizationUID;
    final storageKey = 'ongoing_photo_permissions_cache_v1_$cacheKey';
    bool hasEmittedCache = false;

    // 1. Instant 0ms In-Memory Cache Emit
    // TAS-878: a saved list can be from an earlier day, so only show the
    // permissions that are still usable today.
    final memCached = _ongoingCache[cacheKey];
    if (memCached != null && memCached.isNotEmpty) {
      emit(OngoingPermissionsLoaded(permissions: _activeToday(memCached)));
      hasEmittedCache = true;
    } else {
      // 2. Persistent Disk Cache (SharedPreferences) Emit
      final diskCached = await _loadDiskCache(storageKey);
      if (diskCached != null && diskCached.isNotEmpty) {
        final deduped = _deduplicatePermissions(diskCached);
        _ongoingCache[cacheKey] = deduped;
        emit(OngoingPermissionsLoaded(permissions: _activeToday(deduped)));
        hasEmittedCache = true;
      }
    }

    if (!hasEmittedCache) {
      emit(PhotoPermissionLoading());
    }

    // 3. Stale-While-Revalidate Background Network Fetch
    final result = await getOngoingPhotoPermissions(
      GetOngoingPhotoPermissionsParams(organizationUID: event.organizationUID),
    );
    await result.fold(
      (failure) async {
        if (_isSecurityFailure(failure) || !hasEmittedCache) {
          _ongoingCache.remove(cacheKey);
          await _clearDiskCache(storageKey);
          emit(PhotoPermissionError(message: failure.message));
        }
      },
      (permissions) async {
        if (PhotoPermissionList.cameFromCache(permissions)) {
          // TAS-878: offline answer (after a restart the Firestore cache can
          // come back empty). Never wipe the saved permissions with it: merge
          // by id, keep the disk copy as it is, and show what is usable today.
          final merged = _mergeCacheResult(
            _ongoingCache[cacheKey] ?? const [],
            permissions,
          );
          _ongoingCache[cacheKey] = merged;
          emit(OngoingPermissionsLoaded(permissions: _activeToday(merged)));
          return;
        }
        final deduped = _deduplicatePermissions(permissions);
        _ongoingCache[cacheKey] = deduped;
        await _saveDiskCache(storageKey, deduped);
        emit(OngoingPermissionsLoaded(permissions: deduped));
      },
    );
  }

  void _updateCachedPermission(PhotoPermission updated) {
    for (final key in _permissionsCache.keys.toList()) {
      final list = _permissionsCache[key];
      if (list != null) {
        final next = list
            .map(
              (p) =>
                  (p.uid == updated.uid && p.companyUID == updated.companyUID)
                  ? updated
                  : p,
            )
            .toList();
        _permissionsCache[key] = next;
        _saveDiskCache('photo_permissions_cache_v1_$key', next);
      }
    }
    for (final key in _ongoingCache.keys.toList()) {
      final list = _ongoingCache[key];
      if (list != null) {
        final next = list
            .map(
              (p) =>
                  (p.uid == updated.uid && p.companyUID == updated.companyUID)
                  ? updated
                  : p,
            )
            .toList();
        _ongoingCache[key] = next;
        _saveDiskCache('ongoing_photo_permissions_cache_v1_$key', next);
      }
    }
  }

  void _updateCachedPermissionBranches({
    required String companyUID,
    required String permissionId,
    required List<String> branchIds,
    required List<String> branchNames,
  }) {
    PhotoPermission mapItem(PhotoPermission p) {
      if (p.uid == permissionId &&
          (companyUID.isEmpty || p.companyUID == companyUID)) {
        return PhotoPermissionModel(
          uid: p.uid,
          organizationUID: p.organizationUID,
          companyUID: p.companyUID,
          companyName: p.companyName,
          companyCode: p.companyCode,
          branchIds: branchIds,
          branchNames: branchNames,
          startDate: p.startDate,
          endDate: p.endDate,
          status: p.status,
          requestedBy: p.requestedBy,
          approvedBy: p.approvedBy,
          createdAt: p.createdAt,
          updatedAt: DateTime.now(),
          isSupervisorEnabled: p.isSupervisorEnabled,
          department: p.department,
        );
      }
      return p;
    }

    for (final key in _permissionsCache.keys.toList()) {
      final list = _permissionsCache[key];
      if (list != null) {
        final next = list.map(mapItem).toList();
        _permissionsCache[key] = next;
        _saveDiskCache('photo_permissions_cache_v1_$key', next);
      }
    }
    for (final key in _ongoingCache.keys.toList()) {
      final list = _ongoingCache[key];
      if (list != null) {
        final next = list.map(mapItem).toList();
        _ongoingCache[key] = next;
        _saveDiskCache('ongoing_photo_permissions_cache_v1_$key', next);
      }
    }
  }

  void _updateCachedPermissionDates({
    required String companyUID,
    required String permissionId,
    required DateTime startDate,
    required DateTime endDate,
  }) {
    PhotoPermission mapItem(PhotoPermission p) {
      if (p.uid == permissionId &&
          (companyUID.isEmpty || p.companyUID == companyUID)) {
        return PhotoPermissionModel(
          uid: p.uid,
          organizationUID: p.organizationUID,
          companyUID: p.companyUID,
          companyName: p.companyName,
          companyCode: p.companyCode,
          branchIds: p.branchIds,
          branchNames: p.branchNames,
          startDate: startDate,
          endDate: endDate,
          status: p.status,
          requestedBy: p.requestedBy,
          approvedBy: p.approvedBy,
          createdAt: p.createdAt,
          updatedAt: DateTime.now(),
          isSupervisorEnabled: p.isSupervisorEnabled,
          department: p.department,
        );
      }
      return p;
    }

    for (final key in _permissionsCache.keys.toList()) {
      final list = _permissionsCache[key];
      if (list != null) {
        final next = list.map(mapItem).toList();
        _permissionsCache[key] = next;
        _saveDiskCache('photo_permissions_cache_v1_$key', next);
      }
    }
    for (final key in _ongoingCache.keys.toList()) {
      final list = _ongoingCache[key];
      if (list != null) {
        final next = list.map(mapItem).toList();
        _ongoingCache[key] = next;
        _saveDiskCache('ongoing_photo_permissions_cache_v1_$key', next);
      }
    }
  }

  void _removeCachedPermission(String companyUID, String permissionId) {
    for (final key in _permissionsCache.keys.toList()) {
      final list = _permissionsCache[key];
      if (list != null) {
        final next = list
            .where(
              (p) =>
                  !(p.uid == permissionId &&
                      (companyUID.isEmpty || p.companyUID == companyUID)),
            )
            .toList();
        _permissionsCache[key] = next;
        _saveDiskCache('photo_permissions_cache_v1_$key', next);
      }
    }
    for (final key in _ongoingCache.keys.toList()) {
      final list = _ongoingCache[key];
      if (list != null) {
        final next = list
            .where(
              (p) =>
                  !(p.uid == permissionId &&
                      (companyUID.isEmpty || p.companyUID == companyUID)),
            )
            .toList();
        _ongoingCache[key] = next;
        _saveDiskCache('ongoing_photo_permissions_cache_v1_$key', next);
      }
    }
  }

  Future<void> _onApprovePermission(
    ApprovePermissionRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());
    final result = await approvePhotoPermission(
      ApprovePhotoPermissionParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        permissionId: event.permissionId,
        status: event.status,
        approvedBy: event.approvedBy,
      ),
    );
    result.fold(
      (failure) => emit(PhotoPermissionError(message: failure.message)),
      (permission) {
        _updateCachedPermission(permission);
        emit(
          PermissionActionSuccess(
            permission: permission,
            result: approvePermissionResult(
              status: event.status,
              isSupervisorEnabled: permission.isSupervisorEnabled,
            ),
          ),
        );
      },
    );
  }

  Future<void> _onTogglePermission(
    TogglePermissionRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());
    final result = await togglePhotoPermission(
      TogglePhotoPermissionParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        permissionId: event.permissionId,
        isEnabled: event.isEnabled,
      ),
    );
    result.fold(
      (failure) => emit(PhotoPermissionError(message: failure.message)),
      (permission) {
        _updateCachedPermission(permission);
        emit(
          PermissionActionSuccess(
            permission: permission,
            result: event.isEnabled
                ? PhotoPermissionActionResult.enabled
                : PhotoPermissionActionResult.paused,
          ),
        );
      },
    );
  }

  Future<void> _onUploadBatchPhotos(
    UploadBatchPhotosRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    if (event.shots.isEmpty) {
      emit(
        const PhotoPermissionError(
          message: 'يرجى التقاط صورة واحدة على الأقل قبل الحفظ.',
        ),
      );
      return;
    }

    final total = event.shots.length;
    emit(PhotoBatchUploadInProgress(current: 0, total: total));

    bool isConnected = false;
    try {
      final connectivityResults = await Connectivity().checkConnectivity();
      isConnected = connectivityResults.any(
        (r) =>
            r == ConnectivityResult.mobile ||
            r == ConnectivityResult.wifi ||
            r == ConnectivityResult.ethernet,
      );
    } catch (_) {
      isConnected = true;
    }

    int processedCount = 0;
    int offlineCount = 0;
    // TAS-467 (5.4): photos neither uploaded nor saved on the phone.
    final failedFiles = <File>[];
    // The last problem number, for the delegate to give support.
    String? lastProblemCode;

    bool onlineTimedOut = false;
    for (int i = 0; i < total; i++) {
      final shot = event.shots[i];
      final file = shot.file;
      // TAS-554: one fixed id per photo, made before the first try and kept
      // in the queue row, so the online try and the queue never make two
      // files or two docs for the same photo.
      final photoId = _newPhotoId();
      emit(PhotoBatchUploadInProgress(current: i + 1, total: total));

      final params = UploadCapturedPhotoParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        companyName: event.companyName,
        companyCode: event.companyCode,
        permissionId: event.permissionId,
        branchId: event.branchId,
        branchName: event.branchName,
        delegateUID: event.delegateUID,
        delegateName: event.delegateName,
        imageFile: file,
        comment: event.comment,
        latitude: shot.geo?.latitude ?? 0.0,
        longitude: shot.geo?.longitude ?? 0.0,
        altitude: shot.geo?.altitude,
        locationAccuracy: shot.geo?.accuracy,
        locationMocked: shot.geo?.isMocked ?? false,
        capturedAt: shot.capturedAt,
        timeTrusted: shot.timeTrusted,
        watermarkFailed: shot.watermarkFailed,
        photoId: photoId,
      );

      // TAS-629: the row goes into the queue BEFORE the online try, so a
      // try that hangs (weak network) or an app closed mid-upload never
      // loses the photo. The fixed photoId makes a later queue upload of an
      // already-written photo a no-op. `claimedUntilMs` keeps the
      // background sync off the row while this try may still be running.
      final offlineDataSource = GetIt.I<PhotoOfflineDataSource>();
      int? rowId;
      String? queuedPath;
      try {
        queuedPath = await offlineDataSource.saveImageToPersistentDirectory(
          file,
        );
        final now = DateTime.now().millisecondsSinceEpoch;
        rowId = await offlineDataSource.savePendingPhoto({
          'organizationUID': event.organizationUID,
          'companyUID': event.companyUID,
          'companyName': event.companyName,
          'companyCode': event.companyCode,
          'permissionId': event.permissionId,
          'branchId': event.branchId,
          'branchName': event.branchName,
          'delegateUID': event.delegateUID,
          'delegateName': event.delegateName,
          'imagePath': queuedPath,
          'comment': event.comment,
          // TAS-1149: each photo's own position (null = none).
          'latitude': shot.geo?.latitude,
          'longitude': shot.geo?.longitude,
          'altitude': shot.geo?.altitude,
          'locationAccuracy': shot.geo?.accuracy,
          'locationMocked': (shot.geo?.isMocked ?? false) ? 1 : 0,
          'timestamp': now,
          // TAS-537: the upload later writes these, not the queue time.
          'capturedAtMs': shot.capturedAt.millisecondsSinceEpoch,
          'watermarkFailed': shot.watermarkFailed ? 1 : 0,
          // TAS-556: whether capturedAtMs came from the server's clock.
          'timeTrusted': shot.timeTrusted ? 1 : 0,
          'photoId': photoId,
          // TAS-641 review: every row of a connected batch is claimed, also
          // the ones that skip the online try, so the background sync stays
          // off them while the foreground uploads them.
          if (isConnected)
            'claimedUntilMs': now + kPhotoOnlineClaim.inMilliseconds,
          if (isConnected) 'claimedBy': 'fg',
        });
      } catch (e, st) {
        // TAS-467 review: recorded with a problem number. The online try
        // still runs (TAS-629 review: saving must not block it).
        lastProblemCode = reportProblemCode(e, st, 'photoBatchSaveOffline');
      }

      bool photoUploaded = false;
      // TAS-641: after one photo's try timed out, the network is too weak;
      // the rest of the batch goes straight to the queue (the foreground
      // sync uploads them one by one) instead of all uploading at once.
      if (isConnected && !onlineTimedOut) {
        // Future.sync: a use case that throws at once lands in the catch.
        final upload = Future.sync(() => uploadCapturedPhoto(params));
        try {
          final result = await upload.timeout(_onlineTryTimeout);
          photoUploaded = result.isRight();
        } on TimeoutException {
          onlineTimedOut = true;
          // TAS-629: stop waiting; the photo is in the queue. If this try
          // still succeeds later, it removes its own row.
          final id = rowId;
          if (id != null) {
            upload.then((late) {
              if (late.isRight())
                _dropQueuedRow(offlineDataSource, id, queuedPath, file);
            }, onError: (_) {});
          }
        } catch (_) {
          // Left / error: the queued row retries it.
        }
      }

      if (photoUploaded) {
        processedCount++;
        final id = rowId;
        if (id != null)
          await _dropQueuedRow(offlineDataSource, id, queuedPath, file);
      } else if (rowId != null) {
        offlineCount++;
        processedCount++;
      } else {
        // Neither uploaded nor saved on the phone: the camera keeps it.
        failedFiles.add(file);
      }
    }

    if (offlineCount > 0) {
      try {
        // TAS-645: not lost when a sync is already running.
        unawaited(GetIt.I<SyncManager>().requestSync());
      } catch (_) {}
    }

    if (processedCount > 0) {
      emit(
        PhotoBatchUploadSuccess(
          uploadedCount: processedCount,
          isOffline: offlineCount > 0,
          failedFiles: failedFiles,
          problemCode: lastProblemCode,
        ),
      );
      // Camera and reports use separate factory blocs; notify the
      // reports tab so it reloads even if it missed this state.
      PhotoReportsRefresh.request();
    } else {
      // TAS-467 (5.4): the delegate's message; staff keep [message].
      // Reaching here means saving ON THE PHONE failed (every upload
      // failure falls back to it): space or files, not the network.
      emit(
        PhotoPermissionError(
          message: 'فشل في رفع وحفظ الصور، يرجى المحاولة مرة أخرى.',
          problem: DelegateProblemFailure(
            'فشل في رفع وحفظ الصور، يرجى المحاولة مرة أخرى.',
            DelegateMessage.photoUploadFailed,
            args: {'code': lastProblemCode ?? '-'},
          ),
        ),
      );
    }
  }

  /// TAS-629: the online try uploaded the photo; its queue row and the
  /// phone copy are not needed. Never deletes the camera's own file.
  static Future<void> _dropQueuedRow(
    PhotoOfflineDataSource queue,
    int rowId,
    String? queuedPath,
    File original,
  ) async {
    try {
      await queue.deletePendingPhoto(rowId);
      // The «محفوظة على الهاتف» banner counts the queue; refresh it, or it
      // keeps showing a photo that is already uploaded (seen on device).
      if (GetIt.I.isRegistered<SyncManager>()) {
        unawaited(GetIt.I<SyncManager>().refreshPendingCount());
        // TAS-643: the weak link is free again; carry on with the queue.
        unawaited(GetIt.I<SyncManager>().requestSync());
      }
      if (queuedPath != null && queuedPath != original.path) {
        final copy = File(queuedPath);
        if (await copy.exists()) await copy.delete();
      }
    } catch (_) {}
  }

  Future<void> _onLoadCapturedPhotos(
    LoadCapturedPhotosRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());
    final result = await getCapturedPhotos(
      GetCapturedPhotosParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        permissionId: event.permissionId,
      ),
    );
    result.fold(
      (failure) => emit(PhotoPermissionError(message: failure.message)),
      (photos) => emit(CapturedPhotosLoaded(photos: photos)),
    );
  }

  Future<void> _onLoadDelegateCapturedPhotos(
    LoadDelegateCapturedPhotosRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());

    // 1. Fetch remote photos
    final result = await getDelegateCapturedPhotos(
      GetDelegateCapturedPhotosParams(delegateUID: event.delegateUID),
    );

    // 2. Fetch local pending photos
    final offlineDataSource = GetIt.I<PhotoOfflineDataSource>();
    final pendingMaps = await offlineDataSource.getPendingPhotos();

    final mine = pendingMaps
        .where((map) => map['delegateUID'] == event.delegateUID)
        .toList();
    // TAS-629: the fixed id of each queued photo (null for old rows).
    final pendingIds = [for (final map in mine) map['photoId'] as String?];
    final List<CapturedPhoto> pendingPhotos = mine
        .map(
          (map) => CapturedPhotoModel(
            uid: 'pending_${map['id']}',
            permissionId: map['permissionId'],
            organizationUID: map['organizationUID'],
            companyUID: map['companyUID'],
            branchId: map['branchId'],
            branchName: map['branchName'],
            delegateUID: map['delegateUID'],
            delegateName: map['delegateName'],
            photoUrl: map['imagePath'],
            comment: map['comment'] ?? '',
            latitude: map['latitude'] ?? 0.0,
            longitude: map['longitude'] ?? 0.0,
            // TAS-537: a queued photo shows when it was taken.
            capturedAt: pendingPhotoCapturedAt(map).toLocal(),
          ),
        )
        .toList();

    result.fold(
      (failure) {
        if (pendingPhotos.isNotEmpty) {
          emit(CapturedPhotosLoaded(photos: pendingPhotos));
        } else {
          emit(PhotoPermissionError(message: failure.message));
        }
      },
      (photos) {
        // TAS-629 review: a queued row whose photo is already written
        // (the doc id is the photoId) shows once, as the uploaded photo.
        final written = {for (final p in photos) p.uid};
        final waiting = [
          for (var k = 0; k < pendingPhotos.length; k++)
            if (!written.contains(pendingIds[k])) pendingPhotos[k],
        ];
        final allPhotos = [...waiting, ...photos];
        // Sort newest first
        allPhotos.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
        emit(CapturedPhotosLoaded(photos: allPhotos));
      },
    );
  }

  Future<void> _onLoadCompanyCapturedPhotos(
    LoadCompanyCapturedPhotosRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());
    final result = await getCompanyCapturedPhotos(
      GetCompanyCapturedPhotosParams(
        companyUID: event.companyUID,
        organizationUID: event.organizationUID,
        branchName: event.branchName,
        limit: event.limit,
      ),
    );
    result.fold(
      (failure) => emit(PhotoPermissionError(message: failure.message)),
      (photos) => emit(CapturedPhotosLoaded(photos: photos)),
    );
  }

  Future<void> _onDeleteCapturedPhoto(
    DeleteCapturedPhotoRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());
    final result = await deleteCapturedPhoto(
      DeleteCapturedPhotoParams(
        photoId: event.photoId,
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        permissionId: event.permissionId,
        photoUrl: event.photoUrl,
      ),
    );
    result.fold(
      (failure) => emit(PhotoPermissionError(message: failure.message)),
      (_) => emit(
        const PhotoPermissionActionSuccess(
          result: PhotoPermissionActionResult.photoDeleted,
        ),
      ),
    );
  }

  Future<void> _onDeletePhotoPermission(
    DeletePhotoPermissionRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    // TAS-1065: no PhotoPermissionLoading here: the list stays on screen
    // while the request runs, and a failure is a snackbar over it.
    final result = await deletePhotoPermission(
      DeletePhotoPermissionParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        permissionId: event.permissionId,
      ),
    );
    result.fold(
      (failure) => emit(
        PhotoPermissionActionFailure(
          message: failure.message,
          action: PhotoPermissionActionResult.permissionDeleted,
        ),
      ),
      (_) {
        _removeCachedPermission(event.companyUID, event.permissionId);
        emit(
          const PhotoPermissionActionSuccess(
            result: PhotoPermissionActionResult.permissionDeleted,
          ),
        );
      },
    );
  }

  Future<void> _onUpdatePhotoPermissionBranches(
    UpdatePhotoPermissionBranchesRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());
    final result = await updatePhotoPermissionBranches(
      UpdatePhotoPermissionBranchesParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        permissionId: event.permissionId,
        branchIds: event.branchIds,
        branchNames: event.branchNames,
      ),
    );
    result.fold(
      (failure) => emit(PhotoPermissionActionFailure(message: failure.message)),
      (_) {
        _updateCachedPermissionBranches(
          companyUID: event.companyUID,
          permissionId: event.permissionId,
          branchIds: event.branchIds,
          branchNames: event.branchNames,
        );
        emit(
          const PhotoPermissionActionSuccess(
            result: PhotoPermissionActionResult.branchesUpdated,
          ),
        );
      },
    );
  }

  Future<void> _onUpdatePhotoPermissionDates(
    UpdatePhotoPermissionDatesRequested event,
    Emitter<PhotoPermissionState> emit,
  ) async {
    emit(PhotoPermissionLoading());
    final result = await updatePhotoPermissionDates(
      UpdatePhotoPermissionDatesParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        permissionId: event.permissionId,
        startDate: event.startDate,
        endDate: event.endDate,
      ),
    );
    result.fold(
      (failure) => emit(PhotoPermissionActionFailure(message: failure.message)),
      (_) {
        _updateCachedPermissionDates(
          companyUID: event.companyUID,
          permissionId: event.permissionId,
          startDate: event.startDate,
          endDate: event.endDate,
        );
        emit(
          const PhotoPermissionActionSuccess(
            result: PhotoPermissionActionResult.datesUpdated,
          ),
        );
      },
    );
  }
}

/// TAS-270: the approval result must not claim the permission is active
/// while the supervisor still has it switched off. TAS-990: a kind, the
/// screens translate it.
PhotoPermissionActionResult approvePermissionResult({
  required String status,
  required bool isSupervisorEnabled,
}) {
  if (status != 'approved') return PhotoPermissionActionResult.rejected;
  return isSupervisorEnabled
      ? PhotoPermissionActionResult.approvedActive
      : PhotoPermissionActionResult.approvedWaitingSupervisor;
}
