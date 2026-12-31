import 'package:delegate_app/core/messages/delegate_message_view.dart';
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'dart:async';
import 'dart:io';
import 'package:delegate_app/features/consent/employee_consent_screen.dart';
import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/core/services/trusted_time_anchor.dart';
import 'package:delegate_app/core/services/trusted_time_service.dart';
import '../../data/services/photo_location_service.dart';
import '../../data/services/photo_watermark.dart';
import '../widgets/photo_stamp_location_card.dart';
import '../widgets/sync_status_banner.dart';
import '../widgets/captured_photo_full_screen_viewer.dart';
import '../bloc/photo_permission_bloc.dart';
import '../../domain/entities/photo_geo.dart';
import '../../domain/entities/photo_permission.dart';
import '../../domain/entities/photo_permission_departments.dart';
import '../widgets/photo_request_branches.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';

class DelegateCameraCaptureScreen extends StatefulWidget {
  final Delegate delegate;
  final PhotoPermission? initialPermission;

  /// Loads the chain's branches; tests pass their own, the app reads
  /// Firestore through [ChainBranchesLoader].
  final PhotoRequestBranchesLoad? loadBranches;

  /// TAS-556: the capture time and whether it is trusted, read once per
  /// photo; tests pass their own, the app uses [photoTakenAtNow].
  final TrustedNow Function()? photoClock;

  /// Test hooks (TAS-556): take a photo and stamp it without the camera and
  /// the image codec. The app uses [ImagePicker] and [PhotoWatermark].
  @visibleForTesting
  final Future<XFile?> Function()? pickPhoto;
  @visibleForTesting
  final Future<File> Function(
    File original, {
    required String branchName,
    required DateTime capturedAt,
    PhotoGeo? geo,
    PhotoStampPlace? place,
  })?
  stampPhoto;

  /// TAS-1149: the phone's position and address; tests pass their own.
  final PhotoLocationReader? locationReader;

  const DelegateCameraCaptureScreen({
    super.key,
    required this.delegate,
    this.initialPermission,
    this.loadBranches,
    this.photoClock,
    this.pickPhoto,
    this.stampPhoto,
    this.locationReader,
  });

  @override
  State<DelegateCameraCaptureScreen> createState() =>
      _DelegateCameraCaptureScreenState();

  /// TAS-597 / TAS-610: the capture screen the person is looking at, if
  /// any: its selected permission and whether it holds work not sent yet
  /// (photos, a photo being stamped, or a typed note), so a push alert never
  /// throws it away. A route the screen opened itself (the full-screen photo
  /// viewer) still counts as the capture screen; null when another page is
  /// on top of it (for example a list page was pushed).
  static ({String? permissionId, bool hasUnsentWork})? topSnapshot() {
    for (final state in _open.reversed) {
      if (!state.mounted) continue;
      final isCurrent = ModalRoute.of(state.context)?.isCurrent == true;
      if (!isCurrent && state._ownRoutesOpen == 0) continue;
      return (
        permissionId: state._selectedPermission?.uid,
        hasUnsentWork: state._hasUnsentWork,
      );
    }
    return null;
  }

  static final List<_DelegateCameraCaptureScreenState> _open = [];

  /// Test hooks (TAS-610): the newest open capture screen.
  @visibleForTesting
  static void debugSetUnsentWork({String? note, bool? stamping}) {
    final state = _open.last;
    if (note != null) state._commentController.text = note;
    if (stamping != null) state._isStamping = stamping;
  }

  /// Opens [route] from the newest capture screen the way the screen opens
  /// its own routes (the photo viewer).
  @visibleForTesting
  static Future<T?> debugPushOwnRoute<T>(Route<T> route) {
    final state = _open.last;
    return state._pushOwn(() => Navigator.of(state.context).push(route));
  }
}

