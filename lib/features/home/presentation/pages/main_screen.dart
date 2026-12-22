import 'package:delegate_app/features/consent/employee_consent_screen.dart';
import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:delegate_app/core/services/analytics_events.dart';
import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:delegate_app/features/penalties/domain/policies/penalty_catalog_policy.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/core/widgets/offline_banner.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/features/help_videos/domain/help_target.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_shell.dart';
import 'package:delegate_app/features/help_videos/presentation/pages/help_videos_page.dart';
import 'package:delegate_app/features/home/presentation/pages/delegate_home_screen.dart';
import 'package:delegate_app/features/home/presentation/chain_auto_switch_session.dart';
import 'package:delegate_app/features/home/presentation/switch_delegate_chain.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:delegate_app/features/attendance/presentation/shift_tracking_keeper.dart';
import 'package:delegate_app/features/attendance/presentation/offline_queue_sender.dart';
import 'package:delegate_app/features/attendance/presentation/l10n/attendance_message_l10n.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/attendance/domain/repositories/attendance_repository.dart';
import 'package:delegate_app/core/network/connectivity_status.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history_paginated.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/settings/presentation/pages/settings_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/monthly_photo_report_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/photo_reports_refresh.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/auth/domain/delegate_chain_merge.dart';
import 'package:delegate_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/auth/domain/usecases/refresh_cached_delegate.dart';
import 'package:delegate_app/features/tasks/presentation/pages/delegate_tasks_screen.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_catalog_page.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/features/admin/presentation/pages/manage_organizations_page.dart';
import 'package:delegate_app/features/hr/presentation/pages/delegate_leaves_and_requests_screen.dart';
import 'package:delegate_app/features/wallet/presentation/pages/delegate_my_salary_screen.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/core/widgets/header_notifications_button.dart';
import 'package:delegate_app/core/widgets/universal_app_header.dart';
import 'package:delegate_app/core/widgets/app_logout_modal.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/core/design/widgets/navigation.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';

/// TAS-787 / TAS-1009: the shell's sender for what was saved offline. It
/// listens to the queue's [AttendanceOfflineQueue.changes], so a check-in or
/// check-out saved on a weak network (no network event) is retried while
/// the app stays open.
@visibleForTesting
OfflineQueueSender offlineQueueSenderFor({
  required String delegateId,
  required AttendanceRepository repository,
  required AttendanceOfflineQueue queue,
  required ValueListenable<bool> offline,
  required void Function(String message) onRejected,
}) => OfflineQueueSender(
  delegateId: delegateId,
  send: () => repository.syncPendingAttendance(userId: delegateId),
  pendingCount: () => queue.pendingCount(delegateId),
  offline: offline,
  onRejected: onRejected,
  queueChanges: queue.changes,
);

/// The copy of [current] in [latest] whose organization or company name
/// differs from the cached one, or null when nothing changed.
Delegate? freshProfileFor(Delegate current, List<Delegate> latest) {
  for (final d in latest) {
    if (d.uid != current.uid ||
        d.organizationUID != current.organizationUID ||
        d.companyUID != current.companyUID) {
      continue;
    }
    final org = d.organizationName.trim();
    final co = d.companyName.trim();
    if ((org.isNotEmpty && org != current.organizationName.trim()) ||
        (co.isNotEmpty && co != current.companyName.trim())) {
      return d;
    }
    return null;
  }
  return null;
}

