import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_promotion_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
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
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/private_label/presentation/pages/private_label_hub_screen.dart';
import 'package:delegate_app/injection_container.dart' as di;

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
  /// of covering it. Both role layouts have 4 tabs.
  static const _tabCount = 4;
  final List<ShellFabSlot> _fabSlots = List.generate(
    _tabCount,
    (_) => ShellFabSlot(),
  );

  @override
  void dispose() {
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
      case 'private_label':
      case 'private_label_report':
      case 'private_label_audit':
      case 'private_label_catalog':
        setState(() => _currentIndex = 3);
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final delegate = widget.delegate;
    final colorScheme = Theme.of(context).colorScheme;

    final isPromotionOnly = delegate.role == UserRole.marketingPromotion;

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
            PrivateLabelHubScreen(
              delegate: delegate,
              onNavigateTab: (tabIndex) {
                setState(() => _currentIndex = tabIndex);
              },
            ),
          ]
        : [
            MarketingHomeScreen(
              delegate: delegate,
              onNavigateTab: (tabIndex) {
                setState(() => _currentIndex = tabIndex);
              },
            ),
            // Index 1 of this list; its live listener runs only while the
            // tab is selected (TAS-231).
            BranchHomeScreen(
              marketingUser: delegate,
              isActive: _currentIndex == 1,
            ),
            BlocProvider(
              create: (_) => di.sl<PhotoPermissionBloc>(),
              child: MarketingPermissionsScreen(marketingDelegate: delegate),
            ),
            PrivateLabelHubScreen(
              delegate: delegate,
              onNavigateTab: (tabIndex) {
                setState(() => _currentIndex = tabIndex);
              },
            ),
          ];

    assert(
      screens.length == _fabSlots.length,
      'TAS-820: one FAB slot per tab; update _tabCount with the tabs',
    );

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
      body: M3FadeThroughIndexedStack(
        index: _currentIndex,
        lazy: true,
        children: [
          for (var i = 0; i < screens.length; i++)
            ShellFabHost(slot: _fabSlots[i], child: screens[i]),
        ],
      ),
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
                  const NavigationDestination(
                    icon: Icon(Icons.sell_outlined),
                    selectedIcon: Icon(Icons.sell_rounded),
                    label: 'Private Label',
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
                  const NavigationDestination(
                    icon: Icon(Icons.sell_outlined),
                    selectedIcon: Icon(Icons.sell_rounded),
                    label: 'Private Label',
                  ),
                ],
        ),
      ),
    );
  }
}
