import 'dart:async';

import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/features/hr/domain/device_unbind_requests_scope.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_marketing_employees.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/branch_desktop_list.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/branches_marketing_home_desktop.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/desktop_account_menu.dart';
import 'package:delegate_app/features/notifications/presentation/pages/notifications_page.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/company_supervisor_navigation.dart';
import 'package:delegate_app/core/design/widgets/navigation.dart';
import 'package:delegate_app/core/widgets/header_notifications_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/widgets/keyed_stream_builder.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/features/admin/presentation/bloc/branch_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/marketing_permissions_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/super_admin_permissions_report_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/super_admin_photos_and_permissions_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_payment_receipts_report_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_collections_screen.dart';
import 'package:delegate_app/features/wallet/presentation/pages/super_admin_wallets_screen.dart';
import 'package:delegate_app/features/admin/presentation/utils/admin_privileged_staff_menu.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_branch_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_branches_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/create_admin_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_dashboard_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_hr_system_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/manage_admins_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/manage_marketing_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/anti_fraud_audit_screen.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_catalog_page.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_home_screen.dart';
import 'package:delegate_app/core/widgets/universal_app_header.dart';
import 'package:delegate_app/core/widgets/app_logout_modal.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/settings/presentation/pages/settings_screen.dart';
import 'package:delegate_app/features/tasks/presentation/pages/admin_tasks_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/admin_feedback_bloc.dart';
import 'package:delegate_app/features/feedback/presentation/pages/admin_feedbacks_screen.dart';
import 'package:delegate_app/features/notifications/presentation/pages/send_notification_screen.dart';
import 'package:delegate_app/features/marketing_search/presentation/pages/marketing_search_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branches_marketing_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_payment_history_page.dart';
import 'package:delegate_app/features/admin/presentation/pages/subscription_renewal_screen.dart';
import 'package:delegate_app/features/admin/domain/entities/subscription_renewal.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_session_control_screen.dart';
import 'package:delegate_app/features/tracking/presentation/pages/delegate_tracking_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:delegate_app/features/help_videos/domain/help_target.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_shell.dart';
import 'package:delegate_app/features/help_videos/presentation/pages/help_videos_page.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_device_unbind_requests_screen.dart';
import 'package:delegate_app/features/branch_reports/data/branch_location_report_repository.dart';
import 'package:delegate_app/features/branch_reports/presentation/branch_location_reports_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_field_photos_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_leaves_and_excuses_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_monthly_payroll_screen.dart';

import 'package:delegate_app/features/admin/presentation/pages/supervisor_attendance_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/supervisor_devices_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/supervisor_photos_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/supervisor_requests_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';

/// Pages that open inside the branches marketing manager's desktop shell,
/// beside the four tabs (TAS-1167). The first four are the rail's secondary
/// destinations, in order; the others open from the app bar.
enum _ManagerPage {
  tasks,
  search,
  sendNotification,
  report,
  notifications,
  profile,
  settings,
}

class AdminMainScreen extends StatefulWidget {
  final Delegate delegate;

  const AdminMainScreen({super.key, required this.delegate});

  /// Tests: replaces the company supervisor's pending-count streams
  /// (`leave_requests`, `delegate_requests`, `device_unbind_requests`),
  /// TAS-657, TAS-1129.
  @visibleForTesting
  static Stream<int> Function(String collection)? debugPendingCounts;

  /// Tests: replaces the role's tab screens (same count and order), so the
  /// shell can be pumped without every tab's Firebase data, TAS-627.
  @visibleForTesting
  static List<Widget> Function(Delegate delegate)? debugScreens;

  @override
  State<AdminMainScreen> createState() => _AdminMainScreenState();
}