/// The menu of this shell after the four tabs: (value, icon, selected icon,
/// label), in the AGENTS.md order.
@visibleForTesting
List<(String, IconData, IconData, String)> delegateMenuEntries({
  required UserRole role,
  required AppLocalizations l10n,
  required bool hasManyChains,
}) {
  return <(String, IconData, IconData, String)>[
    (
      'profile',
      Icons.person_outline_rounded,
      Icons.person_rounded,
      l10n.profile,
    ),
    // TAS-1115: «مرتبي», delegate tokens only (TAS-366).
    if (role == UserRole.delegate)
      (
        'salary',
        Icons.payments_outlined,
        Icons.payments_rounded,
        l10n.mySalary,
      ),
    (
      'help_videos',
      Icons.smart_display_outlined,
      Icons.smart_display_rounded,
      l10n.helpVideosTitle,
    ),
    ('tasks', Icons.task_alt_outlined, Icons.task_alt_rounded, l10n.tasks),
    if (canViewPenaltyCatalog(role))
      (
        'penalty_rules_catalog',
        Icons.menu_book_outlined,
        Icons.menu_book_rounded,
        l10n.violationsPolicy,
      ),
    ('penalties', Icons.gavel_outlined, Icons.gavel_rounded, l10n.myViolations),
    if (role == UserRole.superAdmin)
      (
        'manage_organizations',
        Icons.corporate_fare_outlined,
        Icons.corporate_fare_rounded,
        l10n.manageOrganizationsChains,
      ),
    if (role == UserRole.superAdmin ||
        role == UserRole.technicalSupport ||
        role == UserRole.organizationAdmin)
      (
        'delegate_subscriptions',
        Icons.how_to_reg_outlined,
        Icons.how_to_reg_rounded,
        l10n.delegateSubscriptionsMenu,
      ),
    if (hasManyChains)
      (
        'org_switch',
        Icons.swap_horiz_rounded,
        Icons.swap_horiz_rounded,
        l10n.switchOrganization,
      ),
    (
      'settings',
      Icons.settings_outlined,
      Icons.settings_rounded,
      l10n.settings,
    ),
    ('logout', Icons.logout_rounded, Icons.logout_rounded, l10n.logout),
  ];
}

/// TAS-1115: «مرتبي» from the menu, or from its guide video, so the role is
/// checked here too (delegate tokens only, TAS-366).
@visibleForTesting
void openMySalary(BuildContext context, Delegate delegate) {
  if (delegate.role != UserRole.delegate) return;
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => DelegateMySalaryScreen(delegate: delegate),
    ),
  );
}

class MainScreen extends StatefulWidget {
  final Delegate delegate;

