import 'package:delegate_app/core/design/widgets/navigation.dart';
import 'package:delegate_app/features/admin/domain/entities/subscription_renewal.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_payment_history_page.dart';
import 'package:delegate_app/features/admin/presentation/pages/subscription_renewal_screen.dart';
import 'package:delegate_app/features/branch_reports/data/branch_location_report_repository.dart';
import 'package:delegate_app/features/branch_reports/presentation/branch_location_reports_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// One secondary destination of the company supervisor's modal rail
/// (TAS-657). [value] is the same string the old popup menu sent to
/// `_onMenuSelected`, so the navigation logic does not change.
@immutable
class SupervisorMenuEntry {
  const SupervisorMenuEntry({
    required this.value,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badge,
  });

  final String value;
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// Pending count; null when there is nothing pending (no dot).
  final int? badge;

  TashilDestination get destination => TashilDestination(
        icon: icon,
        selectedIcon: selectedIcon,
        label: label,
        badge: badge,
      );
}

/// Company supervisor = [UserRole.admin] only (TAS-657). Not
/// `AdminShellKind.companySupervisor`, which also covers HR, accountant,
/// delegate and marketing roles.
bool usesSupervisorDrawer(Delegate delegate) => delegate.role == UserRole.admin;

int? _badge(int count) => count > 0 ? count : null;

/// The bottom tabs of the company supervisor, also the rail's primary
/// destinations. The leave requests count sits on «الطلبات» (TAS-657: the
/// rail no longer repeats the requests screen as a menu entry).
List<TashilDestination> companySupervisorTabs(
  AppLocalizations l10n, {
  int pendingLeaves = 0,
}) {
  final isArabic = l10n.localeName.startsWith('ar');
  return [
    TashilDestination(
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: l10n.home,
    ),
    TashilDestination(
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
      label: l10n.companyDelegates,
    ),
    TashilDestination(
      icon: Icons.event_available_outlined,
      selectedIcon: Icons.event_available_rounded,
      label: isArabic ? 'الحضور' : 'Attendance',
    ),
    TashilDestination(
      icon: Icons.inbox_outlined,
      selectedIcon: Icons.inbox_rounded,
      label: isArabic ? 'الطلبات' : 'Requests',
      badge: _badge(pendingLeaves),
    ),
  ];
}

/// The company supervisor's menu as rail destinations, same values and
/// conditions as the old popup for [UserRole.admin], minus the two screens
/// that are already bottom tabs (attendance log, leave requests).
///
/// Order (AGENTS.md menu rule): profile and the role's features first,
/// «نظام الغرامات والمخالفات» right above «تسجيل الخروج», settings last.
List<SupervisorMenuEntry> companySupervisorMenuEntries({
  required Delegate delegate,
  required AppLocalizations l10n,
  int pendingUnbinds = 0,
}) {
  final canRenew = canCreateSubscriptionRenewal(
    role: delegate.role,
    companyUID: delegate.companyUID,
  );
  return [
    SupervisorMenuEntry(
      value: 'profile',
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
      label: l10n.profile,
    ),
    const SupervisorMenuEntry(
      value: 'delegate_subscriptions',
      icon: Icons.how_to_reg_outlined,
      selectedIcon: Icons.how_to_reg_rounded,
      label: 'طلبات اشتراك واعتماد المناديب',
    ),
    if (canRenew) ...[
      const SupervisorMenuEntry(
        value: 'delegate_renewal',
        icon: Icons.autorenew_rounded,
        selectedIcon: Icons.autorenew_rounded,
        label: SubscriptionRenewalScreen.title,
      ),
      const SupervisorMenuEntry(
        value: 'company_payment_history',
        icon: Icons.history_rounded,
        selectedIcon: Icons.history_rounded,
        label: CompanyPaymentHistoryPage.title,
      ),
    ],
    SupervisorMenuEntry(
      value: 'delegate_tracking',
      icon: Icons.radar_rounded,
      selectedIcon: Icons.radar_rounded,
      label: l10n.liveTrackingTitle,
    ),
    const SupervisorMenuEntry(
      value: 'monthly_payroll',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
      label: 'مسير الرواتب والعمولات',
    ),
    SupervisorMenuEntry(
      value: 'device_unbind_requests',
      icon: Icons.phonelink_lock_outlined,
      selectedIcon: Icons.phonelink_lock_rounded,
      label: 'طلبات فك وربط الأجهزة',
      badge: _badge(pendingUnbinds),
    ),
    if (BranchReportViewer.of(delegate) != BranchReportViewer.none)
      const SupervisorMenuEntry(
        value: 'branch_location_reports',
        icon: Icons.wrong_location_outlined,
        selectedIcon: Icons.wrong_location_rounded,
        label: BranchReportsScreenTexts.title,
      ),
    const SupervisorMenuEntry(
      value: 'anti_fraud',
      icon: Icons.security_outlined,
      selectedIcon: Icons.security_rounded,
      label: 'تدقيق الأمان ومكافحة الاحتيال',
    ),
    const SupervisorMenuEntry(
      value: 'field_photos',
      icon: Icons.photo_library_outlined,
      selectedIcon: Icons.photo_library_rounded,
      label: 'الصور والزيارات الميدانية',
    ),
    const SupervisorMenuEntry(
      value: 'attendance_adjustments',
      icon: Icons.history_edu_outlined,
      selectedIcon: Icons.history_edu_rounded,
      label: 'سجل تعديلات الحضور والانصراف',
    ),
    SupervisorMenuEntry(
      value: 'tasks',
      icon: Icons.task_alt_outlined,
      selectedIcon: Icons.task_alt_rounded,
      label: l10n.tasks,
    ),
    const SupervisorMenuEntry(
      value: 'supervisor_photo_permissions',
      icon: Icons.collections_outlined,
      selectedIcon: Icons.collections_rounded,
      label: 'أذونات التصوير',
    ),
    const SupervisorMenuEntry(
      value: 'penalty_rules_catalog',
      icon: Icons.menu_book_outlined,
      selectedIcon: Icons.menu_book_rounded,
      label: 'لائحة الغرامات والجزاءات',
    ),
    // TAS-600 / TAS-387: plain destinations, not errors.
    const SupervisorMenuEntry(
      value: 'penalties_management',
      icon: Icons.gavel_outlined,
      selectedIcon: Icons.gavel_rounded,
      label: 'نظام الغرامات والمخالفات',
    ),
    SupervisorMenuEntry(
      value: 'logout',
      icon: Icons.logout_rounded,
      selectedIcon: Icons.logout_rounded,
      label: l10n.logout,
    ),
    SupervisorMenuEntry(
      value: 'settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
      label: l10n.settings,
    ),
  ];
}
