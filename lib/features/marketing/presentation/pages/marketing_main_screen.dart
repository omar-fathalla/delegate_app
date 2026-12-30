import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/design/layout.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/navigation.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_promotion_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/branch_desktop_list.dart';
import 'package:delegate_app/features/marketing_search/presentation/pages/marketing_search_screen.dart';
import 'package:delegate_app/features/settings/presentation/pages/settings_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/monthly_photo_report_screen.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/core/widgets/universal_app_header.dart';
import 'package:delegate_app/core/widgets/app_logout_modal.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';

// Photo Permission Imports
import 'package:delegate_app/features/photo_permission/presentation/pages/marketing_permissions_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/pages/admin_tasks_screen.dart';
import 'package:delegate_app/features/tasks/presentation/pages/delegate_tasks_screen.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/pages/notifications_page.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/injection_container.dart' as di;

/// Pages that open inside the desktop shell, beside the three tabs
/// (TAS-1162). The first three are the rail's secondary destinations, in
/// order; the others open from the app bar and are not in the rail.
enum _DesktopPage { search, tasks, penalties, notifications, profile, settings }

class MarketingMainScreen extends StatefulWidget {
  final Delegate delegate;

  const MarketingMainScreen({super.key, required this.delegate});

  @override
  State<MarketingMainScreen> createState() => _MarketingMainScreenState();
}

class _MarketingMainScreenState extends State<MarketingMainScreen> {
  int _currentIndex = 0;

  /// TAS-820: one FAB slot per tab index (the tab widgets are rebuilt in
  /// every build). A tab's FAB («إضافة فرع» on the branches tab, «إنشاء
  /// مهمة» on the promoter's tasks tab) is drawn on this shell's Scaffold,
  /// so a snackbar that stays until closed (TAS-593) floats above it instead
  /// of covering it. Both role layouts have 3 tabs.
  static const _tabCount = 3;
  final List<ShellFabSlot> _fabSlots = List.generate(
    _tabCount,
    (_) => ShellFabSlot(),
  );

  /// Keeps the tabs mounted when a browser window crosses the desktop width
  /// and the shell around them changes (TAS-1161).
  final _tabsKey = GlobalKey();

  /// The branch open beside the list on a desktop browser (TAS-1161).
  final _desktopBranch = DesktopBranchSelection();

  /// The page open in the desktop shell instead of a tab (TAS-1162). Like a
  /// pushed route it starts fresh every time it opens.
  _DesktopPage? _desktopPage;

  /// Completes when [_desktopPage] closes, as a pushed route's future does.
  Completer<void>? _desktopPageClosed;

  /// The bell stays on screen beside the open notifications page, so the page
  /// passes it the new count at once, not when the page closes (TAS-1166).
  NotificationBloc? _badgeBloc;

  Future<void> _openDesktopPage(_DesktopPage page) {
    if (page == _desktopPage) return _desktopPageClosed!.future;
    _desktopPageClosed?.complete();
    final closed = _desktopPageClosed = Completer<void>();
    setState(() => _desktopPage = page);
    return closed.future;
  }

  void _selectTab(int index) {
    _desktopPageClosed?.complete();
    _desktopPageClosed = null;
    setState(() {
      _desktopPage = null;
      _currentIndex = index;
    });
  }

  @override
  void dispose() {
    _desktopBranch.dispose();
    for (final slot in _fabSlots) {
      slot.dispose();
    }
    super.dispose();
  }