  const MainScreen({super.key, required this.delegate});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with HelpVideosShell {
  int _currentIndex = 0;

  /// Scroll direction for the hiding navigation bar (TAS-350).
  final _bar = HideOnScroll();

  /// TAS-619: each tab's FAB is drawn on this Scaffold, so a snackbar that
  /// stays until closed floats above it instead of covering it.
  final List<ShellFabSlot> _fabSlots = List.generate(4, (_) => ShellFabSlot());

  /// Fixed per tab (not published after a frame), so opening a tab or
  /// switching tabs never shows the FAB jumping from the old place:
  /// attendance centred, «طلباتي» at the end (Scaffold default).
  static const List<FloatingActionButtonLocation?> _fabLocations = [
    null,
    FloatingActionButtonLocation.centerFloat,
    null,
    null,
  ];

  /// Tracks which tabs have been visited so we only build them once.
  final Set<int> _initializedTabs = {0}; // Tab 0 (Attendance) loads first

  List<Delegate> _allDelegates = [];

  /// Paused after an undo or a manual chain pick, for this login (TAS-245).
  bool get _autoSwitchPaused =>
      ChainAutoSwitchSession.isPaused(widget.delegate.uid);

  @override
  void initState() {
    super.initState();
    // An automatic chain switch rebuilds MainScreen (keyed by org): reopen
    // the tab the delegate was on (TAS-245).
    final tab = ChainAutoSwitchSession.takePendingTab();
    if (tab != null) {
      _currentIndex = tab;
      _initializedTabs.add(tab);
    }
    _loadAllDelegates();
    _watchPendingRequests();
    _keepShiftTracking();
    _sendOfflineQueue();
    startHelpVideos(widget.delegate);
    _supervisorTurnedOn =
        DelegateTrackingEngine.uiState.value.supervisorTurnedOn;
    DelegateTrackingEngine.uiState.addListener(_onTrackingUi);
  }

  /// TAS-850: «قام مشرفك بتشغيل التتبع المباشر…» only when the supervisor
  /// switches tracking from off to on during the shift.
  int _supervisorTurnedOn = 0;

  void _onTrackingUi() {
    final count = DelegateTrackingEngine.uiState.value.supervisorTurnedOn;
    if (count == _supervisorTurnedOn) return;
    _supervisorTurnedOn = count;
    if (!mounted) return;
    showTashilSnackBar(
      context,
      AppLocalizations.of(context)!.liveTrackingSupervisorOn,
    );
  }

  /// TAS-708: tracking comes back for an open shift when the app opens on
  /// any tab, not only when the attendance tab is built.
  ShiftTrackingKeeper? _keeper;

  void _keepShiftTracking() {
    _keeper?.dispose();
    _keeper = null;
    if (!WebRuntimePolicy.liveTrackingEnabled) return;
    // TAS-850: no keeper (and no delegate_tracking repair) without consent.
    if (!EmployeeConsentGate.allowsTracking()) return;
    if (!di.sl.isRegistered<GetHistoryPaginated>()) return;
    final d = widget.delegate;
    _keeper = ShiftTrackingKeeper(
      delegateId: d.uid,
      loadOpenShift: openShiftFrom(
        di.sl<GetHistoryPaginated>(),
        userId: d.uid,
        nationalityID: d.nationalityID,
        phoneNumber: d.phoneNumber,
      ),
      // TAS-784: a tracking doc left on the last shift is moved to this one.
      repairTrackingDoc: di.sl.isRegistered<AttendanceRemoteDataSource>()
          ? (open) =>
                di.sl<AttendanceRemoteDataSource>().repairTrackingForOpenShift(
                  delegateId: d.uid,
                  attendanceId: open.id,
                )
          : null,
      checkInQueued: (id) =>
          DelegateTrackingEngine.pendingOfflineCheckIn?.call(id) ?? false,
    )..attach();
  }

  /// TAS-787: what was saved offline is sent from any tab (open, resume,
  /// network back), not only once the attendance tab is built.
  OfflineQueueSender? _queueSender;

  void _sendOfflineQueue() {
    _queueSender?.dispose();
    _queueSender = null;
    if (!di.sl.isRegistered<AttendanceRepository>() ||
        !di.sl.isRegistered<AttendanceOfflineQueue>()) {
      return;
    }
    final uid = widget.delegate.uid;
    final queue = di.sl<AttendanceOfflineQueue>();
    ConnectivityStatus.instance.start();
    _queueSender = offlineQueueSenderFor(
      delegateId: uid,
      repository: di.sl<AttendanceRepository>(),
      queue: queue,
      offline: ConnectivityStatus.instance.isOffline,
      onRejected: (message) {
        if (!mounted) return;
        AppSnackBar.showError(context, attendanceMessageOf(context, message));
      },
    )..attach();
  }

  StreamSubscription<int>? _pendingSub;
  int _pendingRequests = 0;

  /// Badge on «طلباتي»: requests still waiting for an answer (user review
  /// 27 Nov 2026). No Firebase (widget tests) means no badge.
  void _watchPendingRequests() {
    _pendingSub?.cancel();
    try {
      _pendingSub = pendingRequestsCount(widget.delegate).listen((n) {
        if (mounted) setState(() => _pendingRequests = n);
      }, onError: (_) {});
    } catch (_) {
      _pendingSub = null;
    }
  }

  @override
  void didUpdateWidget(MainScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.delegate.organizationUID != widget.delegate.organizationUID ||
        oldWidget.delegate.companyUID != widget.delegate.companyUID ||
        oldWidget.delegate.uid != widget.delegate.uid) {
      final keep = ChainAutoSwitchSession.takePendingTab();
      setState(() {
        _fresh = null;
        _currentIndex = keep ?? 0;
        _initializedTabs.clear();
        _initializedTabs.add(0);
        if (keep != null) _initializedTabs.add(keep);
      });
      _loadAllDelegates();
      _watchPendingRequests();
      _keepShiftTracking();
      _sendOfflineQueue();
      startHelpVideos(widget.delegate);
    }
  }