class _AdminMainScreenState extends State<AdminMainScreen>
    with HelpVideosShell {
  int _currentIndex = const bool.fromEnvironment('REAL_TEST_START_BRANCH_TAB')
      ? 2
      : 0;
  late final List<Widget> _screens;

  // TAS-657: the company supervisor's pending counts, one listener per
  // collection for the shell's life (TAS-231), shown on the rail and on the
  // «الطلبات» tab.
  // TAS-1129: notifiers, because the merged screens show them on their own
  // tabs (one is a kept widget, the other a pushed route).
  final ValueNotifier<int> _pendingLeaves = ValueNotifier(0);
  final ValueNotifier<int> _pendingSubscriptions = ValueNotifier(0);

  /// TAS-1191: requests the base chain's admin sent back to the company.
  final ValueNotifier<int> _pendingFathalla = ValueNotifier(0);
  final ValueNotifier<int> _pendingUnbinds = ValueNotifier(0);

  /// The open tab of the supervisor's «الطلبات».
  final ValueNotifier<int> _requestsSection = ValueNotifier(
    SupervisorRequestsScreen.leavesSection,
  );

  /// The open tab of the supervisor's «سجل الحضور».
  final ValueNotifier<int> _attendanceSection = ValueNotifier(
    SupervisorAttendanceScreen.attendanceSection,
  );
  final List<StreamSubscription<int>> _badgeSubs = [];

  /// TAS-627: one FAB slot per tab index (not per widget: the branches
  /// marketing manager's BranchHomeScreen is rebuilt in every build). A tab's
  /// FAB is drawn on this shell's Scaffold, so a snackbar that stays until
  /// closed (TAS-593) floats above it instead of covering it.
  late final List<ShellFabSlot> _fabSlots;

  /// The manager's desktop shell (TAS-1167), the same as branch marketing's
  /// (`marketing_main_screen.dart`). The key keeps the tabs mounted when a
  /// browser window crosses the desktop width.
  final _managerTabsKey = GlobalKey();
  final _desktopBranch = DesktopBranchSelection();

  /// The page open instead of a tab; it starts fresh every time it opens.
  _ManagerPage? _managerPage;

  /// Completes when [_managerPage] closes, as a pushed route's future does.
  Completer<void>? _managerPageClosed;

  /// The bell, while it is beside the open notifications page.
  NotificationBloc? _badgeBloc;

  /// Changes when a penalty is decided on the home page, so an open
  /// penalties tab starts again with the new list.
  int _penaltiesVersion = 0;

  Future<void> _openManagerPage(_ManagerPage page) {
    if (page == _managerPage) return _managerPageClosed!.future;
    _managerPageClosed?.complete();
    final closed = _managerPageClosed = Completer<void>();
    setState(() => _managerPage = page);
    return closed.future;
  }

  /// Counts the asks of the home card for the pending photo requests.
  int _pendingPhotosRequest = 0;

  void _selectManagerTab(int index) {
    _managerPageClosed?.complete();
    _managerPageClosed = null;
    setState(() {
      _managerPage = null;
      _currentIndex = index;
    });
  }

  @override
  void initState() {
    super.initState();
    _listenSupervisorBadges();
    if (usesSupervisorDrawer(widget.delegate)) startHelpVideos(widget.delegate);
    final delegate = widget.delegate;
    final debugScreens = AdminMainScreen.debugScreens;
    if (debugScreens != null) {
      _screens = debugScreens(delegate);
    } else if (isSuperAdmin) {
      _screens = [
        SuperAdminDashboardScreen(
          delegate: delegate,
          onNavigateToBranches: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const AdminBranchesScreen(showAppBar: true),
            ),
          ),
          onNavigateToAddBranch: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const AddBranchScreen(showAppBar: true),
            ),
          ),
          onNavigateToCreateAdmin: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CreateAdminScreen(
                organizationUID: delegate.organizationUID,
                currentDelegate: delegate,
                currentUserRole: delegate.role,
              ),
            ),
          ),
          onNavigateToSendNotification: () => setState(() => _currentIndex = 2),
        ),
        // 2. كشف التزييف وسجل الأمان
        AntiFraudAuditScreen(delegate: delegate),
        // 3. إرسال إشعار
        SendNotificationScreen(senderDelegate: delegate, showAppBar: false),
        // 4. منظومة الغرامات والمخالفات
        BlocProvider(
          create: (_) => di.sl<PenaltyBloc>(),
          child: AdminPenaltiesListPage(
            adminDelegate: delegate,
            showAppBar: false,
          ),
        ),
      ];
    } else if (isTechnicalSupport) {
      _screens = [
        SuperAdminDashboardScreen(
          delegate: delegate,
          onNavigateToBranches: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const AdminBranchesScreen(showAppBar: true),
            ),
          ),
          onNavigateToAddBranch: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const AddBranchScreen(showAppBar: true),
            ),
          ),
          onNavigateToCreateAdmin: () => setState(() => _currentIndex = 3),
          onNavigateToSendNotification: () => setState(() => _currentIndex = 2),
          onNavigateToAntiFraud: () => setState(() => _currentIndex = 1),
        ),
        // 1. كشف التزييف وسجل الأمان وربط الأجهزة
        AntiFraudAuditScreen(delegate: delegate),
        // 2. إرسال إشعار
        SendNotificationScreen(senderDelegate: delegate, showAppBar: false),
        // 3. إنشاء أدمن
        CreateAdminScreen(
          organizationUID: delegate.organizationUID,
          currentDelegate: delegate,
          currentUserRole: delegate.role,
          showAppBar: false,
          onBack: () => setState(() => _currentIndex = 0),
        ),
      ];
    } else if (isBranchesMarketingManager) {
      // Built in [_managerTabs]: they depend on the window and on the tab.
      _screens = List.filled(4, const SizedBox.shrink());
    } else if (isOrganizationAdmin) {
      _screens = [
        AdminHomeScreen(adminDelegate: delegate),
        AdminTasksScreen(adminDelegate: delegate),
        // تبويب أذونات التصوير
        BlocProvider(
          create: (_) => di.sl<PhotoPermissionBloc>(),
          child: MarketingPermissionsScreen(marketingDelegate: delegate),
        ),
        // تبويب المخالفات والغرامات (قراءة + إضافة لمشرف الشركات)
        BlocProvider(
          create: (_) => di.sl<PenaltyBloc>(),
          child: CompanyPenaltiesSettingsPage(delegate: delegate),
        ),
      ];
    } else {
      _screens = [
        AdminHomeScreen(adminDelegate: delegate),
        AdminDelegatesScreen(adminDelegate: delegate),
        // تبويب سجل الحضور والانصراف (المهام انتقلت للقائمة الجانبية)
        // TAS-1130: مشرف الشركة بس، ومعاها طلبات التعديل وسجل التعديلات
        if (usesSupervisorDrawer(delegate))
          SupervisorAttendanceScreen(
            delegate: delegate,
            section: _attendanceSection,
          )
        else
          HRAttendanceScreen(hrDelegate: delegate, showAppBar: false),
        // تبويب الطلبات: طلبات الإجازات والأعذار الواردة من المناديب
        // (أذونات التصوير انتقلت للقائمة الجانبية)
        // TAS-1129: مشرف الشركة بس، ومعاها اشتراكات المناديب في تاب جنبها
        if (usesSupervisorDrawer(delegate))
          SupervisorRequestsScreen(
            delegate: delegate,
            section: _requestsSection,
            pendingLeaves: _pendingLeaves,
            pendingSubscriptions: _pendingSubscriptions,
            pendingFathalla: _pendingFathalla,
          )
        else
          HRLeavesAndExcusesScreen(hrDelegate: delegate, showAppBar: false),
      ];
    }
    _fabSlots = List.generate(_screens.length, (_) => ShellFabSlot());
  }

  /// TAS-1106: «افتح الشاشة» of a guide video.
  @override
  void openHelpTarget(HelpTarget target) {
    final tab = target.tab;
    if (tab != null) {
      setState(() => _currentIndex = tab);
    } else {
      _onMenuSelected(target.menu!);
    }
  }

  @override
  void dispose() {
    _desktopBranch.dispose();
    stopHelpVideos();
    for (final sub in _badgeSubs) {
      sub.cancel();
    }
    for (final slot in _fabSlots) {
      slot.dispose();
    }
    _pendingLeaves.dispose();
    _pendingSubscriptions.dispose();
    _pendingFathalla.dispose();
    _pendingUnbinds.dispose();
    _requestsSection.dispose();
    _attendanceSection.dispose();
    super.dispose();
  }

  /// TAS-627: the current tab's FAB, keyed by tab so the Scaffold runs its
  /// FAB switch transition and never keeps the old tab's FAB.
  Widget _shellFab() => ShellFabOutlet(
    key: ValueKey('shellFab$_currentIndex'),
    slot: _fabSlots[_currentIndex],
  );

  Stream<int> _pendingCount(String collection) {
    final override = AdminMainScreen.debugPendingCounts;
    if (override != null) return override(collection);
    // TAS-738: device-change requests by `co:<company>` (any company of the
    // delegate), the rest by companyUID.
    return companyPendingBadgeQuery(
      FirebaseFirestore.instance,
      collection,
      widget.delegate.companyUID,
    ).snapshots()
    // TAS-534: doc_reupload requests are not counted for scoped staff.
    .map((s) => s.docs.where((d) => shownToScopedStaff(d.data())).length);
  }

  /// TAS-1191: counts what waits for the supervisor, not what waits for the
  /// base chain's admin.
  Stream<int> _fathallaToFix() async* {
    final override = AdminMainScreen.debugPendingCounts;
    if (override != null) {
      yield* override('fathalla_requests');
      return;
    }
    final repo = FathallaFollowupRepository();
    final chain = await repo.baseChain();
    if (chain == null) return;
    yield* repo.watchActionRequired(chain.uid, widget.delegate.companyUID);
  }

  void _listenSupervisorBadges() {
    if (!usesSupervisorDrawer(widget.delegate) ||
        widget.delegate.companyUID.isEmpty) {
      return;
    }
    try {
      _badgeSubs
        ..add(
          _pendingCount('leave_requests').listen((n) {
            if (mounted) setState(() => _pendingLeaves.value = n);
          }, onError: (Object _) {}),
        )
        ..add(
          _pendingCount('delegate_requests').listen((n) {
            if (mounted) setState(() => _pendingSubscriptions.value = n);
          }, onError: (Object _) {}),
        )
        ..add(
          _pendingCount('device_unbind_requests').listen((n) {
            if (mounted) setState(() => _pendingUnbinds.value = n);
          }, onError: (Object _) {}),
        )
        ..add(
          _fathallaToFix().listen((n) {
            if (mounted) setState(() => _pendingFathalla.value = n);
          }, onError: (Object _) {}),
        );
    } catch (_) {
      // No Firebase (widget tests without an override): no counts.
    }
  }

  /// TAS-657: the company supervisor's shell, the same header and modal
  /// rail as the delegate (main_screen.dart): ☰ at the start (right in RTL),
  /// the bell at the end, no photo, the name and «مشرف الشركة» on every tab.
  Widget _buildCompanySupervisorShell(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final delegate = widget.delegate;
    final tabs = companySupervisorTabs(
      l10n,
      pendingLeaves: _pendingLeaves.value,
      pendingSubscriptions: _pendingSubscriptions.value,
      pendingFathalla: _pendingFathalla.value,
    );
    final entries = companySupervisorMenuEntries(
      delegate: delegate,
      l10n: l10n,
      pendingUnbinds: _pendingUnbinds.value,
      newHelpVideos: newHelpVideos,
    );
    void selectTab(int index) => setState(() => _currentIndex = index);
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: UniversalAppHeader(
        delegate: delegate,
        showActiveOrganization: false,
        useDrawer: true,
        menuHasNews: newHelpVideos > 0,
        menuItems: const [],
        onMenuSelected: _onMenuSelected,
        extraActions: [HeaderNotificationsButton(delegate: delegate)],
      ),
      drawer: ModalNavigationRail(
        primary: tabs,
        secondary: [for (final e in entries) e.destination],
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) {
          if (i < tabs.length) {
            selectTab(i);
          } else {
            _onMenuSelected(entries[i - tabs.length].value);
          }
        },
      ),
      body: M3FadeThroughIndexedStack(
        index: _currentIndex,
        lazy: true,
        children: [
          for (final screen in _indexedScreens)
            SupervisorRequestsScope(
              openSubscriptions: _openSubscriptions,
              child: screen,
            ),
        ],
      ),
      floatingActionButton: _shellFab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: selectTab,
        destinations: [
          for (final t in tabs)
            NavigationDestination(
              icon: t.iconWidget(),
              selectedIcon: t.iconWidget(selected: true),
              label: t.label,
            ),
        ],
      ),
    );
  }

  List<Widget> get _indexedScreens {
    // TAS-627: every tab gets its index's FAB slot on the shell.
    return [
      for (var i = 0; i < _screens.length; i++)
        ShellFabHost(slot: _fabSlots[i], child: _screens[i]),
    ];
  }

  /// The manager's four tabs, phone or [desktop].
  List<Widget> _managerTabs({required bool desktop}) {
    if (AdminMainScreen.debugScreens != null) return _screens;
    final delegate = widget.delegate;
    final page = desktop ? _managerPage : null;
    return [
      if (desktop)
        BranchesMarketingHomeDesktop(
          delegate: delegate,
          isActive: _currentIndex == 0 && page == null,
          onOpenPhotos: () {
            _pendingPhotosRequest++;
            _selectManagerTab(1);
          },
          onOpenPenalties: () => _selectManagerTab(3),
          onOpenTasks: () => _openManagerPage(_ManagerPage.tasks),
          onPenaltyDecided: () => setState(() => _penaltiesVersion++),
        )
      else
        BranchesMarketingHomeScreen(
          delegate: delegate,
          onNavigateTab: _selectManagerTab,
        ),
      BlocProvider(
        create: (_) => di.sl<PhotoPermissionBloc>(),
        child: MarketingPermissionsScreen(
          marketingDelegate: delegate,
          desktop: desktop,
          pendingRequest: _pendingPhotosRequest,
        ),
      ),
      // The lazy stack mounts it the first time its tab is selected (or when
      // REAL_TEST starts on it). Its live listener only runs while the tab is
      // selected (TAS-231).
      BranchHomeScreen(
        marketingUser: delegate,
        isActive: _currentIndex == 2 && page == null,
        desktopBranch: desktop ? _desktopBranch : null,
      ),
      BlocProvider(
        key: ValueKey(_penaltiesVersion),
        create: (_) => di.sl<PenaltyBloc>(),
        child: ManagerPenaltiesTab(delegate: delegate),
      ),
    ];
  }

  Widget _managerStack({required bool desktop}) {
    final tabs = _managerTabs(desktop: desktop);
    // A narrow window shows the tab under the page; widening brings it back.
    final page = desktop ? _managerPage : null;
    return M3FadeThroughIndexedStack(
      key: _managerTabsKey,
      index: page == null ? _currentIndex : tabs.length,
      lazy: true,
      children: [
        for (final (i, tab) in tabs.indexed)
          ShellFabHost(slot: _fabSlots[i], child: tab),
        if (_managerPage case final open?)
          // Stays mounted under a narrow window (typed text, results and
          // open dialogs survive a resize), laid out at a desktop width there.
          OverflowBox(
            key: ValueKey(open),
            minWidth: desktop ? null : 1280,
            maxWidth: desktop ? null : 1280,
            child: _buildManagerPage(open),
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }

  Widget _buildManagerPage(_ManagerPage page) {
    final delegate = widget.delegate;
    return switch (page) {
      _ManagerPage.tasks => AdminTasksScreen(
        adminDelegate: delegate,
        desktop: true,
      ),
      _ManagerPage.search => MarketingSearchScreen(
        organizationUID: delegate.organizationUID,
        desktop: true,
      ),
      _ManagerPage.sendNotification => SendNotificationScreen(
        senderDelegate: delegate,
        showAppBar: false,
      ),
      _ManagerPage.report => BlocProvider(
        create: (_) => di.sl<PhotoPermissionBloc>(),
        child: SuperAdminPermissionsReportScreen(
          delegate: delegate,
          desktop: true,
        ),
      ),
      _ManagerPage.notifications => NotificationsPage(
        delegate: delegate,
        desktop: true,
        onUnreadCount: (count) {
          final bloc = _badgeBloc;
          if (bloc != null && !bloc.isClosed) {
            bloc.add(UnreadCountUpdated(count));
          }
        },
      ),
      _ManagerPage.profile => UserProfileScreen(
        delegate: delegate,
        showAppBar: false,
        maxContentWidth: DesktopContent.readingWidth,
      ),
      _ManagerPage.settings => SettingsScreen(
        delegate: delegate,
        showAppBar: false,
        maxContentWidth: DesktopContent.readingWidth,
      ),
    };
  }

  /// TAS-1167: the manager on a desktop browser: the kit's rail with the tabs
  /// and the entries of the phone menu; every page opens beside it.
  Widget _buildManagerDesktop(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final page = _managerPage;
    final primary = [
      TashilDestination(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: l10n.home,
      ),
      TashilDestination(
        icon: Icons.photo_library_outlined,
        selectedIcon: Icons.photo_library_rounded,
        label: l10n.photoPermissions2,
      ),
      TashilDestination(
        icon: Icons.store_outlined,
        selectedIcon: Icons.store_rounded,
        label: l10n.branches,
      ),
      TashilDestination(
        icon: Icons.gavel_outlined,
        selectedIcon: Icons.gavel_rounded,
        label: l10n.adminPenaltiesTab,
      ),
    ];
    final secondary = [
      TashilDestination(
        icon: Icons.task_alt_outlined,
        selectedIcon: Icons.task_alt_rounded,
        label: l10n.tasks,
      ),
      TashilDestination(
        icon: Icons.person_search_outlined,
        selectedIcon: Icons.person_search_rounded,
        label: l10n.adminMenuSearch,
      ),
      TashilDestination(
        icon: Icons.campaign_outlined,
        selectedIcon: Icons.campaign_rounded,
        label: l10n.sendNewNotification,
      ),
      TashilDestination(
        icon: Icons.assessment_outlined,
        selectedIcon: Icons.assessment_rounded,
        label: l10n.adminMenuPermissionsReport,
      ),
    ];
    return Theme(
      data: theme.copyWith(
        navigationRailTheme: theme.navigationRailTheme.copyWith(
          backgroundColor: theme.colorScheme.surfaceContainer,
        ),
      ),
      child: AdaptiveNavigationScaffold(
        title: switch (page) {
          null => primary[_currentIndex].label,
          _ManagerPage.notifications => l10n.notifications,
          _ManagerPage.profile => l10n.profile,
          _ManagerPage.settings => l10n.settings,
          _ => secondary[page.index].label,
        },
        primary: primary,
        secondary: secondary,
        // A page that is not in the rail selects nothing there.
        selectedIndex: page == null
            ? _currentIndex
            : primary.length + page.index,
        onDestinationSelected: (index) => index < primary.length
            ? _selectManagerTab(index)
            : _openManagerPage(_ManagerPage.values[index - primary.length]),
        actions: [
          HeaderNotificationsButton(
            delegate: widget.delegate,
            onOpen: (bloc) {
              _badgeBloc = bloc;
              return _openManagerPage(_ManagerPage.notifications);
            },
          ),
          DesktopAccountMenu(
            delegate: widget.delegate,
            fallbackName: l10n.roleBranchesMarketingManager,
            onProfile: () => _openManagerPage(_ManagerPage.profile),
            onLogout: () => _showLogoutDialog(context),
            onSettings: () => _openManagerPage(_ManagerPage.settings),
          ),
        ],
        body: _managerStack(desktop: true),
      ),
    );
  }

  /// TAS-1129: «الطلبات» on its «اشتراكات المناديب» tab.
  void _openSubscriptions() {
    _requestsSection.value = SupervisorRequestsScreen.subscriptionsSection;
    setState(() => _currentIndex = 3);
  }

  /// TAS-1130: «سجل الحضور» on one of its tabs.
  void _openSupervisorAttendance(int section) {
    _attendanceSection.value = section;
    setState(() => _currentIndex = 2);
  }

  void _openSupervisorPhotos(int tab) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          SupervisorPhotosScreen(delegate: widget.delegate, initialTab: tab),
    ),
  );

  void _openSupervisorDevices(int tab) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => SupervisorDevicesScreen(
        delegate: widget.delegate,
        pendingUnbinds: _pendingUnbinds,
        initialTab: tab,
      ),
    ),
  );

  void _onMenuSelected(String value) {
    switch (value) {
      case 'anti_fraud':
        if (isSuperAdmin || isTechnicalSupport) {
          setState(() => _currentIndex = 1);
        } else if (usesSupervisorDrawer(widget.delegate)) {
          _openSupervisorDevices(SupervisorDevicesScreen.auditTab);
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AntiFraudAuditScreen(
                delegate: widget.delegate,
                showAppBar: true,
              ),
            ),
          );
        }
        break;
      case 'branches':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AdminBranchesScreen(showAppBar: true),
          ),
        );
        break;
      case 'add_branch':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AddBranchScreen(showAppBar: true),
          ),
        );
        break;
      case 'branch_attendance':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BranchHomeScreen(
              marketingUser: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'create_admin':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CreateAdminScreen(
              organizationUID: widget.delegate.organizationUID,
              currentDelegate: widget.delegate,
              currentUserRole: widget.delegate.role,
            ),
          ),
        );
        break;
      case 'delegate_renewal':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                SubscriptionRenewalScreen(supervisor: widget.delegate),
          ),
        );
        break;
      case 'company_payment_history':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CompanyPaymentHistoryPage(
              companyUID: widget.delegate.companyUID,
              companyName: widget.delegate.companyName,
            ),
          ),
        );
        break;
      case 'delegate_subscriptions':
        // No menu entry any more, but a guide video still opens it.
        if (usesSupervisorDrawer(widget.delegate)) {
          _openSubscriptions();
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                DelegateSubscriptionRequestsPage(currentAdmin: widget.delegate),
          ),
        );
        break;
      case 'super_admin_hr_system':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SuperAdminHRSystemScreen(delegate: widget.delegate),
          ),
        );
        break;
      case 'hr_system':
        if (isSuperAdmin) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  SuperAdminHRSystemScreen(delegate: widget.delegate),
            ),
          );
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HRAttendanceScreen(
              hrDelegate: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'hr_attendance':
        if (usesSupervisorDrawer(widget.delegate)) {
          _openSupervisorAttendance(
            SupervisorAttendanceScreen.attendanceSection,
          );
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HRAttendanceScreen(
              hrDelegate: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'delegate_tracking':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                DelegateTrackingScreen(adminDelegate: widget.delegate),
          ),
        );
        break;
      case 'leaves_and_excuses':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HRLeavesAndExcusesScreen(
              hrDelegate: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'monthly_payroll':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HRMonthlyPayrollScreen(
              hrDelegate: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'branch_location_reports':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                BranchLocationReportsScreen(viewer: widget.delegate),
          ),
        );
        break;
      case 'device_unbind_requests':
        if (usesSupervisorDrawer(widget.delegate)) {
          _openSupervisorDevices(SupervisorDevicesScreen.unbindTab);
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HRDeviceUnbindRequestsScreen(
              hrDelegate: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'super_admin_photos_and_permissions':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                SuperAdminPhotosAndPermissionsScreen(delegate: widget.delegate),
          ),
        );
        break;
      case 'field_photos':
        if (isSuperAdmin) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SuperAdminPhotosAndPermissionsScreen(
                delegate: widget.delegate,
                initialTabIndex: 1,
              ),
            ),
          );
          break;
        }
        if (usesSupervisorDrawer(widget.delegate)) {
          _openSupervisorPhotos(SupervisorPhotosScreen.photosTab);
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HRFieldPhotosScreen(
              hrDelegate: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'attendance_adjustments':
        if (usesSupervisorDrawer(widget.delegate)) {
          _openSupervisorAttendance(SupervisorAttendanceScreen.logSection);
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => HRAttendanceAdjustmentsScreen(
              hrDelegate: widget.delegate,
              showAppBar: true,
            ),
          ),
        );
        break;
      case 'photo_permissions':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => di.sl<PhotoPermissionBloc>()
                ..add(
                  const LoadPermissionsRequested(
                    organizationUID: '',
                    companyUID: '',
                  ),
                ),
              child: MarketingPermissionsScreen(
                marketingDelegate: widget.delegate,
              ),
            ),
          ),
        );
        break;
      case 'manage_delegates':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                AdminDelegatesScreen(adminDelegate: widget.delegate),
          ),
        );
        break;
      case 'session_control':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                SuperAdminSessionControlScreen(adminDelegate: widget.delegate),
          ),
        );
        break;
      case 'manage_admins':
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const ManageAdminsScreen()));
        break;
      case 'manage_marketing':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ManageMarketingScreen(
              // TAS-73: non-global staff list only their company / organization.
              scope: MarketingEmployeesScope.forUser(
                isGlobalStaff:
                    widget.delegate.role == UserRole.superAdmin ||
                    widget.delegate.role == UserRole.technicalSupport,
                companyUID: widget.delegate.companyUID,
                organizationUID: widget.delegate.organizationUID,
              ),
            ),
          ),
        );
        break;
      case 'manage_feedbacks':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => di.sl<AdminFeedbackBloc>(),
              child: const AdminFeedbacksScreen(),
            ),
          ),
        );
        break;
      case 'send_notification':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                SendNotificationScreen(senderDelegate: widget.delegate),
          ),
        );
        break;
      case 'permissions_report':
        if (isSuperAdmin) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SuperAdminPhotosAndPermissionsScreen(
                delegate: widget.delegate,
                initialTabIndex: 2,
              ),
            ),
          );
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => di.sl<PhotoPermissionBloc>(),
              child: SuperAdminPermissionsReportScreen(
                delegate: widget.delegate,
              ),
            ),
          ),
        );
        break;
      case 'receipts_report':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SuperAdminPaymentReceiptsReportScreen(
              delegate: widget.delegate,
            ),
          ),
        );
        break;
      case 'collections':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                SuperAdminCollectionsScreen(delegate: widget.delegate),
          ),
        );
        break;
      case 'wallets_management':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                SuperAdminWalletsScreen(adminDelegate: widget.delegate),
          ),
        );
        break;
      case 'penalties_management':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => di.sl<PenaltyBloc>(),
              child: AdminPenaltiesListPage(adminDelegate: widget.delegate),
            ),
          ),
        );
        break;
      case 'penalty_rules_catalog':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                PenaltyRulesCatalogPage(currentDelegate: widget.delegate),
          ),
        );
        break;
      case 'supervisor_photo_permissions':
        if (usesSupervisorDrawer(widget.delegate)) {
          _openSupervisorPhotos(SupervisorPhotosScreen.permissionsTab);
          break;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MultiBlocProvider(
              providers: [
                BlocProvider(create: (_) => di.sl<PhotoPermissionBloc>()),
                BlocProvider(create: (_) => di.sl<BranchBloc>()),
              ],
              child: SupervisorPermissionsScreen(
                supervisorDelegate: widget.delegate,
                showAppBar: true,
              ),
            ),
          ),
        );
        break;
      case 'tasks':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AdminTasksScreen(adminDelegate: widget.delegate),
          ),
        );
        break;
      case 'search':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MarketingSearchScreen(
              organizationUID: widget.delegate.organizationUID,
            ),
          ),
        );
        break;
      case 'logout':
        _showLogoutDialog(context);
        break;
      case 'settings':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                SettingsScreen(delegate: widget.delegate, showAppBar: true),
          ),
        );
        break;
      case 'help_videos':
        context.push(helpVideosLocation(), extra: widget.delegate);
        break;
      case 'profile':
        context.push('/user-profile', extra: widget.delegate);
        break;
    }
  }

  void _showLogoutDialog(BuildContext context) {
    AppLogoutModal.show(context, delegate: widget.delegate);
  }

  bool get isSuperAdmin =>
      adminShellKindFor(widget.delegate.role) == AdminShellKind.superAdmin;
  bool get isTechnicalSupport =>
      adminShellKindFor(widget.delegate.role) ==
      AdminShellKind.technicalSupport;
  bool get isOrganizationAdmin =>
      adminShellKindFor(widget.delegate.role) ==
      AdminShellKind.organizationAdmin;
  bool get isBranchesMarketingManager =>
      adminShellKindFor(widget.delegate.role) ==
      AdminShellKind.branchesMarketingManager;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (usesSupervisorDrawer(widget.delegate)) {
      return _buildCompanySupervisorShell(context, l10n);
    }
    if (isBranchesMarketingManager && useDesktopShell(context)) {
      return _buildManagerDesktop(context, l10n);
    }
    final delegate = widget.delegate;

    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final headerTitle = delegate.role == UserRole.technicalSupport
        ? (isArabic ? 'الدعم الفني' : 'Technical Support')
        : isBranchesMarketingManager
        ? l10n.roleBranchesMarketingManager
        : (isSuperAdmin ? null : delegate.companyName);

    final subtitle = isSuperAdmin
        ? (_currentIndex == 0
              ? l10n.home
              : _currentIndex == 1
              ? (isArabic
                    ? 'كشف التزييف وسجل الأمان'
                    : 'Anti-Fraud & Security Audit')
              : _currentIndex == 2
              ? (isArabic ? 'إرسال إشعار' : 'Send Notification')
              : (isArabic ? 'سجل المخالفات والغرامات' : 'Penalties Management'))
        : isTechnicalSupport
        ? (_currentIndex == 0
              ? l10n.home
              : _currentIndex == 1
              ? (isArabic
                    ? 'كشف التزييف وسجل الأمان'
                    : 'Anti-Fraud & Security Audit')
              : _currentIndex == 2
              ? (isArabic ? 'إرسال إشعار' : 'Send Notification')
              : l10n.createAdmin)
        : isOrganizationAdmin
        ? (_currentIndex == 0
              ? delegate.firstName
              : _currentIndex == 1
              ? l10n.tasks
              : _currentIndex == 2
              ? l10n.photoPermissions2
              : l10n.adminPenaltiesTitle)
        : isBranchesMarketingManager
        ? (_currentIndex == 0
              ? l10n.home
              : _currentIndex == 1
              ? l10n.photoPermissions2
              : _currentIndex == 2
              ? l10n.roleBranchMarketing
              : l10n.adminPenaltiesTitle)
        : (_currentIndex == 0
              ? (delegate.fullName.isNotEmpty
                    ? delegate.fullName
                    : delegate.firstName)
              : _currentIndex == 1
              ? l10n.companyDelegates
              : _currentIndex == 2
              ? (isArabic ? 'سجل الحضور والانصراف' : 'Attendance & Departure')
              : (isArabic ? 'طلبات الإجازات والأعذار' : 'Leave Requests'));

    Widget buildBadgeIcon(IconData icon, String collection) {
      if (widget.delegate.companyUID.isEmpty &&
          widget.delegate.organizationUID.isEmpty) {
        return Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
      }
      Query<Map<String, dynamic>> badgeQuery = FirebaseFirestore.instance
          .collection(collection)
          .where('status', isEqualTo: 'pending');
      if (widget.delegate.role == UserRole.organizationAdmin) {
        if (widget.delegate.organizationUID.isEmpty) {
          return Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          );
        }
        badgeQuery = badgeQuery.where(
          'organizationUID',
          isEqualTo: widget.delegate.organizationUID,
        );
        if (widget.delegate.companyUID.isNotEmpty) {
          badgeQuery = badgeQuery.where(
            'companyUID',
            isEqualTo: widget.delegate.companyUID,
          );
        }
      } else if (widget.delegate.companyUID.isNotEmpty) {
        badgeQuery = badgeQuery.where(
          'companyUID',
          isEqualTo: widget.delegate.companyUID,
        );
      } else {
        return Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
      }
      // TAS-231: subscribed once per scope, not on every build of the shell
      // (each tab switch / setState used to open a new listener).
      final query = badgeQuery;
      return KeyedStreamBuilder<QuerySnapshot>(
        streamKey: (
          collection,
          widget.delegate.role,
          widget.delegate.organizationUID,
          widget.delegate.companyUID,
        ),
        create: query.snapshots,
        builder: (context, snapshot) {
          // TAS-534: doc_reupload requests are not counted for scoped staff.
          final count =
              snapshot.data?.docs
                  .where(
                    (d) => shownToScopedStaff(
                      (d.data() as Map<String, dynamic>?) ?? const {},
                    ),
                  )
                  .length ??
              0;
          final iconWidget = Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          );
          if (count == 0) return iconWidget;
          return Badge(label: Text('$count'), child: iconWidget);
        },
      );
    }

    PopupMenuItem<String> buildPopupItem({
      required String value,
      IconData? icon,
      Widget? customIcon,
      required String title,
      Color? color,
    }) {
      // TAS-600: menu items take their text style from the theme (C-10,
      // labelLarge like M3 menus);
      // an icon + label row, the icon in onSurfaceVariant.
      final scheme = Theme.of(context).colorScheme;
      return PopupMenuItem<String>(
        value: value,
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Center(
                child:
                    customIcon ??
                    Icon(
                      icon,
                      size: 20,
                      color: color ?? scheme.onSurfaceVariant,
                    ),
              ),
            ),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Text(
                title,
                // M3 menu item label text: labelLarge.
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: UniversalAppHeader(
        delegate: delegate,
        showActiveOrganization: false,
        customTitle: _currentIndex == 0 ? null : subtitle,
        customSubtitle: _currentIndex == 0
            ? null
            : (headerTitle != null && headerTitle != subtitle
                  ? headerTitle
                  : null),
        showBackButton: _currentIndex != 0,
        onBackPressed: () => setState(() => _currentIndex = 0),
        extraActions: [
          BlocProvider(
            create: (_) => di.sl<NotificationBloc>()
              ..add(
                SubscribeToUnreadCount(
                  delegateUid: delegate.uid,
                  organizationId: delegate.organizationUID,
                  phoneNumber: delegate.phoneNumber,
                  userRole: delegate.role.name,
                  accountCreatedAt: delegate.createdAt,
                ),
              ),
            child: BlocBuilder<NotificationBloc, NotificationState>(
              builder: (context, state) {
                final unreadCount = state is NotificationLoaded
                    ? state.unreadCount
                    : 0;

                return Badge(
                  label: Text('$unreadCount'),
                  isLabelVisible: unreadCount > 0,
                  child: IconButton(
                    icon: const Icon(Icons.notifications_rounded),
                    tooltip: l10n.notifications,
                    // TAS-825: read the count again when the page closes.
                    onPressed: () async {
                      final bloc = context.read<NotificationBloc>();
                      await context.push('/notifications', extra: delegate);
                      if (bloc.isClosed) return;
                      bloc.add(
                        SubscribeToUnreadCount(
                          delegateUid: delegate.uid,
                          organizationId: delegate.organizationUID,
                          phoneNumber: delegate.phoneNumber,
                          userRole: delegate.role.name,
                          accountCreatedAt: delegate.createdAt,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 4),
        ],
        menuItems: [
          buildPopupItem(
            value: 'profile',
            icon: Icons.person_rounded,
            title: l10n.profile,
          ),
          if (isSuperAdmin ||
              isTechnicalSupport ||
              widget.delegate.role == UserRole.admin ||
              isOrganizationAdmin) ...[
            buildPopupItem(
              value: 'delegate_subscriptions',
              icon: Icons.how_to_reg_rounded,
              title: l10n.hrShellSubscriptionsTitle,
            ),
            // TAS-1003: the chain admin's own delegates (list → profile).
            if (chainAdminMenuIncludesDelegates(widget.delegate))
              buildPopupItem(
                value: manageDelegatesMenuValue,
                icon: Icons.groups_rounded,
                title: l10n.companyDelegates,
              ),
            if (canCreateSubscriptionRenewal(
              role: widget.delegate.role,
              companyUID: widget.delegate.companyUID,
            ))
              buildPopupItem(
                value: 'delegate_renewal',
                icon: Icons.autorenew_rounded,
                title: l10n.hrShellRenewalTitle,
              ),
            if (canCreateSubscriptionRenewal(
              role: widget.delegate.role,
              companyUID: widget.delegate.companyUID,
            ))
              buildPopupItem(
                value: 'company_payment_history',
                icon: Icons.history_rounded,
                title: l10n.supervisorPaymentHistoryTitle,
              ),
            if (isSuperAdmin) ...[
              buildPopupItem(
                value: 'super_admin_hr_system',
                customIcon: buildBadgeIcon(
                  Icons.badge_rounded,
                  'leave_requests',
                ),
                title: l10n.adminMenuHrSystem,
              ),
            ] else ...[
              buildPopupItem(
                value: 'hr_attendance',
                icon: Icons.co_present_rounded,
                title: l10n.hrShellAttendanceTitle,
              ),
              buildPopupItem(
                value: 'delegate_tracking',
                icon: Icons.radar_rounded,
                title: l10n.liveTrackingTitle,
              ),
              buildPopupItem(
                value: 'leaves_and_excuses',
                customIcon: buildBadgeIcon(
                  Icons.event_note_rounded,
                  'leave_requests',
                ),
                title: l10n.hrShellLeavesTitle,
              ),
              buildPopupItem(
                value: 'monthly_payroll',
                icon: Icons.account_balance_wallet_rounded,
                title: l10n.hrShellPayrollTitle,
              ),
            ],
            buildPopupItem(
              value: 'device_unbind_requests',
              customIcon: buildBadgeIcon(
                Icons.phonelink_lock_rounded,
                'device_unbind_requests',
              ),
              title: l10n.hrShellDevicesTitle,
            ),
            // TAS-397: company supervisor reviews; chain admin and global
            // staff close forwarded reports. Not HR or other roles.
            if (BranchReportViewer.of(widget.delegate) !=
                BranchReportViewer.none)
              buildPopupItem(
                value: 'branch_location_reports',
                icon: Icons.wrong_location_rounded,
                title: l10n.hrShellBranchReportsTitle,
              ),
            buildPopupItem(
              value: 'anti_fraud',
              icon: Icons.security_rounded,
              title: l10n.hrShellFraudTitle,
            ),
            if (isSuperAdmin) ...[
              buildPopupItem(
                value: 'super_admin_photos_and_permissions',
                icon: Icons.photo_library_rounded,
                title: l10n.adminMenuPhotosAndPermissions,
              ),
            ] else ...[
              buildPopupItem(
                value: 'field_photos',
                icon: Icons.photo_library_rounded,
                title: l10n.hrShellPhotosTitle,
              ),
            ],
            if (!isSuperAdmin) ...[
              buildPopupItem(
                value: 'attendance_adjustments',
                icon: Icons.history_edu_rounded,
                title: l10n.hrShellAdjustmentsTitle,
              ),
            ],
          ],
          if (isSuperAdmin || isTechnicalSupport) ...[
            buildPopupItem(
              value: 'branches',
              icon: Icons.storefront_rounded,
              title: l10n.branches,
            ),
            buildPopupItem(
              value: 'branch_attendance',
              icon: Icons.co_present_rounded,
              title: l10n.mktBranchAttendanceTitle,
            ),
            if (isSuperAdmin) ...[
              buildPopupItem(
                value: 'session_control',
                icon: Icons.sync_lock_rounded,
                title: l10n.adminMenuSessionControl,
              ),
              buildPopupItem(
                value: 'create_admin',
                icon: Icons.person_add_alt_1_rounded,
                title: l10n.createAdmin,
              ),
            ],
            if (privilegedStaffMenuIncludesManageDelegates(delegate.role)) ...[
              buildPopupItem(
                value: manageDelegatesMenuValue,
                icon: Icons.groups_rounded,
                title: l10n.adminMenuManageDelegates,
              ),
            ],
            if (isTechnicalSupport) ...[
              buildPopupItem(
                value: 'photo_permissions',
                icon: Icons.photo_library_rounded,
                title: l10n.photoPermissions2,
              ),
            ],
            buildPopupItem(
              value: 'manage_marketing',
              icon: Icons.campaign_rounded,
              title: l10n.manageMarketing,
            ),
            buildPopupItem(
              value: 'manage_feedbacks',
              icon: Icons.feedback_rounded,
              title: l10n.adminMenuFeedbacks,
            ),
            if (isTechnicalSupport) ...[
              buildPopupItem(
                value: 'send_notification',
                icon: Icons.send_rounded,
                title: l10n.adminMenuSendNotification,
              ),
            ],
            if (delegate.role != UserRole.technicalSupport &&
                !isSuperAdmin) ...[
              buildPopupItem(
                value: 'permissions_report',
                icon: Icons.analytics_rounded,
                title: l10n.adminMenuPermissionsReport,
              ),
            ],
            if (delegate.role != UserRole.technicalSupport) ...[
              buildPopupItem(
                value: 'receipts_report',
                icon: Icons.receipt_long_rounded,
                title: l10n.receiptsReport,
              ),
              buildPopupItem(
                value: 'collections',
                icon: Icons.request_quote_rounded,
                title: l10n.adminMenuCollections,
              ),
              buildPopupItem(
                value: 'wallets_management',
                icon: Icons.account_balance_wallet_rounded,
                title: l10n.adminMenuWallets,
              ),
            ],
          ],

          // المهام انتقلت من الشريط السفلي إلى القائمة لمشرف/مسؤول الشركة
          if (!isSuperAdmin &&
              !isTechnicalSupport &&
              !isOrganizationAdmin &&
              !isBranchesMarketingManager)
            buildPopupItem(
              value: 'tasks',
              icon: Icons.task_alt_rounded,
              title: l10n.tasks,
            ),
          if (!isSuperAdmin &&
              !isTechnicalSupport &&
              !isOrganizationAdmin &&
              !isBranchesMarketingManager)
            buildPopupItem(
              value: 'supervisor_photo_permissions',
              icon: Icons.collections_rounded,
              title: l10n.hrTabsPhotoPermissions,
            ),

          if (isBranchesMarketingManager) ...[
            buildPopupItem(
              value: 'tasks',
              icon: Icons.task_alt_rounded,
              title: l10n.adminMenuTasksManagement,
            ),
            buildPopupItem(
              value: 'search',
              icon: Icons.person_search_rounded,
              title: l10n.adminMenuSearch,
            ),
            buildPopupItem(
              value: 'permissions_report',
              icon: Icons.analytics_rounded,
              title: l10n.adminMenuPermissionsReport,
            ),
          ],

          // لائحة الغرامات والجزاءات الرسمية
          buildPopupItem(
            value: 'penalty_rules_catalog',
            icon: Icons.menu_book_rounded,
            title: l10n.hrShellPenaltyCatalogTitle,
          ),

          // نظام الغرامات في القائمة للأدوار التي لا تملكه كتبويب سفلي مباشر (في أسفل القائمة فوق الإعدادات)
          if (!isOrganizationAdmin &&
              !isSuperAdmin &&
              !isBranchesMarketingManager) ...[
            // TAS-600: a plain destination, not an error (TAS-387 rule).
            buildPopupItem(
              value: 'penalties_management',
              icon: Icons.gavel_rounded,
              title: l10n.hrShellPenaltiesTitle,
            ),
          ],

          // TAS-270: مدير تسويق الفروع يسجّل الخروج من القائمة زي باقي أدوار التسويق
          if (isBranchesMarketingManager)
            buildPopupItem(
              value: 'logout',
              icon: Icons.logout_rounded,
              title: l10n.logout,
              color: Theme.of(context).colorScheme.error,
            ),

          const PopupMenuDivider(),
          // الإعدادات دائماً في أسفل القائمة
          buildPopupItem(
            value: 'settings',
            icon: Icons.settings_rounded,
            title: l10n.settings,
          ),
        ],
        onMenuSelected: _onMenuSelected,
      ),
      body: isBranchesMarketingManager
          ? _managerStack(desktop: false)
          : M3FadeThroughIndexedStack(
              index: _currentIndex,
              lazy: true,
              children: _indexedScreens,
            ),
      floatingActionButton: _shellFab(),
      // TAS-600: the official NavigationBar (C-17) on its own
      // surfaceContainer from the theme, no extra frame or alpha border, for
      // every role that opens this shell.
      bottomNavigationBar: isSuperAdmin
          ? NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _currentIndex = index;
                });
              },
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_rounded),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: l10n.home,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.security_rounded),
                  selectedIcon: const Icon(Icons.security_rounded),
                  label: isArabic ? 'كشف التزييف' : 'Anti-Fraud',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.campaign_rounded),
                  selectedIcon: const Icon(Icons.campaign_rounded),
                  label: isArabic ? 'إرسال إشعار' : 'Notification',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.gavel_rounded),
                  selectedIcon: const Icon(Icons.gavel_rounded),
                  label: isArabic ? 'الغرامات' : 'Penalties',
                ),
              ],
            )
          : isTechnicalSupport
          ? NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _currentIndex = index;
                });
              },
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_rounded),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: l10n.home,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.security_rounded),
                  selectedIcon: const Icon(Icons.security_rounded),
                  label: isArabic ? 'كشف التزييف' : 'Anti-Fraud',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.campaign_rounded),
                  selectedIcon: const Icon(Icons.campaign_rounded),
                  label: isArabic ? 'إرسال إشعار' : 'Notification',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.admin_panel_settings_rounded),
                  selectedIcon: const Icon(Icons.admin_panel_settings_rounded),
                  label: l10n.createAdmin,
                ),
              ],
            )
          : isOrganizationAdmin
          ? NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _currentIndex = index;
                });
              },
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_rounded),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: l10n.home,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.task_alt_rounded),
                  selectedIcon: const Icon(Icons.task_alt_rounded),
                  label: l10n.tasks,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.photo_library_rounded),
                  selectedIcon: const Icon(Icons.photo_library_rounded),
                  label: l10n.photoPermissions2,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.gavel_rounded),
                  selectedIcon: const Icon(Icons.gavel_rounded),
                  label: l10n.adminPenaltiesTab,
                ),
              ],
            )
          : isBranchesMarketingManager
          ? NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: _selectManagerTab,
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_rounded),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: l10n.home,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.photo_library_rounded),
                  selectedIcon: const Icon(Icons.photo_library_rounded),
                  label: l10n.photoPermissions2,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.store_rounded),
                  selectedIcon: const Icon(Icons.store_rounded),
                  label: l10n.branches,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.gavel_rounded),
                  selectedIcon: const Icon(Icons.gavel_rounded),
                  label: l10n.adminPenaltiesTab,
                ),
              ],
            )
          : NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _currentIndex = index;
                });
              },
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_rounded),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: l10n.home,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.people_rounded),
                  selectedIcon: const Icon(Icons.people_rounded),
                  label: l10n.companyDelegates,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.event_available_outlined),
                  selectedIcon: const Icon(Icons.event_available_rounded),
                  label: isArabic ? 'الحضور' : 'Attendance',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.inbox_outlined),
                  selectedIcon: const Icon(Icons.inbox_rounded),
                  label: isArabic ? 'الطلبات' : 'Requests',
                ),
              ],
            ),
    );
  }
}

/// Penalties of the branches marketing manager: the desktop table on a wide
/// browser window (TAS-1166), the phone page everywhere else. The page keeps
/// its state when the window is resized.
@visibleForTesting
class ManagerPenaltiesTab extends StatelessWidget {
  const ManagerPenaltiesTab({super.key, required this.delegate});

  final Delegate delegate;

  @override
  Widget build(BuildContext context) => CompanyPenaltiesSettingsPage(
    delegate: delegate,
    desktop: useDesktopShell(context),
  );
}
