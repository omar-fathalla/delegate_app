import 'dart:async';

import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_table.dart';
import 'package:delegate_app/web/hr_system/hr_web_header_bridge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/widgets/keyed_stream_builder.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/features/admin/domain/usecases/get_company_delegates.dart';
import 'package:delegate_app/features/hr/data/company_time_zone_cache.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../profile/domain/entities/delegate.dart';
import '../../data/services/delegate_tracking_service.dart';
import '../../domain/entities/delegate_tracking_session.dart';
import '../../domain/utils/live_tracking_active_filter.dart';
import '../widgets/delegate_tracking_table.dart';
import '../widgets/live_tracking_load_error.dart';
import '../widgets/tracking_live_map_view.dart';
import '../widgets/tracking_stats_overview.dart';
import '../../../../core/widgets/tashil_button_group.dart';

class DelegateTrackingScreen extends StatefulWidget {
  final Delegate adminDelegate;
  final bool initialMapView;
  final bool showAppBar;

  /// The tab inside the HR web shell (TAS-148). Takes effect on web only:
  /// the shell's top-bar refresh is the page's only refresh and the list
  /// uses the HR web styles. Mobile and other roles leave it false. (The map
  /// opens on the company's branches everywhere since TAS-752.)
  final bool hrWebShell;

  /// Test seam; defaults to the real service.
  final DelegateTrackingService? trackingService;

  /// TAS-740 test seam: each company's zone for «today»; defaults to one
  /// that reads `company_payroll_configs`.
  final CompanyTimeZoneCache? companyTimeZones;

  /// Test seam: the clock for «today»; defaults to [DateTime.now].
  final DateTime Function()? clock;

  /// TAS-752: how long an empty cache-only snapshot keeps the spinner before
  /// the «still loading» notice replaces it.
  static const Duration unconfirmedEmptyGrace = Duration(seconds: 8);

  const DelegateTrackingScreen({
    super.key,
    required this.adminDelegate,
    this.initialMapView = false,
    this.showAppBar = true,
    this.hrWebShell = false,
    @visibleForTesting this.trackingService,
    @visibleForTesting this.companyTimeZones,
    @visibleForTesting this.clock,
  });

  @override
  State<DelegateTrackingScreen> createState() => _DelegateTrackingScreenState();
}

/// TAS-837: runs [clear] and shows the result on [messenger], which the
/// caller reads before the await, so the message still shows when the
/// screen's State was replaced while [clear] ran.
@visibleForTesting
Future<void> clearMockFlagAndReport({
  required ScaffoldMessengerState messenger,
  required Future<void> Function() clear,
  required String successText,
  required String failureText,
}) async {
  var ok = true;
  try {
    await clear();
  } catch (_) {
    ok = false;
  }
  if (!messenger.mounted) return;
  showTashilSnackBarOn(messenger, ok ? successText : failureText);
}

class _DelegateTrackingScreenState extends State<DelegateTrackingScreen> {
  late final DelegateTrackingService _trackingService;
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String _selectedStatusFilter =
      'all'; // all, tracking_active, inside, outside, offline
  String _selectedBranch = 'all';

  bool _isSyncing = false;
  late bool _isMapView;
  bool _isBulkUpdating = false;
  String? _selectedDelegateId;
  int _streamGeneration = 0;

  Timer? _unconfirmedEmptyTimer;
  bool _unconfirmedEmptyGraceOver = false;

  /// True once this stream generation got a snapshot from the server.
  bool _serverConfirmed = false;

  /// Injectable clock for tests («today» filtering in the company's zone).
  DateTime Function() now = DateTime.now;

  /// TAS-740: the zone of each session's company («today» is its day).
  late final CompanyTimeZoneCache _zones;
  late final bool _ownsZones;

  void _onZonesRead() {
    if (mounted) setState(() {});
  }

  /// HR web shell: the shell's header bridge that runs this page's reload.
  HrWebHeaderBridge? _headerBridge;

  bool get _hrWeb => widget.hrWebShell && WebRuntimePolicy.isWeb;