  void _onMenuSelected(String value) {
    final delegate = widget.delegate;
    final isPromotionOnly = delegate.role == UserRole.marketingPromotion;

    switch (value) {
      case 'profile':
        context.push('/user-profile', extra: delegate);
        break;
      case 'search':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MarketingSearchScreen(
              organizationUID: delegate.organizationUID,
            ),
          ),
        );
        break;
      case 'photo_report':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => di.sl<PhotoPermissionBloc>(),
              child: MonthlyPhotoReportScreen(
                delegate: delegate,
                showAppBar: true,
              ),
            ),
          ),
        );
        break;
      case 'tasks':
        if (isPromotionOnly) {
          setState(() => _currentIndex = 2);
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => BlocProvider(
                create: (_) => di.sl<DelegateTasksBloc>(),
                child: DelegateTasksScreen(delegate: delegate),
              ),
            ),
          );
        }
        break;
      case 'penalties':
        if (isPromotionOnly) break;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => di.sl<PenaltyBloc>(),
              child: CompanyPenaltiesSettingsPage(
                delegate: widget.delegate,
                showAppBar: true,
              ),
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
    }
  }

  void _showLogoutDialog(BuildContext context) {
    AppLogoutModal.show(context, delegate: widget.delegate);
  }

  Widget _notificationsButton(AppLocalizations l10n, {bool desktop = false}) {
    final delegate = widget.delegate;
    return BlocProvider(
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

          Widget badge(Widget child) => Badge(
            label: Text('$unreadCount'),
            isLabelVisible: unreadCount > 0,
            child: child,
          );
          const icon = Icon(Icons.notifications_rounded);
          final button = IconButton(
            icon: desktop ? badge(icon) : icon,
            tooltip: l10n.notifications,
            // TAS-825: read the count again when the page closes.
            onPressed: () async {
              final bloc = context.read<NotificationBloc>();
              if (desktop) {
                _badgeBloc = bloc;
                await _openDesktopPage(_DesktopPage.notifications);
              } else {
                await context.push('/notifications', extra: delegate);
              }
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
          );
          return desktop ? button : badge(button);
        },
      ),
    );
  }

  /// Desktop browser shell (TAS-1161): the kit's navigation rail instead of
  /// the bottom bar. The menu entries of the phone header are in the rail;
  /// the account menu keeps the rest, with the settings last. Every page
  /// opens beside the rail (TAS-1162).
  Widget _buildDesktop(BuildContext context, Widget tabs) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final delegate = widget.delegate;
    final name = delegate.fullName.trim().isEmpty
        ? l10n.roleMarketing
        : delegate.fullName.trim();
    final page = _desktopPage;

    MenuItemButton item(
      String value,
      IconData icon,
      String title, {
      Color? color,
    }) => MenuItemButton(
      key: ValueKey('marketing_account_$value'),
      leadingIcon: Icon(icon, color: color),
      style: color == null
          ? null
          : MenuItemButton.styleFrom(foregroundColor: color),
      onPressed: () => switch (value) {
        'profile' => _openDesktopPage(_DesktopPage.profile),
        'settings' => _openDesktopPage(_DesktopPage.settings),
        _ => _onMenuSelected(value),
      },
      child: Text(title),
    );

    return Theme(
      data: theme.copyWith(
        navigationRailTheme: theme.navigationRailTheme.copyWith(
          backgroundColor: colorScheme.surfaceContainer,
        ),
      ),
      child: AdaptiveNavigationScaffold(
        title: switch (page) {
          null => [
            l10n.home,
            l10n.branches,
            l10n.marketingPhotoPermissionsTab,
          ][_currentIndex],
          _DesktopPage.search => l10n.search,
          _DesktopPage.tasks => l10n.tasks,
          _DesktopPage.penalties => l10n.violationsRecord,
          _DesktopPage.notifications => l10n.notifications,
          _DesktopPage.profile => l10n.profile,
          _DesktopPage.settings => l10n.settings,
        },
        primary: [
          TashilDestination(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: l10n.home,
          ),
          TashilDestination(
            icon: Icons.store_outlined,
            selectedIcon: Icons.store_rounded,
            label: l10n.branches,
          ),
          TashilDestination(
            icon: Icons.photo_library_outlined,
            selectedIcon: Icons.photo_library_rounded,
            label: l10n.marketingPhotoPermissionsNavLabel,
          ),
        ],
        secondary: [
          TashilDestination(
            icon: Icons.person_search_outlined,
            selectedIcon: Icons.person_search_rounded,
            label: l10n.search,
          ),
          TashilDestination(
            icon: Icons.task_alt_outlined,
            selectedIcon: Icons.task_alt_rounded,
            label: l10n.tasks,
          ),
          TashilDestination(
            icon: Icons.gavel_outlined,
            selectedIcon: Icons.gavel_rounded,
            label: l10n.adminPenaltiesTitle,
          ),
        ],
        // A page that is not in the rail selects nothing there.
        selectedIndex: page == null ? _currentIndex : _tabCount + page.index,
        onDestinationSelected: (index) => index < _tabCount
            ? _selectTab(index)
            : _openDesktopPage(_DesktopPage.values[index - _tabCount]),
        actions: [
          _notificationsButton(l10n, desktop: true),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: TashilSpacing.sm,
              end: TashilSpacing.lg,
            ),
            child: MenuAnchor(
              menuChildren: [
                item('profile', Icons.person_rounded, l10n.profile),
                item(
                  'logout',
                  Icons.logout_rounded,
                  l10n.logout,
                  color: colorScheme.error,
                ),
                const Divider(height: 1),
                item('settings', Icons.settings_rounded, l10n.settings),
              ],
              builder: (context, controller, _) => IconButton(
                key: const Key('marketing_account_menu'),
                tooltip: name,
                onPressed: () =>
                    controller.isOpen ? controller.close() : controller.open(),
                icon: AppAvatar(
                  imageUrl: delegate.personalPhotoUrl,
                  fallbackText: name,
                  radius: 18,
                  backgroundColor: colorScheme.primaryContainer,
                  foregroundColor: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ],
        body: tabs,
      ),
    );
  }

  Widget _buildDesktopPage(_DesktopPage page) {
    final delegate = widget.delegate;
    return switch (page) {
      _DesktopPage.search => MarketingSearchScreen(
        organizationUID: delegate.organizationUID,
        desktop: true,
      ),
      _DesktopPage.tasks => BlocProvider(
        create: (_) => di.sl<DelegateTasksBloc>(),
        child: DelegateTasksScreen(delegate: delegate, desktop: true),
      ),
      _DesktopPage.penalties => BlocProvider(
        create: (_) => di.sl<PenaltyBloc>(),
        child: CompanyPenaltiesSettingsPage(delegate: delegate, desktop: true),
      ),
      _DesktopPage.notifications => NotificationsPage(
        delegate: delegate,
        desktop: true,
        onUnreadCount: (count) {
          final bloc = _badgeBloc;
          if (bloc != null && !bloc.isClosed)
            bloc.add(UnreadCountUpdated(count));
        },
      ),
      _DesktopPage.profile => UserProfileScreen(
        delegate: delegate,
        showAppBar: false,
        maxContentWidth: DesktopContent.readingWidth,
      ),
      _DesktopPage.settings => SettingsScreen(
        delegate: delegate,
        showAppBar: false,
        maxContentWidth: DesktopContent.readingWidth,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final delegate = widget.delegate;
    final colorScheme = Theme.of(context).colorScheme;

    final isPromotionOnly = delegate.role == UserRole.marketingPromotion;

    // TAS-1161: branch marketing gets the desktop layout in a browser from
    // 840dp. The app and narrow browser windows keep the phone layout, and so
    // does large text in a window where two panes would be too tight for it.
    final desktop =
        !isPromotionOnly &&
        WebRuntimePolicy.isWeb &&
        TashilBreakpoint.of(context) >= TashilBreakpoint.expanded &&
        MediaQuery.sizeOf(context).width >=
            MediaQuery.textScalerOf(context).scale(600);
    // A narrow window shows the tab under the page; widening brings it back.
    final page = desktop ? _desktopPage : null;

    final screens = isPromotionOnly
        ? [
            MarketingPromotionHomeScreen(
              delegate: delegate,
              onNavigateTab: (tabIndex) {
                setState(() => _currentIndex = tabIndex);
              },
            ),
            BlocProvider(
              create: (_) => di.sl<PhotoPermissionBloc>(),
              child: MarketingPermissionsScreen(marketingDelegate: delegate),
            ),
            AdminTasksScreen(adminDelegate: delegate),
          ]
        : [
            MarketingHomeScreen(
              delegate: delegate,
              // Reloads when the branches changed in the other tab (TAS-1133).
              isActive: _currentIndex == 0 && page == null,
              onNavigateTab: (tabIndex) {
                setState(() => _currentIndex = tabIndex);
              },
              onOpenBranchDesktop: desktop
                  ? (branch) {
                      _desktopBranch.openToday(branch);
                      setState(() => _currentIndex = 1);
                    }
                  : null,
            ),
            // Index 1 of this list; its live listener runs only while the
            // tab is selected (TAS-231).
            BranchHomeScreen(
              marketingUser: delegate,
              isActive: _currentIndex == 1 && page == null,
              desktopBranch: desktop ? _desktopBranch : null,
            ),
            BlocProvider(
              create: (_) => di.sl<PhotoPermissionBloc>(),
              child: MarketingPermissionsScreen(
                marketingDelegate: delegate,
                desktop: desktop,
              ),
            ),
          ];

    assert(
      screens.length == _fabSlots.length,
      'TAS-820: one FAB slot per tab; update _tabCount with the tabs',
    );

    final tabs = M3FadeThroughIndexedStack(
      key: _tabsKey,
      index: page == null ? _currentIndex : _tabCount,
      lazy: true,
      children: [
        for (var i = 0; i < screens.length; i++)
          ShellFabHost(slot: _fabSlots[i], child: screens[i]),
        if (page == null)
          const SizedBox.shrink()
        else
          KeyedSubtree(key: ValueKey(page), child: _buildDesktopPage(page)),
      ],
    );
    if (desktop) return _buildDesktop(context, tabs);

    PopupMenuItem<String> buildPopupItem({
      required String value,
      required IconData icon,
      required String title,
      Color? color,
    }) {
      return PopupMenuItem<String>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Text(
                title,
                // TAS-958: menu text role from the theme, not fontSize.
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: UniversalAppHeader(
        delegate: delegate,
        extraActions: [
          // 1. زر الإشعارات
          _notificationsButton(l10n),
        ],
        onMenuSelected: _onMenuSelected,
        menuItems: [
          buildPopupItem(
            value: 'profile',
            icon: Icons.person_rounded,
            title: l10n.profile,
          ),
          buildPopupItem(
            value: 'search',
            icon: Icons.search_rounded,
            title: l10n.search,
          ),
          if (isPromotionOnly)
            buildPopupItem(
              value: 'photo_report',
              icon: Icons.collections_rounded,
              title: l10n.marketingMenuFieldPhotoReports,
            ),
          if (!isPromotionOnly)
            buildPopupItem(
              value: 'tasks',
              icon: Icons.task_alt_rounded,
              title: l10n.tasks,
            ),
          // المخالفات والغرامات دائماً فوق تسجيل الخروج لتطابق اللون الأحمر والتنسيق الموحد
          if (!isPromotionOnly)
            buildPopupItem(
              value: 'penalties',
              icon: Icons.gavel_rounded,
              title: l10n.adminPenaltiesTitle,
              color: colorScheme.error,
            ),
          buildPopupItem(
            value: 'logout',
            icon: Icons.logout_rounded,
            title: l10n.logout,
            color: colorScheme.error,
          ),
          const PopupMenuDivider(),
          // الإعدادات دائماً في أسفل القائمة
          buildPopupItem(
            value: 'settings',
            icon: Icons.settings_rounded,
            title: l10n.settings,
          ),
        ],
      ),
      body: tabs,
      // Keyed by tab so the Scaffold runs its FAB switch transition and never
      // keeps the old tab's FAB (same as AdminMainScreen, TAS-627).
      floatingActionButton: ShellFabOutlet(
        key: ValueKey('shellFab$_currentIndex'),
        slot: _fabSlots[_currentIndex],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          border: Border(
            top: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              width: 0.8,
            ),
          ),
        ),
        child: NavigationBar(
          backgroundColor: colorScheme.surfaceContainer,
          elevation: 0,
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) =>
              setState(() => _currentIndex = index),
          destinations: isPromotionOnly
              ? [
                  NavigationDestination(
                    icon: const Icon(Icons.home_rounded),
                    selectedIcon: const Icon(Icons.home_rounded),
                    label: l10n.home,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.photo_library_rounded),
                    selectedIcon: const Icon(Icons.photo_library_rounded),
                    label: l10n.marketingPhotoPermissionsNavLabel,
                    tooltip: l10n.marketingPhotoPermissionsTab,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.task_alt_rounded),
                    selectedIcon: const Icon(Icons.task_alt_rounded),
                    label: l10n.tasks,
                  ),
                ]
              : [
                  NavigationDestination(
                    icon: const Icon(Icons.home_rounded),
                    selectedIcon: const Icon(Icons.home_rounded),
                    label: l10n.home,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.store_rounded),
                    selectedIcon: const Icon(Icons.store_rounded),
                    label: l10n.branches,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.photo_library_rounded),
                    selectedIcon: const Icon(Icons.photo_library_rounded),
                    label: l10n.marketingPhotoPermissionsNavLabel,
                    tooltip: l10n.marketingPhotoPermissionsTab,
                  ),
                ],
        ),
      ),
    );
  }
}