class _DelegateCameraCaptureScreenState
    extends State<DelegateCameraCaptureScreen> {
  List<PhotoPermission>? _cachedPermissions;
  PhotoPermission? _selectedPermission;
  String? _selectedBranchId;

  /// TAS-302: each shot keeps the camera original, its capture time and the
  /// stamped copy (branch + date burned in). Only stamped copies are uploaded.
  final List<_StampedShot> _shots = [];
  List<File> get _capturedPhotos => [for (final s in _shots) s.stamped];
  bool _isStamping = false;

  /// TAS-1149: the last position read, and what is known about the places
  /// the photos were taken at.
  late final PhotoLocationReader _location =
      widget.locationReader ?? PhotoLocationReader();
  PhotoGeo? _geo;
  final List<PhotoStampPlace> _places = [];
  bool _locating = false;

  /// The photos are on their way: their files must not change any more.
  bool _sending = false;

  /// Reads the position (null: none, the photo is still taken). A delegate
  /// who did not agree to the use of the location is never located.
  Future<PhotoGeo?> _readGeo({bool force = false}) async {
    if (consentAppliesTo(widget.delegate) &&
        !EmployeeConsentGate.allowsTracking()) {
      return null;
    }
    if (mounted) setState(() => _locating = true);
    final geo = await _location.read(force: force);
    if (!mounted) return geo;
    setState(() {
      _locating = false;
      _geo = geo;
    });
    if (geo != null && geo.isPrecise) unawaited(_loadPlace(geo));
    return geo;
  }

  /// Looks up the address and the map, each on its own: the map may take much
  /// longer.
  Future<void> _loadPlace(PhotoGeo geo) async {
    unawaited(_loadMaps());
    _useReadyMaps();
    if (_placeFor(geo)?.address != null) return;
    final address = await _location.address(geo);
    _learn(PhotoStampPlace(at: geo, address: address));
  }

  /// TAS-1187: the chain and branches of the permission in use, the chosen
  /// branch first.
  String _mapChain = '';
  List<String> _mapBranches = const [];

  /// A permission may list many branches; the chosen one and a few more are
  /// kept ready for work without internet.
  static const int _maxMaps = 8;

  void _needMapsOf(PhotoPermission perm, String chosen) {
    final branches = {
      chosen,
      for (final b in _branchesOf(perm)) b.key,
    }.take(_maxMaps).toList();
    if (listEquals(branches, _mapBranches)) return;
    _mapChain = perm.organizationUID.trim().isNotEmpty
        ? perm.organizationUID.trim()
        : _chain.organizationUID.trim();
    _mapBranches = branches;
    unawaited(_loadMaps());
  }

  /// Asks again only for the maps still missing.
  Future<void> _loadMaps() => Future.wait([
    for (final id in _mapBranches)
      _location.prepareMap(_mapChain, id).then((_) => _useReadyMaps()),
  ]);

  void _useReadyMaps() {
    if (!mounted) return;
    for (final geo in {_geo, for (final s in _shots) s.geo}) {
      if (geo == null || !geo.isPrecise || _placeFor(geo)?.map != null) {
        continue;
      }
      _learn(PhotoStampPlace(at: geo, map: _location.map(geo)));
    }
  }

  void _learn(PhotoStampPlace found) {
    if (!mounted || (found.address == null && found.map == null)) return;
    final i = _places.indexWhere((p) => p.covers(found.at));
    setState(() {
      if (i < 0) {
        _places.add(found);
      } else {
        _places[i] = _places[i].filledFrom(found);
      }
    });
    unawaited(_refreshStamps());
  }

  /// What is known about [geo]. A photo keeps the address and map it [had]
  /// and only gains what it lacks.
  PhotoStampPlace? _placeFor(PhotoGeo? geo, [PhotoStampPlace? had]) {
    if (geo == null || !geo.isPrecise) return had;
    final place = _places.where((p) => p.covers(geo)).firstOrNull;
    if (place == null) return had;
    return had?.filledFrom(place) ?? place;
  }

  /// Stamps again the photos taken before the address or map arrived.
  Future<void> _refreshStamps() async {
    if (_isStamping || _sending || !mounted) return;
    await _restamp();
  }

  /// Every re-stamp goes through this one loop, so two never work on the
  /// same photos. It repeats until each photo carries [_stampBranch] (when
  /// set) and all that is known about its place.
  Future<void> _restamp() => _restamping ??= _restampLoop().whenComplete(() {
    _restamping = null;
    if (mounted) setState(() => _isStamping = false);
  });
  Future<void>? _restamping;
  String? _stampBranch;

  Future<void> _restampLoop() async {
    while (mounted) {
      final i = _shots.indexWhere(
        (s) =>
            s.branchName != (_stampBranch ?? s.branchName) ||
            !identical(_placeFor(s.geo, s.place), s.place),
      );
      if (i < 0) return;
      final shot = _shots[i];
      if (!_isStamping) setState(() => _isStamping = true);
      final updated = await _stampAgain(shot, _stampBranch ?? shot.branchName);
      // The photo may have been removed or moved meanwhile.
      final at = _shots.indexOf(shot);
      if (at >= 0) _shots[at] = updated;
    }
  }

  /// The same photo, time and position, with [branchName] and whatever is
  /// known about the place by now.
  Future<_StampedShot> _stampAgain(_StampedShot shot, String branchName) =>
      _stamp(
        shot.original,
        shot.takenAt,
        branchName,
        timeTrusted: shot.timeTrusted,
        geo: shot.geo,
        place: _placeFor(shot.geo, shot.place),
      );

  /// TAS-610: photos, a photo being stamped, or a typed note not sent yet.
  bool get _hasUnsentWork =>
      _shots.isNotEmpty ||
      _isStamping ||
      _commentController.text.trim().isNotEmpty;
  int _selectedPhotoIndex = 0;
  final TextEditingController _commentController = TextEditingController();

  /// TAS-610: routes this screen opened itself and that are still open (the
  /// full-screen photo viewer). The screen is not the current route then,
  /// but it is still what the person is working on.
  int _ownRoutesOpen = 0;

  Future<T?> _pushOwn<T>(Future<T?> Function() open) async {
    _ownRoutesOpen++;
    try {
      return await open();
    } finally {
      _ownRoutesOpen--;
    }
  }

  Map<String, String>? _orgBranchesMap;

  /// TAS-387 (user review 27 Nov 2026): the chain is picked first, then a
  /// branch of that chain. Each entry is this person's membership in one
  /// chain (its own company and delegate id there).
  late final List<Delegate> _chains = _loadChains();
  late Delegate _chain = _chains.firstWhere(
    (d) => d.organizationUID == widget.delegate.organizationUID,
    orElse: () => _chains.first,
  );

  List<Delegate> _loadChains() {
    final out = <Delegate>[widget.delegate];
    try {
      if (di.sl.isRegistered<AuthLocalDataSource>()) {
        final me = widget.delegate;
        for (final d
            in di.sl<AuthLocalDataSource>().getCachedAllDelegatesData()) {
          final same =
              d.uid == me.uid ||
              (me.nationalityID.isNotEmpty &&
                  d.nationalityID == me.nationalityID);
          if (!same || d.organizationUID.isEmpty) continue;
          if (out.any((c) => c.organizationUID == d.organizationUID)) continue;
          out.add(d);
        }
      }
    } catch (_) {}
    return out;
  }

  void _selectChain(Delegate chain) {
    if (chain.organizationUID == _chain.organizationUID) return;
    setState(() {
      _chain = chain;
      _cachedPermissions = null;
      _selectedPermission = null;
      _selectedBranchId = null;
      _orgBranchesMap = null;
    });
    _loadOrganizationBranches();
    _loadOngoingPermissions();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialPermission != null) {
      _selectedPermission = widget.initialPermission;
    }
    _loadOrganizationBranches();
    _loadOngoingPermissions();
    unawaited(_readGeo()); // TAS-1149: ready before the first photo
    // TAS-613: registered last, so a screen whose initState threw (and is
    // never disposed) is not left in the list.
    DelegateCameraCaptureScreen._open.add(this);
  }

  /// The selected chain's branches, id → name (TAS-758): the same merged
  /// nested + root list the supervisor's request uses ([ChainBranchesLoader]),
  /// matched by chain id only. A branch of another chain whose chain name
  /// is empty used to match every chain by name and showed up here.
  ///
  /// Left null (no filtering) when the chain is unknown or a read failed,
  /// so a partial list never hides the permission's own branches.
  Future<void> _loadOrganizationBranches() async {
    final orgUID = _chain.organizationUID.trim();
    if (orgUID.isEmpty) return;
    try {
      final load = widget.loadBranches ?? ChainBranchesLoader().load;
      final result = await load(orgUID);
      if (result.failed || result.partial) return;
      final map = <String, String>{
        for (final b in result.branches)
          if (b.id.trim().isNotEmpty)
            b.id.trim(): b.branchName.trim().isNotEmpty
                ? b.branchName.trim()
                : b.id.trim(),
      };
      if (mounted && orgUID == _chain.organizationUID.trim()) {
        setState(() {
          _orgBranchesMap = map;
        });
      }
    } catch (_) {}
  }

  void _loadOngoingPermissions() {
    context.read<PhotoPermissionBloc>().add(
      LoadOngoingPermissionsRequested(organizationUID: _chain.organizationUID),
    );
  }

  @override
  void dispose() {
    DelegateCameraCaptureScreen._open.remove(this);
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _capturePhoto({
    bool isAddingMore = true,
    required String branchName,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      // إجبار المستخدم على الكاميرا فقط لضمان مصداقية التوثيق الميداني
      final XFile? photo =
          await (widget.pickPhoto?.call() ??
              ImagePicker().pickImage(
                source: ImageSource.camera,
                imageQuality:
                    50, // ضغط الصورة للأداء العالي وتوفير استهلاك البيانات
                maxWidth: 1080,
                maxHeight: 1080,
              ));

      if (photo != null) {
        // Trusted (server-calibrated) clock. TAS-537: the instant is what is
        // stored; the stamp shows it as Cairo wall time. TAS-556: the time and
        // whether it is trusted come from one reading.
        final reading = (widget.photoClock ?? photoTakenAtNow)();
        final original = File(photo.path);
        setState(() => _isStamping = true);
        // A permission question left open must not hold the photo.
        final geo = await _readGeo().timeout(
          const Duration(seconds: 12),
          onTimeout: () => null,
        );
        final shot = await _stamp(
          original,
          reading.at,
          branchName,
          timeTrusted: reading.trusted,
          geo: geo,
          place: _placeFor(geo),
        );
        if (!mounted) return;
        setState(() {
          _isStamping = false;
          if (isAddingMore || _shots.isEmpty) {
            _shots.add(shot);
            _selectedPhotoIndex = _shots.length - 1;
          } else {
            _shots[_selectedPhotoIndex] = shot;
          }
        });
        unawaited(_refreshStamps());
      }
    } catch (e, st) {
      if (mounted) setState(() => _isStamping = false);
      _showErrorSnackBar(
        l10n.cameraOpenFailed(reportProblemCode(e, st, 'cameraOpen')),
      );
    }
  }

  /// TAS-302: opens the selected photo on the whole screen; the viewer can
  /// ask to retake or delete it.
  Future<void> _openFullScreen(String branchName) async {
    if (_shots.isEmpty) return;
    final index = _selectedPhotoIndex;
    final action = await _pushOwn(
      () => CapturedPhotoFullScreenViewer.open(
        context,
        photo: _shots[index].stamped,
        photoNumber: index + 1,
      ),
    );
    if (!mounted || action == null || index >= _shots.length) return;
    switch (action) {
      case CapturedPhotoViewerAction.retake:
        setState(() => _selectedPhotoIndex = index);
        await _capturePhoto(isAddingMore: false, branchName: branchName);
      case CapturedPhotoViewerAction.delete:
        _removePhotoAt(index);
    }
  }

  /// Burns [branchName] and [takenAt] (as Cairo time) into [original]. If
  /// stamping fails the original is kept (the visit is still recorded), the
  /// shot is marked `watermarkFailed` and the user is told.
  Future<_StampedShot> _stamp(
    File original,
    DateTime takenAt,
    String branchName, {
    required bool timeTrusted,
    PhotoGeo? geo,
    PhotoStampPlace? place,
  }) async {
    final display = BranchDisplayCache.instance.displayName(
      branchName,
      fallback: branchName,
    );
    try {
      final stamped = await (widget.stampPhoto ?? PhotoWatermark.stampFile)(
        original,
        branchName: display,
        capturedAt: SubscriptionCycleHelper.cairoTime(takenAt),
        geo: geo,
        place: place,
      );
      return _StampedShot(
        original,
        takenAt,
        stamped,
        branchName,
        timeTrusted: timeTrusted,
        geo: geo,
        place: place,
      );
    } catch (e) {
      debugPrint('TAS-302: photo stamp failed: $e');
      if (mounted) {
        _showErrorSnackBar(AppLocalizations.of(context)!.photoStampFailed);
      }
      return _StampedShot(
        original,
        takenAt,
        original,
        branchName,
        timeTrusted: timeTrusted,
        watermarkFailed: true,
        geo: geo,
        place: place,
      );
    }
  }

  /// Re-stamps every shot whose stamp names another branch (the user changed
  /// the branch after taking photos). Capture times stay as they were, and
  /// so does whether each was trusted (TAS-556: no new reading).
  Future<void> _restampForBranch(String branchName) async {
    _stampBranch = branchName;
    await _restamp();
  }

  void _removePhotoAt(int index) {
    if (index < 0 || index >= _capturedPhotos.length) return;
    setState(() {
      _shots.removeAt(index);
      if (_selectedPhotoIndex >= _capturedPhotos.length) {
        _selectedPhotoIndex = _capturedPhotos.isEmpty
            ? 0
            : _capturedPhotos.length - 1;
      }
    });
    showTashilSnackBar(
      context,
      AppLocalizations.of(context)!.photoRemovedFromSession,
    );
  }

  void _showErrorSnackBar(String message) {
    // TAS-354 (C-30): kit snackbar, text only.
    showTashilSnackBar(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isSupervisor = widget.delegate.role == UserRole.admin;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isSupervisor ? l10n.offerPhotosSupervisor : l10n.offerPhotosTitle,
        ),
      ),
      body: BlocConsumer<PhotoPermissionBloc, PhotoPermissionState>(
        listener: (context, state) {
          if (state is PhotoBatchUploadSuccess || state is PhotoUploadSuccess) {
            final offline = state is PhotoBatchUploadSuccess
                ? state.isOffline
                : (state as PhotoUploadSuccess).isOffline;
            showTashilSnackBar(
              context,
              state is PhotoBatchUploadSuccess
                  ? (offline
                        ? l10n.photosSavedOffline(state.uploadedCount)
                        : l10n.photosUploaded(state.uploadedCount))
                  : (offline ? l10n.photoSavedOffline : l10n.photoUploaded),
            );
            // TAS-467 (5.4): photos that were not saved stay on screen.
            final failed = state is PhotoBatchUploadSuccess
                ? state.failedFiles.map((f) => f.path).toSet()
                : const <String>{};
            setState(() {
              _sending = false;
              _shots.removeWhere((s) => !failed.contains(s.stamped.path));
              _selectedPhotoIndex = 0;
              if (failed.isEmpty) _commentController.clear();
            });
            if (failed.isNotEmpty) {
              _showErrorSnackBar(
                l10n.photosNotSaved(
                  failed.length,
                  (state as PhotoBatchUploadSuccess).problemCode ?? '-',
                ),
              );
            }
            _loadOngoingPermissions();
          } else if (state is PhotoPermissionError) {
            final problem = state.problem;
            if (problem != null) {
              _sending = false; // the batch failed; the photos are still here
              // TAS-467: the delegate's message, nothing retries here.
              showDelegateMessage(
                context,
                problem.problem,
                args: problem.args,
                canRetry: false,
              );
            } else {
              _showErrorSnackBar(state.message);
            }
          }
        },
        builder: (context, state) {
          if (state is OngoingPermissionsLoaded) {
            _cachedPermissions = state.permissions;
          }
          final permissions = _cachedPermissions;
          if (permissions == null) {
            // Known layout: skeletons of the two steps (P-08).
            return ListView(
              key: const Key('capture_skeleton'),
              padding: const EdgeInsets.all(TashilSpacing.page),
              children: const [
                SummaryCardSkeleton(facts: 2),
                SizedBox(height: TashilSpacing.lg),
                Skeleton(height: 200, radius: TashilRadius.large),
              ],
            );
          }

          // Permissions of this person's company in the selected chain.
          final mine = permissions.where((p) {
            final byUid =
                _chain.companyUID.isNotEmpty &&
                p.companyUID == _chain.companyUID;
            final byName =
                p.companyName.trim().toLowerCase() ==
                _chain.companyName.trim().toLowerCase();
            return byUid || byName;
          }).toList();
          final available = mine.isNotEmpty
              ? mine
              : (widget.initialPermission != null &&
                        widget.initialPermission!.organizationUID ==
                            _chain.organizationUID
                    ? [widget.initialPermission!]
                    : <PhotoPermission>[]);

          return ListView(
            key: const Key('capture_page'),
            padding: const EdgeInsetsDirectional.fromSTEB(
              TashilSpacing.page,
              TashilSpacing.sm,
              TashilSpacing.page,
              TashilSpacing.xxl,
            ),
            children: [
              const SyncStatusBanner(),
              _stepTitle(1, l10n.captureStepPlace),
              _buildPlaceCard(context, available),
              const SizedBox(height: TashilSpacing.xl),
              _stepTitle(2, l10n.captureStepPhotos),
              ..._buildPhotosStep(context, state, available),
            ],
          );
        },
      ),
    );
  }

  /// «1 · المكان», «2 · الصور»: numbered steps (same title style as home).
  Widget _stepTitle(int n, String title) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: TashilSpacing.xs,
        bottom: TashilSpacing.sm,
        top: TashilSpacing.sm,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: cs.primary,
            child: Text(
              Bidi.ltr('$n'),
              style: tt.labelMedium?.copyWith(color: cs.onPrimary),
            ),
          ),
          const SizedBox(width: TashilSpacing.sm),
          Text(title, style: tt.titleSmall),
        ],
      ),
    );
  }

  PhotoPermission? _activePermission(List<PhotoPermission> available) {
    if (available.isEmpty) return null;
    final sel = _selectedPermission;
    if (sel != null && available.any((p) => p.uid == sel.uid)) {
      return available.firstWhere((p) => p.uid == sel.uid);
    }
    return available.first;
  }

  /// The permission's branches in the selected chain, sorted by name.
  List<MapEntry<String, String>> _branchesOf(PhotoPermission perm) {
    final unique = <String, String>{};
    for (var i = 0; i < perm.branchIds.length; i++) {
      final id = perm.branchIds[i].trim();
      if (id.isEmpty) continue;
      final name =
          i < perm.branchNames.length && perm.branchNames[i].trim().isNotEmpty
          ? perm.branchNames[i].trim()
          : AppLocalizations.of(context)!.branchWithId(id);
      // A loaded chain list decides by branch id only (TAS-758): another
      // chain's branch with a look-alike name is not this chain's branch.
      // No list (unknown chain, failed or partial read) hides nothing.
      final map = _orgBranchesMap;
      if (map != null && map.isNotEmpty && !map.containsKey(id)) continue;
      unique.putIfAbsent(id, () => _orgBranchesMap?[id] ?? name);
    }
    // Only a permission that lists no branch ids falls back to the whole
    // chain; one whose ids were all filtered out (another chain's) shows
    // none, not every branch of this chain (TAS-758).
    final listsIds = perm.branchIds.any((id) => id.trim().isNotEmpty);
    if (unique.isEmpty && !listsIds && (_orgBranchesMap?.isNotEmpty ?? false)) {
      unique.addAll(_orgBranchesMap!);
    }
    return unique.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
  }

  /// The selected branch, or the only one when there is just one.
  MapEntry<String, String>? _effectiveBranch(PhotoPermission? perm) {
    if (perm == null) return null;
    final branches = _branchesOf(perm);
    final sel = _selectedBranchId;
    if (sel != null) {
      for (final b in branches) {
        if (b.key == sel) return b;
      }
    }
    return branches.length == 1 ? branches.first : null;
  }

  /// Step 1: chain, then branch (C-10 DropdownMenus), the permission when
  /// there are several, and its facts as icon + text.
  Widget _buildPlaceCard(
    BuildContext context,
    List<PhotoPermission> available,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).languageCode;
    final perm = _activePermission(available);
    final branches = perm == null
        ? const <MapEntry<String, String>>[]
        : _branchesOf(perm);
    final branch = _effectiveBranch(perm);

    Widget fact(IconData icon, String text) => Padding(
      padding: const EdgeInsetsDirectional.only(top: TashilSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 16, color: cs.onSurfaceVariant),
          const SizedBox(width: TashilSpacing.xs),
          Expanded(
            child: Text(
              text,
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );

    return Card.filled(
      key: const Key('capture_place_card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownMenu<String>(
              key: const Key('photo_chain_menu'),
              initialSelection: _chain.organizationUID,
              expandedInsets: EdgeInsets.zero,
              // TAS-815: with large text a long name wraps to a second line
              // instead of scrolling its start (the right in Arabic) away.
              maxLines: 2,
              requestFocusOnTap: false,
              enabled: _chains.length > 1,
              label: Text(l10n.attChainLabel),
              leadingIcon: const Icon(Symbols.hub_rounded),
              dropdownMenuEntries: [
                for (final c in _chains)
                  DropdownMenuEntry<String>(
                    value: c.organizationUID,
                    label: localizeChainName(c.organizationName, l10n),
                  ),
              ],
              onSelected: (v) {
                if (v == null) return;
                _selectChain(_chains.firstWhere((c) => c.organizationUID == v));
              },
            ),
            const SizedBox(height: TashilSpacing.md),
            if (perm == null)
              EmptyState(
                key: const Key('capture_no_permission'),
                icon: Symbols.lock_rounded,
                title: l10n.noPhotoPermissions,
                message: l10n.askSupervisorForPermission,
              )
            else ...[
              if (available.length > 1) ...[
                DropdownMenu<String>(
                  key: const Key('photo_permission_menu'),
                  initialSelection: perm.uid,
                  expandedInsets: EdgeInsets.zero,
                  maxLines: 2, // TAS-815
                  requestFocusOnTap: false,
                  label: Text(l10n.choosePhotoPermission),
                  leadingIcon: const Icon(Symbols.assignment_turned_in_rounded),
                  dropdownMenuEntries: [
                    for (final p in available)
                      DropdownMenuEntry<String>(
                        value: p.uid,
                        label: l10n.permissionOption(
                          p.companyName,
                          (p.department ?? '').trim().isNotEmpty
                              ? ' (${photoDepartmentLabel(l10n, p.department!)})'
                              : '',
                          p.branchNames.length,
                        ),
                      ),
                  ],
                  onSelected: (v) {
                    if (v == null) return;
                    setState(() {
                      _selectedPermission = available.firstWhere(
                        (p) => p.uid == v,
                      );
                      _selectedBranchId = null;
                    });
                  },
                ),
                const SizedBox(height: TashilSpacing.md),
              ],
              if (branches.isEmpty)
                Builder(
                  builder: (context) {
                    final sem = Theme.of(
                      context,
                    ).extension<TashilSemanticColors>();
                    return MaterialBanner(
                      key: const Key('capture_no_branches'),
                      backgroundColor:
                          sem?.warningContainer ?? cs.tertiaryContainer,
                      leading: Icon(
                        Symbols.warning_rounded,
                        color:
                            sem?.onWarningContainer ?? cs.onTertiaryContainer,
                      ),
                      content: Text(
                        l10n.noBranchesInPermissionFor(_chain.organizationName),
                        style: tt.bodyMedium?.copyWith(
                          color:
                              sem?.onWarningContainer ?? cs.onTertiaryContainer,
                        ),
                      ),
                      actions: const [SizedBox.shrink()],
                    );
                  },
                )
              else
                DropdownMenu<String>(
                  key: ValueKey(
                    'branch_dropdown_${_chain.organizationUID}_${perm.uid}',
                  ),
                  initialSelection: branch?.key,
                  expandedInsets: EdgeInsets.zero,
                  maxLines: 2, // TAS-815
                  requestFocusOnTap: false,
                  enableFilter: branches.length > 6,
                  label: Text(l10n.attBranchLabel),
                  leadingIcon: const Icon(Symbols.storefront_rounded),
                  dropdownMenuEntries: [
                    for (final b in branches)
                      DropdownMenuEntry<String>(
                        value: b.key,
                        label: BranchDisplayCache.instance.displayName(b.value),
                      ),
                  ],
                  onSelected: (v) {
                    if (v == null) return;
                    final name = branches.firstWhere((b) => b.key == v).value;
                    setState(() => _selectedBranchId = v);
                    _restampForBranch(name);
                  },
                ),
              const SizedBox(height: TashilSpacing.sm),
              fact(
                Symbols.verified_rounded,
                l10n.offerPhotoPermissionOf(perm.companyName),
              ),
              if ((perm.department ?? '').trim().isNotEmpty)
                fact(
                  Symbols.groups_rounded,
                  l10n.departmentLabel(
                    photoDepartmentLabel(l10n, perm.department!),
                  ),
                ),
              fact(
                Symbols.event_available_rounded,
                l10n.capturePermissionUntil(
                  DateFormat('d MMMM', locale).format(perm.endDate),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Step 2: the photos as a grid (same as the photo report), the add tile,
  /// the visit notes and the send button; upload progress is a determinate
  /// linear indicator (the count is known).
  List<Widget> _buildPhotosStep(
    BuildContext context,
    PhotoPermissionState state,
    List<PhotoPermission> available,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final perm = _activePermission(available);
    final branch = _effectiveBranch(perm);

    if (perm == null || branch == null) {
      return [
        Card.outlined(
          key: const Key('capture_choose_branch_first'),
          margin: EdgeInsets.zero,
          child: EmptyState(
            icon: Symbols.storefront_rounded,
            title: l10n.chooseBranchToStart,
            message: l10n.chooseBranchHint,
          ),
        ),
      ];
    }

    _needMapsOf(perm, branch.key);
    final branchName = branch.value;
    final locationCard = Padding(
      padding: const EdgeInsetsDirectional.only(bottom: TashilSpacing.md),
      child: PhotoStampLocationCard(
        loading: _locating,
        geo: _geo,
        place: _placeFor(_geo),
        onRetry: () => unawaited(_readGeo(force: true)),
      ),
    );
    Widget addTile({bool big = false}) => Card.outlined(
      key: Key(big ? 'capture_first_photo' : 'capture_add_photo'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _isStamping
            ? null
            : () => _capturePhoto(isAddingMore: true, branchName: branchName),
        child: Padding(
          padding: EdgeInsets.all(big ? TashilSpacing.xl : TashilSpacing.sm),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(TashilSpacing.md),
                decoration: BoxDecoration(
                  color: cs.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Symbols.add_a_photo_rounded,
                  color: cs.onPrimary,
                  size: big ? 32 : 20,
                ),
              ),
              const SizedBox(height: TashilSpacing.sm),
              Text(
                big ? l10n.takeFirstPhoto : l10n.addPhoto,
                style: (big ? tt.titleSmall : tt.labelMedium),
                textAlign: TextAlign.center,
              ),
              if (big) ...[
                const SizedBox(height: TashilSpacing.xs),
                Text(
                  l10n.multiPhotoHint,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (_shots.isEmpty) {
      return [
        locationCard,
        if (_isStamping)
          const Skeleton(height: 180, radius: TashilRadius.large)
        else
          addTile(big: true),
      ];
    }

    final uploading = state is PhotoBatchUploadInProgress ? state : null;
    final singleUploading = state is PhotoPermissionUploadInProgress;

    return [
      locationCard,
      GridView.count(
        key: const Key('capture_grid'),
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: TashilSpacing.sm,
        crossAxisSpacing: TashilSpacing.sm,
        children: [
          for (var i = 0; i < _shots.length; i++)
            ClipRRect(
              key: ValueKey('capture_shot_$i'),
              borderRadius: BorderRadius.circular(TashilRadius.medium),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Material(
                    color: cs.surfaceContainerHighest,
                    child: InkWell(
                      onTap: () {
                        setState(() => _selectedPhotoIndex = i);
                        _openFullScreen(branchName);
                      },
                      child: Ink.image(
                        image: FileImage(_shots[i].stamped),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: TashilSpacing.xs,
                    end: TashilSpacing.xs,
                    child: CircleAvatar(
                      radius: 11,
                      backgroundColor: cs.primary,
                      child: Text(
                        Bidi.ltr('${i + 1}'),
                        style: tt.labelSmall?.copyWith(color: cs.onPrimary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_isStamping)
            const Skeleton(radius: TashilRadius.medium, height: double.infinity)
          else
            addTile(),
        ],
      ),
      const SizedBox(height: TashilSpacing.xs),
      Text(
        l10n.captureTapToReview,
        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      const SizedBox(height: TashilSpacing.lg),
      TextField(
        key: const Key('capture_notes'),
        controller: _commentController,
        minLines: 2,
        maxLines: 4,
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          labelText: l10n.visitNotesLabel(_shots.length),
          hintText: l10n.visitNotesHint,
        ),
      ),
      const SizedBox(height: TashilSpacing.xl),
      if (uploading != null) ...[
        Text(
          l10n.uploadingPhotoXofY(uploading.current, uploading.total),
          style: tt.titleSmall,
        ),
        const SizedBox(height: TashilSpacing.sm),
        LinearProgressIndicator(
          key: const Key('capture_upload_progress'),
          value: uploading.total > 0
              ? uploading.current / uploading.total
              : null,
        ),
      ] else if (singleUploading) ...[
        Text(l10n.uploadingPhotosReport, style: tt.titleSmall),
        const SizedBox(height: TashilSpacing.sm),
        const LinearProgressIndicator(key: Key('capture_upload_progress')),
      ] else
        FilledButton.icon(
          key: const Key('photo_submit_button'),
          onPressed: _isStamping ? null : () => _submit(context, perm, branch),
          icon: const Icon(Symbols.cloud_upload_rounded),
          label: Text(l10n.submitReportCount(_shots.length)),
        ),
    ];
  }

  Future<void> _submit(
    BuildContext context,
    PhotoPermission perm,
    MapEntry<String, String> branch,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    if (_capturedPhotos.isEmpty) {
      _showErrorSnackBar(l10n.takeAtLeastOnePhoto);
      return;
    }
    // TAS-302: every uploaded photo must carry the branch it is sent for.
    _sending = true;
    await _restampForBranch(branch.value);
    if (!context.mounted || _capturedPhotos.isEmpty) {
      _sending = false;
      return;
    }
    final uploaderName = widget.delegate.role == UserRole.admin
        ? l10n.nameCompanySupervisor(_chain.fullName)
        : _chain.fullName;
    context.read<PhotoPermissionBloc>().add(
      UploadBatchPhotosRequested(
        organizationUID: perm.organizationUID.isNotEmpty
            ? perm.organizationUID
            : _chain.organizationUID,
        companyUID: perm.companyUID.isNotEmpty
            ? perm.companyUID
            : _chain.companyUID,
        companyName: perm.companyName.isNotEmpty
            ? perm.companyName
            : _chain.companyName,
        companyCode: perm.companyCode,
        permissionId: perm.uid,
        branchId: branch.key,
        branchName: branch.value,
        delegateUID: _chain.uid,
        delegateName: uploaderName,
        shots: [
          for (final s in _shots)
            PhotoShot(
              file: s.stamped,
              capturedAt: s.takenAt,
              timeTrusted: s.timeTrusted,
              watermarkFailed: s.watermarkFailed,
              geo: s.geo,
            ),
        ],
        comment: _commentController.text,
      ),
    );
  }
}

/// TAS-537: the instant a photo is taken: the calibrated clock as UTC, not
/// [SubscriptionCycleHelper.cairoTime] (Cairo wall time as a local DateTime,
/// which is not the real moment when the phone is set to another zone).
/// TAS-556: with whether that time is trusted, from the same reading
/// ([TrustedTimeService.nowWithTrust]). Without the service (tests, demo)
/// the time is [SubscriptionCycleHelper.currentTime] and not trusted.
TrustedNow photoTakenAtNow() {
  try {
    if (di.sl.isRegistered<TrustedTimeService>()) {
      return di.sl<TrustedTimeService>().nowWithTrust();
    }
  } catch (e) {
    debugPrint('TAS-556: trusted time unavailable, photo time not trusted: $e');
  }
  return TrustedNow(at: SubscriptionCycleHelper.currentTime(), trusted: false);
}

/// TAS-302: one captured photo and its stamped copy.
class _StampedShot {
  final File original;

  /// TAS-537: the instant the photo was taken (calibrated clock, UTC). The
  /// stamp shows it as Cairo time; the upload stores it as-is.
  final DateTime takenAt;
  final File stamped;
  final String branchName;

  /// TAS-537: stamping failed, [stamped] is the original.
  final bool watermarkFailed;

  /// TAS-556: [takenAt] came from the server's clock (written as
  /// `timeTrusted`). Kept when the shot is re-stamped for another branch.
  final bool timeTrusted;

  /// TAS-1149: where the photo was taken (null: no position) and the address
  /// and map its stamp carries. Kept when it is stamped again.
  final PhotoGeo? geo;
  final PhotoStampPlace? place;
  const _StampedShot(
    this.original,
    this.takenAt,
    this.stamped,
    this.branchName, {
    required this.timeTrusted,
    this.watermarkFailed = false,
    this.geo,
    this.place,
  });
}