  @override
  void initState() {
    super.initState();
    _isMapView = widget.initialMapView;
    _trackingService = widget.trackingService ?? DelegateTrackingService();
    if (widget.clock != null) now = widget.clock!;
    _ownsZones = widget.companyTimeZones == null;
    _zones = widget.companyTimeZones ?? CompanyTimeZoneCache();
    _zones.addListener(_onZonesRead);
    _populateInitialData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hrWeb) return;
    final next = context
        .getInheritedWidgetOfExactType<HrWebHeaderBridgeScope>()
        ?.notifier;
    if (identical(next, _headerBridge)) return;
    _headerBridge?.releasePageReload(kHrTabTracking, _populateInitialData);
    _headerBridge = next;
    _headerBridge?.attachPageReload(kHrTabTracking, _populateInitialData);
  }

  @override
  void dispose() {
    _headerBridge?.releasePageReload(kHrTabTracking, _populateInitialData);
    _unconfirmedEmptyTimer?.cancel();
    _searchController.dispose();
    _zones.removeListener(_onZonesRead);
    if (_ownsZones) _zones.dispose();
    super.dispose();
  }

  /// New Firestore listener (retry): the cache-only grace starts over.
  void _restartStream() {
    _unconfirmedEmptyTimer?.cancel();
    _unconfirmedEmptyTimer = null;
    setState(() {
      _streamGeneration++;
      _serverConfirmed = false;
      _unconfirmedEmptyGraceOver = false;
    });
    _populateInitialData();
  }

  void _armUnconfirmedEmptyTimer() {
    if (_unconfirmedEmptyTimer != null || _unconfirmedEmptyGraceOver) return;
    _unconfirmedEmptyTimer = Timer(
      DelegateTrackingScreen.unconfirmedEmptyGrace,
      () {
        if (!mounted) return;
        setState(() => _unconfirmedEmptyGraceOver = true);
      },
    );
  }

  final Map<String, String> _delegateNamesMap = {};
  final Map<String, String> _delegatePhonesMap = {};
  final Map<String, String> _delegatePhotosMap = {};

  Future<void> _populateInitialData() async {
    setState(() => _isSyncing = true);
    try {
      // 1. مزامنة بيانات المناديب (الاسم ورقم الهاتف والصورة) من GetCompanyDelegates
      try {
        final delegatesResult = await di.sl<GetCompanyDelegates>()(
          GetCompanyDelegatesParams(
            organizationUID: widget.adminDelegate.organizationUID,
            companyUID: widget.adminDelegate.companyUID,
          ),
        );
        delegatesResult.fold((_) {}, (page) {
          for (final d in page.delegates) {
            final rawFull = d.fullName.trim();
            final combined = '${d.firstName} ${d.lastName}'.trim();
            final effective = rawFull.isNotEmpty ? rawFull : combined;
            if (effective.isNotEmpty) {
              _delegateNamesMap[d.uid] = effective;
            }
            if (d.phoneNumber.trim().isNotEmpty) {
              _delegatePhonesMap[d.uid] = d.phoneNumber.trim();
            }
            if ((d.personalPhotoForCopy ?? "").isNotEmpty) {
              _delegatePhotosMap[d.uid] = d.personalPhotoForCopy!;
            }
          }
        });
      } catch (e, st) {
        debugPrint('LiveTracking: failed loading company delegates: $e\n$st');
      }

      // 2. البحث المباشر في Firestore للتأكيد
      try {
        final cUid = widget.adminDelegate.companyUID;
        final oUid = widget.adminDelegate.organizationUID;
        if (cUid.isNotEmpty && oUid.isNotEmpty) {
          final snap = await FirebaseFirestore.instance
              .collection('organizations')
              .doc(oUid)
              .collection('companies')
              .doc(cUid)
              .collection('delegates')
              .get();
          for (final doc in snap.docs) {
            final d = doc.data();
            final rawFull = (d['fullName'] ?? d['name'])?.toString().trim();
            final combined = '${d['firstName'] ?? ''} ${d['lastName'] ?? ''}'
                .trim();
            final effective = (rawFull != null && rawFull.isNotEmpty)
                ? rawFull
                : combined;
            if (effective.isNotEmpty) {
              _delegateNamesMap[doc.id] = effective;
            }
            final ph = (d['phoneNumber'] ?? d['phone'] ?? '').toString().trim();
            if (ph.isNotEmpty) {
              _delegatePhonesMap[doc.id] = ph;
            }
            final photo = DelegateTrackingService.extractPhotoUrl(d);
            if (photo.isNotEmpty) {
              _delegatePhotosMap[doc.id] = photo;
            }
          }
        }
      } catch (e, st) {
        debugPrint('LiveTracking: failed loading nested delegates: $e\n$st');
      }

      if (mounted) setState(() {});

      // 3. تحديث الحاضرين في خدمة التتبع
      await _trackingService.populateTodayAttendanceToTracking(
        companyId: widget.adminDelegate.companyUID,
        organizationId: widget.adminDelegate.organizationUID,
        zoneOf: _zones.resolve,
      );
    } catch (e, st) {
      debugPrint('LiveTracking: error populating tracking data: $e\n$st');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  /// TAS-716: asks the delegate's phone for its real location. Nothing is
  /// written for the delegate: the card keeps the real `lastUpdated` until
  /// the phone answers, and says so when it does not.
  Future<void> _requestPing(DelegateTrackingSession session) async {
    final l10n = _l10n;
    if (session.currentStatus == TrackingStatus.checkedOut) {
      AppSnackBar.showInfo(
        context,
        l10n.ltPingCheckedOut(session.delegateName),
      );
      return;
    }
    final result = await _trackingService.requestDelegatePing(
      delegateId: session.delegateId,
      requestedBy: widget.adminDelegate.uid,
    );
    if (!mounted) return;
    switch (result) {
      case PingRequestResult.sent:
        break;
      case PingRequestResult.noTrackingDoc:
        AppSnackBar.showError(
          context,
          l10n.ltPingNoTracking(session.delegateName),
        );
        return;
      case PingRequestResult.notAllowed:
        AppSnackBar.showError(
          context,
          l10n.ltPingNotAllowed(session.delegateName),
        );
        return;
      case PingRequestResult.notConfirmed:
        AppSnackBar.showInfo(context, l10n.ltPingNotConfirmed);
        return;
      case PingRequestResult.failed:
        AppSnackBar.showError(context, l10n.ltPingFailed);
        return;
    }
    AppSnackBar.showInfo(context, l10n.ltPingSent(session.delegateName));
    final answered = await _trackingService.waitForPingAnswer(
      delegateId: session.delegateId,
    );
    if (!mounted) return;
    if (answered) {
      AppSnackBar.showSuccess(
        context,
        l10n.ltPingAnswered(session.delegateName),
      );
    } else {
      AppSnackBar.showError(context, l10n.ltPingNoAnswer(session.delegateName));
    }
  }

  Future<void> _handleToggleTracking(
    DelegateTrackingSession session,
    bool newValue,
  ) async {
    final l10n = _l10n;
    try {
      await _trackingService.toggleTracking(
        delegateId: session.delegateId,
        enabled: newValue,
        supervisorId: widget.adminDelegate.uid,
        supervisorName: widget.adminDelegate.fullName.isNotEmpty
            ? widget.adminDelegate.fullName
            : widget.adminDelegate.firstName,
        scopeCompanyUID: widget.adminDelegate.companyUID,
        scopeOrganizationUID: widget.adminDelegate.organizationUID,
      );

      if (mounted) {
        AppSnackBar.showSuccess(
          context,
          newValue
              ? l10n.ltTrackingEnabledFor(session.delegateName)
              : l10n.ltTrackingDisabledFor(session.delegateName),
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(
          context,
          isTrackingPermissionDenied(e)
              ? l10n.ltTrackingNotAllowed
              : l10n.ltToggleFailed,
        );
      }
    }
  }

  /// TAS-730: the strings follow the app language.
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  /// TAS-529: super admin (no scope) and company staff clear the fake-GPS
  /// flag; an organization admin does not (the rules deny it). Pausing and
  /// resuming tracking is open to it too (TAS-732).
  bool get _canManageTracking =>
      widget.adminDelegate.companyUID.isNotEmpty ||
      widget.adminDelegate.organizationUID.isEmpty;

  Future<void> _handleClearMockFlag(DelegateTrackingSession session) async {
    // TAS-753: the delegate's scope, so a super admin's entry still reaches
    // the company's HR; the caller's when the session has none.
    final scope = clearMockAuditScope(
      sessionCompanyId: session.companyId,
      sessionOrganizationId: session.organizationId,
      callerCompanyUID: widget.adminDelegate.companyUID,
      callerOrganizationUID: widget.adminDelegate.organizationUID,
    );
    final l10n = _l10n;
    // TAS-837: the messenger is kept before the await. Right after a fresh
    // login the screen can be rebuilt (new State) while the write runs, so
    // `mounted` was false and the success message never showed.
    await clearMockFlagAndReport(
      messenger: ScaffoldMessenger.of(context),
      clear: () => _trackingService.clearMockLocationFlag(
        delegateId: session.delegateId,
        supervisorId: widget.adminDelegate.uid,
        supervisorName: widget.adminDelegate.fullName.isNotEmpty
            ? widget.adminDelegate.fullName
            : widget.adminDelegate.firstName,
        scopeCompanyUID: scope.companyUID,
        scopeOrganizationUID: scope.organizationUID,
      ),
      successText: l10n.ltMockFlagCleared(session.delegateName),
      failureText: l10n.ltMockFlagClearFailed,
    );
  }

  Future<void> _handleBulkToggle(
    List<DelegateTrackingSession> sessions,
    bool enable,
  ) async {
    if (sessions.isEmpty) return;
    final l10n = _l10n;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final ctxTheme = Theme.of(ctx);
        final ctxColorScheme = ctxTheme.colorScheme;

        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          title: Row(
            children: [
              Icon(
                enable ? Icons.radar_rounded : Icons.power_settings_new_rounded,
                color: enable ? ctxColorScheme.primary : ctxColorScheme.error,
              ),
              const SizedBox(width: 10),
              Text(
                enable ? l10n.ltEnableAllTitle : l10n.ltDisableAllTitle,
                style: ctxTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Text(
            enable
                ? l10n.ltEnableAllConfirm(sessions.length)
                : l10n.ltDisableAllConfirm(sessions.length),
            style: ctxTheme.textTheme.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                backgroundColor: enable
                    ? ctxColorScheme.primary
                    : ctxColorScheme.error,
                foregroundColor: enable
                    ? ctxColorScheme.onPrimary
                    : ctxColorScheme.onError,
              ),
              child: Text(
                enable ? l10n.ltConfirmEnable : l10n.ltConfirmDisable,
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBulkUpdating = true);
    try {
      final ids = sessions.map((s) => s.delegateId).toList();
      await _trackingService.bulkToggleTracking(
        delegateIds: ids,
        enabled: enable,
        supervisorId: widget.adminDelegate.uid,
        supervisorName: widget.adminDelegate.fullName.isNotEmpty
            ? widget.adminDelegate.fullName
            : widget.adminDelegate.firstName,
        scopeCompanyUID: widget.adminDelegate.companyUID,
        scopeOrganizationUID: widget.adminDelegate.organizationUID,
      );

      if (mounted) {
        AppSnackBar.showSuccess(
          context,
          enable ? l10n.ltBulkEnabled(ids.length) : l10n.ltBulkDisabled,
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(
          context,
          isTrackingPermissionDenied(e)
              ? l10n.ltTrackingNotAllowed
              : l10n.ltBulkFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _isBulkUpdating = false);
    }
  }

  List<DelegateTrackingSession> _filterSessions(
    List<DelegateTrackingSession> sessions,
  ) {
    return sessions.where((s) {
      // 1. Search query
      final matchesSearch =
          _searchQuery.isEmpty ||
          s.delegateName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.delegatePhone.contains(_searchQuery) ||
          s.branchName.toLowerCase().contains(_searchQuery.toLowerCase());

      if (!matchesSearch) return false;

      // 2. Branch filter
      if (_selectedBranch != 'all' && s.branchName != _selectedBranch) {
        return false;
      }

      // 3. Status filter
      switch (_selectedStatusFilter) {
        case 'tracking_active':
          return s.isTrackingEnabled;
        case 'inside':
          return s.isInside;
        case 'outside':
          return s.isOutside;
        case 'offline':
          return s.isOffline;
        default:
          return true;
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    final companyId = widget.adminDelegate.companyUID;
    final orgId = widget.adminDelegate.organizationUID;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(
                AppLocalizations.of(context)!.liveTrackingTitle,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              elevation: 0,
              scrolledUnderElevation: 2,
              backgroundColor: colorScheme.surface,
              actions: [
                // Toggle View: List vs Map
                IconButton(
                  icon: Icon(
                    _isMapView ? Icons.view_list_rounded : Icons.map_rounded,
                  ),
                  tooltip: _isMapView ? _l10n.ltShowList : _l10n.ltShowLiveMap,
                  onPressed: () {
                    setState(() {
                      if (_isMapView) {
                        _selectedDelegateId = null;
                      }
                      _isMapView = !_isMapView;
                    });
                  },
                ),
                if (_isSyncing || _isBulkUpdating)
                  const Padding(
                    padding: EdgeInsetsDirectional.symmetric(horizontal: 16.0),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.sync_rounded),
                    tooltip: _l10n.ltRefreshPresent,
                    onPressed: _populateInitialData,
                  ),
              ],
            )
          : null,
      // TAS-231: one listener per scope (and per retry generation). Creating
      // the stream in build() re-subscribed, and re-read every session doc,
      // on each setState (search, filters, map/table toggle).
      body: KeyedStreamBuilder<TrackingSessionsSnapshot>(
        key: ValueKey('live_tracking_stream_$_streamGeneration'),
        streamKey: (companyId, orgId, _streamGeneration),
        create: () => _trackingService.streamTrackingSessionsWithMetadata(
          companyId: companyId.isNotEmpty ? companyId : null,
          organizationId: companyId.isEmpty ? orgId : null,
        ),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            debugPrint(
              'LiveTracking: stream error: ${snapshot.error}\n${snapshot.stackTrace}',
            );
            return LiveTrackingLoadError(
              error: snapshot.error,
              onRetry: _restartStream,
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          // TAS-752: on a slow network the first snapshot can be an empty
          // cache read. Showing it drew an empty map on Cairo as if nobody
          // were present; keep loading until the server answers, then say
          // the connection is slow instead.
          final data = snapshot.data;
          if (data != null && !data.isFromCache) _serverConfirmed = true;
          if (data != null && data.isUnconfirmedEmpty && !_serverConfirmed) {
            _armUnconfirmedEmptyTimer();
            if (!_unconfirmedEmptyGraceOver) {
              return const Center(
                key: Key('live_tracking_waiting_server'),
                child: CircularProgressIndicator(),
              );
            }
            return LiveTrackingStillLoading(onRetry: _restartStream);
          }
          _unconfirmedEmptyTimer?.cancel();
          _unconfirmedEmptyTimer = null;

          final rawSessions =
              data?.sessions ?? const <DelegateTrackingSession>[];
          final enrichedSessions = rawSessions.map((s) {
            final realName = _delegateNamesMap[s.delegateId];
            final realPhone = _delegatePhonesMap[s.delegateId];
            final realPhoto = _delegatePhotosMap[s.delegateId];
            final isGeneric =
                s.delegateName == 'مندوب' ||
                s.delegateName == 'مندوب غير محدد' ||
                s.delegateName.trim().isEmpty ||
                s.delegateName.trim() == 'مندوب';

            final hasRealName = realName != null && realName.isNotEmpty;
            final effectiveName =
                (hasRealName && (isGeneric || s.delegateName != realName))
                ? realName
                : (isGeneric ? _l10n.unknownDelegate : s.delegateName);
            final effectivePhone =
                (s.delegatePhone.isEmpty && realPhone != null)
                ? realPhone
                : (realPhone != null && realPhone.isNotEmpty
                      ? realPhone
                      : s.delegatePhone);
            final effectivePhoto = (realPhoto != null && realPhoto.isNotEmpty)
                ? realPhoto
                : s.avatarUrl;

            return s.copyWith(
              delegateName: effectiveName,
              delegatePhone: effectivePhone,
              avatarUrl: effectivePhoto,
            );
          }).toList();
          // Only currently checked-in delegates, today in each session's
          // company zone (TAS-740; Africa/Cairo until the zone is read).
          _zones.ensure(rawSessions.map((s) => s.companyId));
          final allSessions = LiveTrackingActiveFilter.filterActive(
            enrichedSessions,
            now: now(),
            zoneOf: _zones.of,
          );
          final filteredSessions = _filterSessions(allSessions);

          // حساب الإحصائيات الحية (على القائمة المفلترة فقط)
          final totalCount = allSessions.length;
          final activeTrackingCount = allSessions
              .where((s) => s.isTrackingEnabled)
              .length;
          final insideCount = allSessions.where((s) => s.isInside).length;
          final outsideCount = allSessions.where((s) => s.isOutside).length;
          final offlineCount = allSessions.where((s) => s.isOffline).length;

          final bool allAreActive =
              totalCount > 0 && activeTrackingCount == totalCount;

          // جمع الفروع المتاحة للفلترة
          final branches = <String>{'all'};
          for (final s in allSessions) {
            if (s.branchName.isNotEmpty) branches.add(s.branchName);
          }

          final Widget content;
          if (_isMapView) {
            // Draw the company's branches (from its own tracking sessions,
            // any day) so the map never opens on a blank Cairo: HR web since
            // TAS-148, the supervisor app too since TAS-752. No extra query.
            final mapBranches = TrackingMapBranch.fromSessions(rawSessions);
            content = TrackingLiveMapView(
              sessions: filteredSessions,
              initialSelectedDelegateId: _selectedDelegateId,
              onToggleTracking: (session) {
                _handleToggleTracking(session, !session.isTrackingEnabled);
              },
              onClearMockFlag: _canManageTracking ? _handleClearMockFlag : null,
              onRefresh: _populateInitialData,
              onRequestPing: _requestPing,
              showRefreshControls: !_hrWeb,
              branches: mapBranches,
              emptyMapTitle: _emptyMapTitle(allSessions),
              emptyMapMessage: _emptyMapMessage(allSessions, mapBranches),
            );
          } else {
            content = RefreshIndicator(
              onRefresh: _populateInitialData,
              child: CustomScrollView(
                slivers: [
                  // 1. Stats Overview Cards
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        16.0,
                        12.0,
                        16.0,
                        8.0,
                      ),
                      child: TrackingStatsOverview(
                        totalCount: totalCount,
                        activeTrackingCount: activeTrackingCount,
                        insideCount: insideCount,
                        outsideCount: outsideCount,
                        offlineCount: offlineCount,
                        selectedFilter: _selectedStatusFilter,
                        onFilterChanged: (filter) {
                          setState(() => _selectedStatusFilter = filter);
                        },
                      ),
                    ),
                  ),

                  // 2. Search, M3 Filter Dropdowns & Bulk Actions (Single Web Row)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        16.0,
                        6.0,
                        16.0,
                        8.0,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isDesktop = constraints.maxWidth >= 768;

                          if (isDesktop) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // 1. Search Bar
                                Expanded(
                                  flex: 4,
                                  child: _buildSearchField(colorScheme),
                                ),
                                const SizedBox(width: 10),

                                // 2. Status Filter Dropdown (M3 Dropdown)
                                Expanded(
                                  flex: 3,
                                  child: _buildM3StatusMenu(
                                    colorScheme: colorScheme,
                                    totalCount: totalCount,
                                    activeTrackingCount: activeTrackingCount,
                                    insideCount: insideCount,
                                    outsideCount: outsideCount,
                                    offlineCount: offlineCount,
                                  ),
                                ),

                                // 3. Branch Filter Dropdown (M3 Dropdown)
                                if (branches.length > 1) ...[
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 3,
                                    child: _buildM3BranchMenu(
                                      colorScheme: colorScheme,
                                      branches: branches,
                                    ),
                                  ),
                                ],

                                // 4. Bulk Toggle Button (Responsive natural-sized button)
                                if (allSessions.isNotEmpty) ...[
                                  const SizedBox(width: 10),
                                  _buildBulkActionButton(
                                    colorScheme: colorScheme,
                                    allAreActive: allAreActive,
                                    totalCount: totalCount,
                                    allSessions: allSessions,
                                  ),
                                ],
                              ],
                            );
                          }

                          // Compact view for narrow screens / mobile
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildSearchField(colorScheme),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildM3StatusMenu(
                                      colorScheme: colorScheme,
                                      totalCount: totalCount,
                                      activeTrackingCount: activeTrackingCount,
                                      insideCount: insideCount,
                                      outsideCount: outsideCount,
                                      offlineCount: offlineCount,
                                    ),
                                  ),
                                  if (branches.length > 1) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _buildM3BranchMenu(
                                        colorScheme: colorScheme,
                                        branches: branches,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (allSessions.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: double.infinity,
                                  child: _buildBulkActionButton(
                                    colorScheme: colorScheme,
                                    allAreActive: allAreActive,
                                    totalCount: totalCount,
                                    allSessions: allSessions,
                                    isFullWidth: true,
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 8)),

                  // 4. Delegate Tracking List / Empty State
                  if (filteredSessions.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: EmptyState(
                          icon: Icons.radar_rounded,
                          title: allSessions.isEmpty
                              ? _l10n.ltEmptyNoneTitle
                              : _l10n.ltEmptyNoMatchTitle,
                          message: allSessions.isEmpty
                              ? _l10n.ltEmptyNoneMessage
                              : _l10n.ltEmptyNoMatchMessage,
                        ),
                      ),
                    )
                  else
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16.0,
                          4.0,
                          16.0,
                          24.0,
                        ),
                        child: DelegateTrackingTable(
                          sessions: filteredSessions,
                          onSelectDelegate: (session) {
                            setState(() {
                              _selectedDelegateId = session.delegateId;
                              _isMapView = true;
                            });
                          },
                          onToggleTracking: (session, val) =>
                              _handleToggleTracking(session, val),
                          onRefreshPing: _requestPing,
                        ),
                      ),
                    ),

                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            );
          }

          if (!widget.showAppBar && _hrWeb) {
            return Column(
              children: [
                _buildHrWebTopBar(
                  context: context,
                  totalCount: totalCount,
                  insideCount: insideCount,
                  outsideCount: outsideCount,
                ),
                Expanded(child: content),
              ],
            );
          }

          if (!widget.showAppBar) {
            return Column(
              children: [
                _buildEmbeddedTopBar(
                  context: context,
                  totalCount: totalCount,
                  insideCount: insideCount,
                  outsideCount: outsideCount,
                  allAreActive: allAreActive,
                  allSessions: allSessions,
                ),
                Expanded(child: content),
              ],
            );
          }

          return content;
        },
      ),
    );
  }

  Widget _buildSearchField(ColorScheme colorScheme) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: _searchController,
        onChanged: (val) => setState(() => _searchQuery = val.trim()),
        textAlignVertical: TextAlignVertical.center,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurface),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 0,
          ),
          hintText: _l10n.ltSearchHint,
          hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: colorScheme.primary,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: colorScheme.surfaceContainerHigh,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildM3StatusMenu({
    required ColorScheme colorScheme,
    required int totalCount,
    required int activeTrackingCount,
    required int insideCount,
    required int outsideCount,
    required int offlineCount,
  }) {
    String currentLabel;
    IconData currentIcon;
    Color currentIconColor = colorScheme.primary;

    switch (_selectedStatusFilter) {
      case 'tracking_active':
        currentLabel = _l10n.ltLabelWithCount(
          _l10n.ltFilterTrackingActive,
          activeTrackingCount,
        );
        currentIcon = Icons.radar_rounded;
        break;
      case 'inside':
        currentLabel = _l10n.ltLabelWithCount(
          _l10n.ltFilterInside,
          insideCount,
        );
        currentIcon = Icons.check_circle_outline_rounded;
        currentIconColor = TashilSemanticColors.of(context).success;
        break;
      case 'outside':
        currentLabel = _l10n.ltLabelWithCount(
          _l10n.ltFilterOutside,
          outsideCount,
        );
        currentIcon = Icons.warning_amber_rounded;
        currentIconColor = TashilSemanticColors.of(context).warning;
        break;
      case 'offline':
        currentLabel = _l10n.ltLabelWithCount(
          _l10n.ltStatusOffline,
          offlineCount,
        );
        currentIcon = Icons.cloud_off_rounded;
        currentIconColor = colorScheme.outline;
        break;
      case 'all':
      default:
        currentLabel = _l10n.ltLabelWithCount(
          _l10n.ltFilterAllStatuses,
          totalCount,
        );
        currentIcon = Icons.filter_alt_outlined;
        break;
    }

    return LayoutBuilder(
      builder: (context, menuConstraints) {
        final menuWidth = menuConstraints.maxWidth;
        return SizedBox(
          height: 44,
          child: PopupMenuButton<String>(
            tooltip: _l10n.ltFilterByStatus,
            offset: const Offset(0, 48),
            constraints: BoxConstraints(
              minWidth: menuWidth,
              maxWidth: menuWidth,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                width: 1,
              ),
            ),
            color: colorScheme.surfaceContainerHigh,
            elevation: 3,
            onSelected: (filter) {
              setState(() => _selectedStatusFilter = filter);
            },
            itemBuilder: (context) => [
              _buildM3MenuItem(
                value: 'all',
                label: _l10n.ltFilterAllStatuses,
                count: totalCount,
                icon: Icons.filter_alt_outlined,
                isSelected: _selectedStatusFilter == 'all',
                colorScheme: colorScheme,
              ),
              _buildM3MenuItem(
                value: 'tracking_active',
                label: _l10n.ltFilterTrackingActive,
                count: activeTrackingCount,
                icon: Icons.radar_rounded,
                isSelected: _selectedStatusFilter == 'tracking_active',
                colorScheme: colorScheme,
                accentColor: colorScheme.primary,
              ),
              _buildM3MenuItem(
                value: 'inside',
                label: _l10n.ltFilterInside,
                count: insideCount,
                icon: Icons.check_circle_outline_rounded,
                isSelected: _selectedStatusFilter == 'inside',
                colorScheme: colorScheme,
                accentColor: TashilSemanticColors.of(context).success,
              ),
              _buildM3MenuItem(
                value: 'outside',
                label: _l10n.ltFilterOutside,
                count: outsideCount,
                icon: Icons.warning_amber_rounded,
                isSelected: _selectedStatusFilter == 'outside',
                colorScheme: colorScheme,
                accentColor: TashilSemanticColors.of(context).warning,
              ),
              _buildM3MenuItem(
                value: 'offline',
                label: _l10n.ltFilterOfflineOrNotCheckedIn,
                count: offlineCount,
                icon: Icons.cloud_off_rounded,
                isSelected: _selectedStatusFilter == 'offline',
                colorScheme: colorScheme,
                accentColor: colorScheme.outline,
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(currentIcon, size: 18, color: currentIconColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      currentLabel,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 20,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildM3BranchMenu({
    required ColorScheme colorScheme,
    required Set<String> branches,
  }) {
    final currentLabel = _selectedBranch == 'all'
        ? _l10n.hrAttAllBranches
        : BranchDisplayCache.instance.displayName(_selectedBranch);

    return LayoutBuilder(
      builder: (context, menuConstraints) {
        final menuWidth = menuConstraints.maxWidth;
        return SizedBox(
          height: 44,
          child: PopupMenuButton<String>(
            tooltip: _l10n.ltFilterByBranch,
            offset: const Offset(0, 48),
            constraints: BoxConstraints(
              minWidth: menuWidth,
              maxWidth: menuWidth,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            color: colorScheme.surfaceContainerHigh,
            elevation: 3,
            onSelected: (branch) {
              setState(() => _selectedBranch = branch);
            },
            itemBuilder: (context) => branches.map((b) {
              final isSelected = _selectedBranch == b;
              return _buildM3MenuItem(
                value: b,
                label: b == 'all'
                    ? _l10n.hrAttAllBranches
                    : BranchDisplayCache.instance.displayName(b),
                count: null,
                icon: Icons.storefront_rounded,
                isSelected: isSelected,
                colorScheme: colorScheme,
                accentColor: isSelected ? colorScheme.primary : null,
              );
            }).toList(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.storefront_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      currentLabel,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 20,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBulkActionButton({
    required ColorScheme colorScheme,
    required bool allAreActive,
    required int totalCount,
    required List<DelegateTrackingSession> allSessions,
    bool isFullWidth = false,
  }) {
    if (allAreActive) {
      return SizedBox(
        height: 44,
        width: isFullWidth ? double.infinity : null,
        child: OutlinedButton.icon(
          onPressed: _isBulkUpdating
              ? null
              : () => _handleBulkToggle(allSessions, false),
          style: OutlinedButton.styleFrom(
            foregroundColor: colorScheme.error,
            backgroundColor: colorScheme.errorContainer.withValues(alpha: 0.35),
            side: BorderSide(
              color: colorScheme.error.withValues(alpha: 0.45),
              width: 1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          icon: _isBulkUpdating
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colorScheme.error,
                  ),
                )
              : const Icon(Icons.power_settings_new_rounded, size: 18),
          label: Text(
            _l10n.ltDisableAllCount(totalCount),
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
      );
    }

    return SizedBox(
      height: 44,
      width: isFullWidth ? double.infinity : null,
      child: FilledButton.tonalIcon(
        onPressed: _isBulkUpdating
            ? null
            : () => _handleBulkToggle(allSessions, true),
        style: FilledButton.styleFrom(
          foregroundColor: colorScheme.primary,
          backgroundColor: colorScheme.primaryContainer.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        icon: _isBulkUpdating
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorScheme.primary,
                ),
              )
            : const Icon(Icons.radar_rounded, size: 18),
        label: Text(
          _l10n.ltEnableAllCount(totalCount),
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildM3MenuItem({
    required String value,
    required String label,
    required int? count,
    required IconData icon,
    required bool isSelected,
    required ColorScheme colorScheme,
    Color? accentColor,
  }) {
    final effectiveColor =
        accentColor ??
        (isSelected ? colorScheme.primary : colorScheme.onSurface);

    return PopupMenuItem<String>(
      value: value,
      height: 40,
      child: Row(
        children: [
          Icon(icon, size: 18, color: effectiveColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? colorScheme.primary : colorScheme.onSurface,
              ),
            ),
          ),
          if (count != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primary.withValues(alpha: 0.15)
                    : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (isSelected)
            Icon(Icons.check_rounded, size: 18, color: colorScheme.primary)
          else
            const SizedBox(width: 18),
        ],
      ),
    );
  }

  String _emptyMapTitle(List<DelegateTrackingSession> allSessions) =>
      allSessions.isEmpty
      ? _l10n.ltEmptyMapNoneTitle
      : _l10n.ltEmptyMapNoMatchTitle;

  String _emptyMapMessage(
    List<DelegateTrackingSession> allSessions,
    List<TrackingMapBranch> branches,
  ) {
    if (allSessions.isNotEmpty) {
      return _l10n.ltEmptyMapNoMatchMessage;
    }
    return branches.isEmpty
        ? _l10n.ltEmptyMapNoBranches
        : _l10n.ltEmptyMapWithBranches;
  }

  /// HR web shell bar: view switch and live status only. The shell's top
  /// bar owns the refresh.
  Widget _buildHrWebTopBar({
    required BuildContext context,
    required int totalCount,
    required int insideCount,
    required int outsideCount,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('tracking_hr_web_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(bottom: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ButtonGroup<bool>(
              key: const ValueKey('tracking_view_switch'),
              variant: ButtonGroupVariant.connected,
              selected: {_isMapView},
              onSelectionChanged: (selection) {
                final val = selection.first;
                setState(() {
                  if (!val) _selectedDelegateId = null;
                  _isMapView = val;
                });
              },
              items: [
                ButtonGroupItem<bool>(
                  value: true,
                  label: _l10n.hrShellLiveMap,
                  icon: Icons.map_outlined,
                ),
                ButtonGroupItem<bool>(
                  value: false,
                  label: _l10n.ltDetailedList(totalCount),
                  icon: Icons.view_list_outlined,
                ),
              ],
            ),
            if (totalCount > 0) ...[
              const SizedBox(width: 12),
              HrStatusChip(
                label: _l10n.ltInsideZoneCount(insideCount),
                tone: HrStatusTone.success,
              ),
              if (outsideCount > 0) ...[
                const SizedBox(width: 8),
                HrStatusChip(
                  label: _l10n.ltOutsideZoneCount(outsideCount),
                  tone: HrStatusTone.warning,
                  icon: Icons.warning_amber_rounded,
                ),
              ],
            ],
            if (_isSyncing || _isBulkUpdating) ...[
              const SizedBox(width: 12),
              const SizedBox(
                key: ValueKey('tracking_syncing'),
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmbeddedTopBar({
    required BuildContext context,
    required int totalCount,
    required int insideCount,
    required int outsideCount,
    required bool allAreActive,
    required List<DelegateTrackingSession> allSessions,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // View Switcher (Map vs List) using standard TashilConnectedButtonGroup
            TashilConnectedButtonGroup<bool>(
              height: 38,
              selectedValue: _isMapView,
              onSelected: (val) {
                setState(() {
                  if (!val) {
                    _selectedDelegateId = null;
                  }
                  _isMapView = val;
                });
              },
              items: [
                TashilConnectedButtonItem<bool>(
                  value: true,
                  label: _l10n.hrShellLiveMap,
                  icon: Icons.map_rounded,
                ),
                TashilConnectedButtonItem<bool>(
                  value: false,
                  label: _l10n.ltDetailedList(totalCount),
                  icon: Icons.view_list_rounded,
                ),
              ],
            ),
            const SizedBox(width: 10),
            // Live status chips
            if (totalCount > 0) ...[
              SummaryLabel(
                _l10n.ltInsideShortCount(insideCount),
                container: TashilSemanticColors.of(context).successContainer,
                onContainer: TashilSemanticColors.of(
                  context,
                ).onSuccessContainer,
              ),
              const SizedBox(width: TashilSpacing.xs),
              if (outsideCount > 0)
                SummaryLabel(
                  _l10n.ltOutsideShortCount(outsideCount),
                  container: TashilSemanticColors.of(context).warningContainer,
                  onContainer: TashilSemanticColors.of(
                    context,
                  ).onWarningContainer,
                ),
              const SizedBox(width: 10),
            ],
            // Refresh Button
            if (_isSyncing || _isBulkUpdating)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              IconButton.filledTonal(
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                tooltip: _l10n.ltRefreshPresentData,
                onPressed: _populateInitialData,
                icon: const Icon(Icons.sync_rounded),
              ),
          ],
        ),
      ),
    );
  }
}