  @override
  void dispose() {
    stopHelpVideos();
    DelegateTrackingEngine.uiState.removeListener(_onTrackingUi);
    _keeper?.dispose();
    _queueSender?.dispose();
    _pendingSub?.cancel();
    _bar.dispose();
    for (final slot in _fabSlots) {
      slot.dispose();
    }
    super.dispose();
  }

  List<Delegate> _filterDelegatesForContext(List<Delegate> delegates) {
    if (widget.delegate.role == UserRole.delegate) {
      // In mobile delegate workspace, only show field delegate/promoter chains
      final fieldProfiles = delegates
          .where((d) => d.role == UserRole.delegate)
          .toList();
      return fieldProfiles.isNotEmpty ? fieldProfiles : delegates;
    }
    return delegates;
  }

  Future<void> _loadAllDelegates() async {
    final repo = di.sl<AuthRepository>();
    var cached = const <Delegate>[];
    final result = await repo.getCachedAllDelegates();
    result.fold((_) {}, (delegates) {
      cached = delegates;
      if (mounted)
        setState(() => _allDelegates = _filterDelegatesForContext(delegates));
    });

    // Stale-While-Revalidate: fetch latest delegates from remote to sync new chains/organizations
    if (widget.delegate.phoneNumber.isNotEmpty) {
      // TAS-272: a delegate refreshes its own copies in every chain; the
      // staff lookup returned nothing for delegates, so new chains never
      // showed up until a re-login.
      if (widget.delegate.role == UserRole.delegate) {
        final remote = await repo.refreshDelegateProfiles(
          widget.delegate.phoneNumber,
        );
        remote.fold((_) {}, (read) {
          // TAS-681: a server read that failed falls back to the phone's
          // Firestore cache, which may hold one chain only; writing that over
          // the saved list hid «تبديل المنظمة» and the auto chain switch
          // until the next login. Merge instead of replacing.
          final merged = mergeDelegateChains(
            cached: cached,
            fresh: read.delegates,
            fromServer: read.fromServer,
            allowedIds: read.allowedIds,
          );
          _adoptLatest(merged, read.delegates);
        });
      } else {
        final remote = await repo.getDelegatesByPhone(
          widget.delegate.phoneNumber,
        );
        remote.fold((_) {}, (latest) => _adoptLatest(latest, latest));
      }
    }
  }

  void _adoptLatest(List<Delegate> list, List<Delegate> freshCopies) {
    if (list.isEmpty) return;
    // TAS-946: only while this person's session runs (a late write after
    // logout saves nothing), and on the device only for «تذكرني».
    di
        .sl<AuthLocalDataSource>()
        .refreshCachedAllDelegatesData(list.whereType<DelegateModel>().toList())
        .ignore();
    _adoptFreshNames(freshCopies);
    if (mounted) {
      setState(() => _allDelegates = _filterDelegatesForContext(list));
    }
  }

  /// The server copy of the profile in use, when its organization or company
  /// name changed since the cached one (TAS-384). The header and the home
  /// card read these names; without this they stayed as they were at sign in
  /// (empty, or an old name) until the next login.
  Delegate? _fresh;

  void _adoptFreshNames(List<Delegate> latest) {
    final current = widget.delegate;
    final match = freshProfileFor(current, latest);
    if (match == null || !mounted) return;
    setState(() => _fresh = match);
    // TAS-831: refresh only; never remembers a user without «تذكرني».
    di.sl<RefreshCachedDelegate>()(match);
  }

  void _showLogoutDialog(BuildContext context) {
    AppLogoutModal.show(context, delegate: widget.delegate);
  }

  void _onMenu(String value) {
    final delegate = _fresh ?? widget.delegate;
    if (value == 'profile') {
      context.push('/user-profile', extra: delegate);
    } else if (value == 'salary') {
      openMySalary(context, delegate);
    } else if (value == 'help_videos') {
      context.push(helpVideosLocation(), extra: delegate);
    } else if (value == 'penalties') {
      AnalyticsService.logEvent(AnalyticsEvents.penaltyViewed); // TAS-683
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => BlocProvider(
            create: (_) =>
                di.sl<PenaltyBloc>()..add(LoadDelegatePenaltiesEvent(delegate)),
            child: CompanyPenaltiesSettingsPage(
              delegate: delegate,
              showAppBar: true,
            ),
          ),
        ),
      );
    } else if (value == 'penalty_rules_catalog') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PenaltyRulesCatalogPage(currentDelegate: delegate),
        ),
      );
    } else if (value == 'delegate_subscriptions') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              DelegateSubscriptionRequestsPage(currentAdmin: delegate),
        ),
      );
    } else if (value == 'manage_organizations') {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ManageOrganizationsPage()),
      );
    } else if (value == 'org_switch') {
      _showOrgSwitcher(context, Theme.of(context).colorScheme);
    } else if (value == 'tasks') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => BlocProvider(
            create: (context) => di.sl<DelegateTasksBloc>(),
            child: DelegateTasksScreen(delegate: delegate),
          ),
        ),
      );
    } else if (value == 'leaves_and_requests') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DelegateLeavesAndRequestsScreen(delegate: delegate),
        ),
      );
    } else if (value == 'logout') {
      _showLogoutDialog(context);
    } else if (value == 'settings') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SettingsScreen(delegate: delegate, showAppBar: true),
        ),
      );
    }
  }

  /// TAS-1106: «افتح الشاشة» of a guide video.
  @override
  void openHelpTarget(HelpTarget target) {
    final tab = target.tab;
    if (tab != null) {
      _selectTab(tab);
    } else {
      _onMenu(target.menu!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final delegate = _fresh ?? widget.delegate;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: UniversalAppHeader(
        delegate: delegate,
        extraActions: [
          // TAS-657: the same bell widget as the company supervisor.
          HeaderNotificationsButton(delegate: delegate),
        ],
        useDrawer: true,
        menuHasNews: newHelpVideos > 0,
        onMenuSelected: _onMenu,
        menuItems: const [],
      ),
      drawer: _buildDrawer(context, delegate, l10n, _onMenu),
      body: _bar.listener(
        child: Column(
          children: [
            OfflineBanner(onRetry: () => setState(() {})),
            // TAS-850: GPS paused without consent, and the live
            // tracking status while a shift is tracked.
            const GpsConsentPausedCard(),
            const LiveTrackingStatusBanner(),
            Expanded(child: _buildBody(delegate)),
          ],
        ),
      ),
      // TAS-350 (C-17): M3 navigation bar that hides while the content
      // scrolls down and comes back on scroll up (never with a screen
      // reader on).
      // Keyed by tab, so the Scaffold runs its FAB switch transition.
      floatingActionButton: ShellFabOutlet(
        key: ValueKey('shellFab$_currentIndex'),
        slot: _fabSlots[_currentIndex],
      ),
      floatingActionButtonLocation: _fabLocations[_currentIndex],
      bottomNavigationBar: HidingNavigationBar(
        visible: _bar,
        destinations: _tabs(l10n),
        selectedIndex: _currentIndex,
        onDestinationSelected: _selectTab,
      ),
    );
  }

  /// Lazy-builds tabs: only creates a tab widget when it's first visited,
  /// then keeps it alive via M3FadeThroughIndexedStack with smooth M3 transition.
  Widget _buildBody(Delegate delegate) {
    return M3FadeThroughIndexedStack(
      index: _currentIndex,
      children: [
        // Tab 0: Home (always initialized)
        DelegateHomeScreen(
          delegate: delegate,
          memberships: _allDelegates,
          onNavigateToAttendance: () {
            setState(() {
              _currentIndex = 1;
              _initializedTabs.add(1);
            });
          },
        ),

        // Tab 1: Attendance
        if (_initializedTabs.contains(1))
          ShellFabHost(
            slot: _fabSlots[1],
            child: AttendanceScreen(
              delegate: delegate,
              memberships: _allDelegates,
              onAutoSwitchChain: _autoSwitchPaused ? null : _autoSwitchToChain,
              // TAS-681: «غيّر السلسلة» next to the outside-the-zone status.
              onSwitchChain: _allDelegates.length > 1
                  ? () =>
                        _showOrgSwitcher(context, Theme.of(context).colorScheme)
                  : null,
            ),
          )
        else
          const SizedBox.shrink(),

        // Tab 2: Leaves & Requests (طلباتي)
        if (_initializedTabs.contains(2))
          ShellFabHost(
            slot: _fabSlots[2],
            child: DelegateLeavesAndRequestsScreen(
              delegate: delegate,
              showAppBar: false,
            ),
          )
        else
          const SizedBox.shrink(),

        // Tab 3: Photo Reports
        if (_initializedTabs.contains(3))
          BlocProvider(
            create: (context) => di.sl<PhotoPermissionBloc>(),
            child: MonthlyPhotoReportScreen(
              delegate: delegate,
              // Single title: the workspace app bar; refresh = pull-to-refresh.
              showAppBar: false,
            ),
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }

  /// Switches chain because the delegate is standing in a branch of
  /// [target]'s chain (TAS-245). Stays on the attendance tab and offers
  /// an undo that also pauses auto switching for this session.
  Future<void> _autoSwitchToChain(Delegate target, String branchLabel) async {
    final previous = widget.delegate;
    if (target.organizationUID == previous.organizationUID &&
        target.companyUID == previous.companyUID) {
      return;
    }
    final refreshDelegate = di.sl<RefreshCachedDelegate>();
    await refreshDelegate(target);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final l10n = AppLocalizations.of(context)!;
    final chainLabel = target.companyName.isNotEmpty
        ? '${target.organizationName} - ${target.companyName}'
        : target.organizationName;
    ChainAutoSwitchSession.openTabAfterSwitch(1);
    context.go(homePathForRole(target.role), extra: target);
    // A MaterialBanner, not a SnackBar: the attendance tab shows sync
    // SnackBars right after the switch and AppSnackBar hides the current
    // one, which took the undo away (seen on the M31).
    Timer? autoHide;
    void hideBanner() {
      autoHide?.cancel();
      messenger.hideCurrentMaterialBanner();
    }

    messenger
      ..clearMaterialBanners()
      ..showMaterialBanner(
        MaterialBanner(
          leading: const Icon(Symbols.swap_horiz_rounded),
          content: Text(
            l10n.autoSwitchedToChainBranch(branchLabel, chainLabel),
          ),
          actions: [
            TextButton(onPressed: hideBanner, child: Text(l10n.okAction)),
            TextButton(
              onPressed: () async {
                hideBanner();
                // This MainScreen is already gone (keyed by org): use the
                // router captured before the switch.
                ChainAutoSwitchSession.pause(previous.uid);
                await refreshDelegate(previous);
                ChainAutoSwitchSession.openTabAfterSwitch(1);
                router.go(homePathForRole(previous.role), extra: previous);
              },
              child: Text(l10n.autoSwitchUndo),
            ),
          ],
        ),
      );
    autoHide = Timer(const Duration(seconds: 15), hideBanner);
  }

  // A chain picked by hand wins over location for this login (TAS-245);
  // the same switch the task loader uses (TAS-532).
  Future<void> _switchToOrganization(Delegate delegate) =>
      switchDelegateChain(context, delegate);

  void _showOrgSwitcher(BuildContext context, ColorScheme colorScheme) {
    final currentDelegate = widget.delegate;
    final l10n = AppLocalizations.of(context)!;

    showM3Dialog(
      context: context,
      builder: (dialogContext) {
        return SimpleDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          title: Row(
            children: [
              Icon(Symbols.swap_horiz_rounded, color: colorScheme.primary),
              const SizedBox(width: 12),
              Text(
                l10n.switchOrganization,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: colorScheme.onSurface),
              ),
            ],
          ),
          children: _allDelegates.map((delegate) {
            final isCurrentOrg =
                delegate.uid == currentDelegate.uid &&
                delegate.organizationUID == currentDelegate.organizationUID &&
                delegate.companyUID == currentDelegate.companyUID;

            final subtitleText = delegate.companyName.trim().isNotEmpty
                ? delegate.companyName.trim()
                : (delegate.role == UserRole.marketing ||
                          delegate.role == UserRole.marketingPromotion
                      ? AppLocalizations.of(context)!.orgMarketing
                      : (delegate.role == UserRole.admin ||
                                delegate.role == UserRole.superAdmin ||
                                delegate.role == UserRole.organizationAdmin
                            ? AppLocalizations.of(context)!.orgAdminPanel
                            : (delegate.role == UserRole.accountant
                                  ? AppLocalizations.of(context)!.orgAccounting
                                  : '')));

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Card(
                elevation: isCurrentOrg ? 0 : 1,
                color: isCurrentOrg
                    ? colorScheme.primaryContainer
                    : colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: isCurrentOrg
                      ? BorderSide(color: colorScheme.primary, width: 2)
                      : BorderSide.none,
                ),
                child: ListTile(
                  leading: Icon(
                    Symbols.business_rounded,
                    color: isCurrentOrg
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  title: Text(
                    delegate.organizationName.isNotEmpty
                        ? delegate.organizationName
                        : AppLocalizations.of(context)!.unknownOrganization,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                  subtitle: subtitleText.isNotEmpty
                      ? Text(
                          subtitleText,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        )
                      : null,
                  trailing: isCurrentOrg
                      ? Icon(
                          Symbols.check_circle_rounded,
                          color: colorScheme.primary,
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(dialogContext);
                    if (isCurrentOrg) {
                      showTashilSnackBar(
                        context,
                        AppLocalizations.of(context)!.alreadyInOrg,
                      );
                    } else {
                      _switchToOrganization(delegate);
                    }
                  },
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  /// The four bottom-bar destinations (C-17).
  List<TashilDestination> _tabs(AppLocalizations l10n) => [
    TashilDestination(
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: l10n.home,
    ),
    TashilDestination(
      icon: Icons.schedule_outlined,
      selectedIcon: Icons.watch_later_rounded,
      label: l10n.attendance,
    ),
    TashilDestination(
      icon: Icons.event_note_outlined,
      selectedIcon: Icons.event_note_rounded,
      label: l10n.navRequests,
      badge: _pendingRequests > 0 ? _pendingRequests : null,
    ),
    TashilDestination(
      icon: Icons.photo_library_outlined,
      selectedIcon: Icons.photo_library_rounded,
      label: l10n.navPhotoReports,
    ),
  ];

  void _selectTab(int index) {
    setState(() {
      _currentIndex = index;
      _initializedTabs.add(index); // Mark tab as visited
    });
    _bar.value = true;
    if (index == 3) PhotoReportsRefresh.request();
  }

  /// TAS-350 (C-18): secondary destinations in the M3 modal navigation rail
  /// (replaces the navigation drawer, which M3 no longer recommends). The
  /// rail lists the four tabs first, then the menu entries in the same order
  /// as before (AGENTS.md menu ordering), with logout last.
  Widget _buildDrawer(
    BuildContext context,
    Delegate delegate,
    AppLocalizations l10n,
    void Function(String) onMenu,
  ) {
    final entries = delegateMenuEntries(
      role: delegate.role,
      l10n: l10n,
      hasManyChains: _allDelegates.length > 1,
    );
    final tabs = _tabs(l10n);
    return ModalNavigationRail(
      primary: tabs,
      secondary: [
        for (final e in entries)
          TashilDestination(
            icon: e.$2,
            selectedIcon: e.$3,
            label: e.$4,
            badge: e.$1 == 'help_videos' && newHelpVideos > 0
                ? newHelpVideos
                : null,
          ),
      ],
      selectedIndex: _currentIndex,
      onDestinationSelected: (i) {
        if (i < tabs.length) {
          _selectTab(i);
        } else {
          onMenu(entries[i - tabs.length].$1);
        }
      },
    );
  }
}
