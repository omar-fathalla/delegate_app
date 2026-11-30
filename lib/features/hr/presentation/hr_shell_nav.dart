import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/domain/entities/subscription_renewal.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// Indexed-stack slots of the HR shell. 0–8 are the original mobile tabs.
const int kHrTabAttendance = 0;
const int kHrTabTracking = 1;
const int kHrTabDevices = 2;
const int kHrTabLeaves = 3;
const int kHrTabPayroll = 4;
const int kHrTabFraud = 5;
const int kHrTabPhotos = 6;
const int kHrTabDelegates = 7;
const int kHrTabAdjustments = 8;
const int kHrTabSubscriptions = 9;
const int kHrTabRenewal = 10;
const int kHrTabTasks = 11;

/// Retired slot of the old «أذونات التصوير» page (TAS-149). Permissions now
/// live only in «الصور». The shell redirects this index (and the old
/// `supervisor_photo_permissions` menu id) to [kHrTabPhotos] on its
/// permissions view, so old links keep working. Not in the catalog.
const int kHrTabPhotoPermissions = 12;
const int kHrTabPenaltyCatalog = 13;
const int kHrTabPenalties = 14;
const int kHrTabOverview = 15;

/// «بلاغات أماكن الفروع» (TAS-397): company supervisors only.
const int kHrTabBranchReports = 16;
const int kHrShellTabCount = 17;

/// The tab `/hr/home` opens on. Web lands on the overview; mobile keeps the
/// attendance tab.
int hrShellHomeTab({required bool isWeb}) =>
    isWeb ? kHrTabOverview : kHrTabAttendance;

/// Where a shell item is rendered.
enum HrShellPlacement { sidebar, compactMenu, moreSheet }

/// One destination of the web HR shell.
///
/// Titles match the company-supervisor mobile menu. On web, [menuLabel] is
/// the one page name (TAS-138): the sidebar, the top bar title and the
/// inner-page breadcrumb all show it. Items that already lived
/// in the HR shell keep their tab index. Tools that only the supervisor menu
/// had are [webOnly] so the mobile HR shell stays as it is.
class HrShellItem {
  final String id;
  final String title;

  /// Shorter label for web menus only (sidebar, collapsed rail, compact
  /// menu, and the web "more" sheet). Null keeps [title]. Mobile menus
  /// never read this.
  final String? webTitle;
  final String subtitle;
  final String section;
  final IconData icon;
  final IconData selectedIcon;
  final int? tabIndex;
  final String? badgeCollection;

  /// Web URL of the tab: `/hr/<webSlug>` (TAS-139). Stable English slugs,
  /// never a name or other personal data. Null for items without a tab.
  final String? webSlug;
  final bool webOnly;
  final bool destructive;
  final bool requiresRenewalPermission;

  /// Shown only to the company supervisor ([UserRole.admin]); HR on the same
  /// shell does not get it (TAS-397, user decision 28 Nov).
  final bool companySupervisorOnly;

  const HrShellItem({
    required this.id,
    required this.title,
    this.webTitle,
    required this.subtitle,
    required this.section,
    required this.icon,
    required this.selectedIcon,
    this.tabIndex,
    this.badgeCollection,
    this.webSlug,
    this.webOnly = false,
    this.destructive = false,
    this.requiresRenewalPermission = false,
    this.companySupervisorOnly = false,
  });

  /// Menu label. Web uses [webTitle] when one is set; mobile keeps [title].
  String menuLabel({required bool isWeb}) =>
      isWeb ? (webTitle ?? title) : title;
}

const List<HrShellItem> kHrShellCatalog = [
  HrShellItem(
    id: 'overview',
    webSlug: 'home',
    title: 'الرئيسية',
    subtitle: 'حضور اليوم والسلاسل',
    section: 'الرئيسية',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    tabIndex: kHrTabOverview,
    webOnly: true,
  ),
  HrShellItem(
    id: 'profile',
    title: 'الملف الشخصي',
    subtitle: 'بيانات الحساب',
    section: 'الحساب',
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
  ),
  HrShellItem(
    id: 'delegate_subscriptions',
    webSlug: 'subscriptions',
    title: 'طلبات اشتراك واعتماد المناديب',
    webTitle: 'طلبات الاشتراك',
    subtitle: 'اعتماد طلبات تسجيل المناديب واشتراكاتهم',
    section: 'الكوادر والاشتراكات',
    icon: Icons.how_to_reg_outlined,
    selectedIcon: Icons.how_to_reg_rounded,
    tabIndex: kHrTabSubscriptions,
    webOnly: true,
  ),
  HrShellItem(
    id: 'delegate_renewal',
    webSlug: 'renewal',
    title: 'تجديد المناديب',
    subtitle: 'تجديد اشتراك مناديب الشركة',
    section: 'الكوادر والاشتراكات',
    icon: Icons.autorenew_outlined,
    selectedIcon: Icons.autorenew_rounded,
    tabIndex: kHrTabRenewal,
    webOnly: true,
    requiresRenewalPermission: true,
  ),
  HrShellItem(
    id: 'attendance',
    webSlug: 'attendance',
    title: 'سجل الحضور والانصراف',
    webTitle: 'الحضور والانصراف',
    subtitle: 'متابعة حضور وانصراف مناديب الشركة',
    section: 'الحضور والميدان',
    icon: Icons.event_available_outlined,
    selectedIcon: Icons.event_available_rounded,
    tabIndex: kHrTabAttendance,
  ),
  HrShellItem(
    id: 'delegates',
    webSlug: 'delegates',
    title: 'مناديب الشركة',
    subtitle: 'دليل مناديب الشركة',
    section: 'الكوادر والاشتراكات',
    icon: Icons.badge_outlined,
    selectedIcon: Icons.badge_rounded,
    tabIndex: kHrTabDelegates,
  ),
  HrShellItem(
    id: 'delegate_tracking',
    webSlug: 'tracking',
    title: 'التتبع المباشر', // TAS-433 (l10n liveTrackingTitle)
    webTitle: 'الخريطة الحية',
    subtitle: 'المواقع الميدانية اللحظية',
    section: 'الحضور والميدان',
    icon: Icons.radar_outlined,
    selectedIcon: Icons.radar_rounded,
    tabIndex: kHrTabTracking,
  ),
  HrShellItem(
    id: 'field_photos',
    webSlug: 'photos',
    title: 'الصور والزيارات الميدانية',
    webTitle: 'الصور',
    subtitle: 'صور الزيارات وأذونات التصوير',
    section: 'الحضور والميدان',
    icon: Icons.photo_library_outlined,
    selectedIcon: Icons.photo_library_rounded,
    tabIndex: kHrTabPhotos,
  ),
  HrShellItem(
    id: 'attendance_adjustments',
    webSlug: 'attendance/edits',
    title: 'سجل تعديلات الحضور والانصراف',
    webTitle: 'تعديلات الحضور',
    subtitle: 'التعديلات اليدوية على البصمات',
    section: 'الحضور والميدان',
    icon: Icons.history_edu_outlined,
    selectedIcon: Icons.history_edu_rounded,
    tabIndex: kHrTabAdjustments,
  ),
  HrShellItem(
    id: 'leaves_and_excuses',
    webSlug: 'leaves',
    title: 'طلبات الإجازات والأعذار',
    webTitle: 'طلبات الإجازات',
    subtitle: 'اعتماد الإجازات والأعذار',
    section: 'الطلبات والماليات',
    icon: Icons.event_note_outlined,
    selectedIcon: Icons.event_note_rounded,
    tabIndex: kHrTabLeaves,
    badgeCollection: 'leave_requests',
  ),
  HrShellItem(
    id: 'monthly_payroll',
    webSlug: 'payroll',
    title: 'مسير الرواتب والعمولات',
    webTitle: 'الرواتب',
    subtitle: 'كشوف الرواتب والبدلات',
    section: 'الطلبات والماليات',
    icon: Icons.account_balance_wallet_outlined,
    selectedIcon: Icons.account_balance_wallet_rounded,
    tabIndex: kHrTabPayroll,
  ),
  HrShellItem(
    id: 'anti_fraud',
    webSlug: 'security',
    title: 'تدقيق الأمان ومكافحة الاحتيال',
    webTitle: 'تدقيق الأمان',
    subtitle: 'محاولات التلاعب بالموقع والجهاز',
    section: 'الرقابة والأدوات',
    icon: Icons.security_outlined,
    selectedIcon: Icons.security_rounded,
    tabIndex: kHrTabFraud,
  ),
  HrShellItem(
    id: 'device_unbind_requests',
    webSlug: 'devices',
    title: 'طلبات فك وربط الأجهزة',
    webTitle: 'فك الأجهزة',
    subtitle: 'طلبات تغيير هاتف المندوب',
    // Web sidebar: الرقابة والأدوات, immediately after تدقيق الأمان.
    section: 'الرقابة والأدوات',
    icon: Icons.phonelink_lock_outlined,
    selectedIcon: Icons.phonelink_lock_rounded,
    tabIndex: kHrTabDevices,
    badgeCollection: 'device_unbind_requests',
  ),
  HrShellItem(
    id: 'branch_location_reports',
    webSlug: 'branch-reports',
    title: 'بلاغات أماكن الفروع',
    webTitle: 'أماكن الفروع',
    subtitle: 'بلاغات المناديب إن مكان الفرع غلط',
    section: 'الرقابة والأدوات',
    icon: Icons.wrong_location_outlined,
    selectedIcon: Icons.wrong_location_rounded,
    tabIndex: kHrTabBranchReports,
    companySupervisorOnly: true,
  ),
  HrShellItem(
    id: 'tasks',
    webSlug: 'tasks',
    title: 'المهام',
    subtitle: 'مهام المناديب ومتابعتها',
    section: 'الرقابة والأدوات',
    icon: Icons.task_alt_outlined,
    selectedIcon: Icons.task_alt_rounded,
    tabIndex: kHrTabTasks,
    webOnly: true,
  ),
  HrShellItem(
    id: 'penalty_rules_catalog',
    webSlug: 'penalties/rules',
    title: 'لائحة الغرامات والجزاءات',
    webTitle: 'لائحة الغرامات',
    subtitle: 'اللائحة المعتمدة للجزاءات',
    section: 'الرقابة والأدوات',
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book_rounded,
    tabIndex: kHrTabPenaltyCatalog,
    webOnly: true,
  ),
  HrShellItem(
    id: 'penalties_management',
    webSlug: 'penalties',
    title: 'نظام الغرامات والمخالفات',
    webTitle: 'نظام الغرامات',
    subtitle: 'إصدار ومتابعة الغرامات',
    section: 'الرقابة والأدوات',
    icon: Icons.gavel_outlined,
    selectedIcon: Icons.gavel_rounded,
    tabIndex: kHrTabPenalties,
    webOnly: true,
    destructive: true,
  ),
  HrShellItem(
    id: 'settings',
    title: 'الإعدادات',
    subtitle: 'إعدادات الحساب',
    section: 'الإعدادات',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
  ),
];

/// Tabs of the compact bottom bar, in order. On web the first slot is the
/// overview, so the attendance log moves into the "more" sheet.
List<int> hrBottomNavTabs({required bool isWeb}) => [
  isWeb ? kHrTabOverview : kHrTabAttendance,
  kHrTabDelegates,
  kHrTabTracking,
  kHrTabLeaves,
];

/// Menu id of the retired «أذونات التصوير» page. Selecting it opens
/// «الصور» on its permissions view (TAS-149).
const String kHrRetiredPhotoPermissionsId = 'supervisor_photo_permissions';

/// The tab a selection of [index] really shows. The retired permissions
/// slot shows «الصور».
int hrShellResolveTab(int index) =>
    index == kHrTabPhotoPermissions ? kHrTabPhotos : index;

HrShellItem? hrShellItemById(String id) {
  for (final item in kHrShellCatalog) {
    if (item.id == id) return item;
  }
  return null;
}

/// Items shown on one surface of the web shell.
///
/// Renewal stays hidden unless [canCreateSubscriptionRenewal] allows it, the
/// same rule as the supervisor menu. On web the profile row is not in the
/// sidebar (the header account button opens it). Settings stay in the footer
/// and at the end of the compact menu. The compact "more" sheet skips the
/// four bottom-nav tabs.
List<HrShellItem> hrShellItems({
  required Delegate delegate,
  required bool isWeb,
  required HrShellPlacement placement,
}) {
  final visible = <HrShellItem>[];
  for (final item in kHrShellCatalog) {
    if (item.webOnly && !isWeb) continue;
    if (item.companySupervisorOnly && delegate.role != UserRole.admin) {
      continue;
    }
    if (item.requiresRenewalPermission &&
        !canCreateSubscriptionRenewal(
          role: delegate.role,
          companyUID: delegate.companyUID,
        )) {
      continue;
    }
    final show = switch (placement) {
      HrShellPlacement.sidebar =>
        item.id != 'settings' && !(isWeb && item.id == 'profile'),
      HrShellPlacement.compactMenu => true,
      HrShellPlacement.moreSheet =>
        item.id != 'profile' &&
            item.id != 'settings' &&
            (item.tabIndex == null ||
                !hrBottomNavTabs(isWeb: isWeb).contains(item.tabIndex)),
    };
    if (show) visible.add(item);
  }
  return visible;
}

String hrShellHeaderTitle(int index) {
  index = hrShellResolveTab(index);
  for (final item in kHrShellCatalog) {
    if (item.tabIndex == index) return item.title;
  }
  return 'بوابة الموارد البشرية';
}

/// Short page name of a shell tab: the sidebar label on web, the full title
/// on mobile. Used as the first breadcrumb item of inner pages.
String hrShellPageLabel(int index, {required bool isWeb}) {
  index = hrShellResolveTab(index);
  for (final item in kHrShellCatalog) {
    if (item.tabIndex == index) return item.menuLabel(isWeb: isWeb);
  }
  return 'الرئيسية';
}

IconData hrShellHeaderIcon(int index) {
  index = hrShellResolveTab(index);
  for (final item in kHrShellCatalog) {
    if (item.tabIndex == index) return item.selectedIcon;
  }
  return Icons.business_center_rounded;
}

// ---------------------------------------------------------------------------
// Web URLs of the shell (TAS-139). The slugs live in [kHrShellCatalog]
// ([HrShellItem.webSlug]), so the sidebar, the top bar and the router read
// one table. Mobile never writes these URLs; it stays on `/hr/home`.
// ---------------------------------------------------------------------------

/// Query parameter that counts the inner pages open over a tab
/// (`/hr/attendance?inner=1`). It only gives the browser back button a
/// history entry to close; the page itself is never rebuilt from the URL.
const String kHrInnerQueryKey = 'inner';

/// Every shell path the router serves, `/hr/home` first.
List<String> hrShellRoutePaths() => [
  for (final item in kHrShellCatalog)
    if (item.webSlug != null && item.tabIndex != null) '/hr/${item.webSlug}',
];

/// Path segment of the delegate attendance detail page (TAS-190):
/// `/hr/<slug>/delegate/<delegateId>`. Only the id goes in the URL.
const String kHrDelegateDetailSegment = 'delegate';

/// Inner-page URL part ([pushHrInnerPage]'s `urlPath`) of the attendance
/// detail page of [delegateId].
String hrDelegateDetailUrlPath(String delegateId) =>
    '$kHrDelegateDetailSegment/${Uri.encodeComponent(delegateId)}';

/// The delegate id of a [hrDelegateDetailUrlPath], or null.
String? hrDelegateIdFromUrlPath(String? urlPath) {
  const prefix = '$kHrDelegateDetailSegment/';
  if (urlPath == null || !urlPath.startsWith(prefix)) return null;
  final raw = urlPath.substring(prefix.length);
  if (raw.isEmpty || raw.contains('/')) return null;
  try {
    final id = Uri.decodeComponent(raw);
    return id.trim().isEmpty ? null : id;
  } on ArgumentError {
    return null;
  }
}

/// Router paths of the delegate attendance detail page under every shell
/// page (`/hr/attendance/delegate/:delegateId`, ...), so a reload keeps the
/// tab it was opened from.
List<String> hrShellDelegateDetailRoutePaths() => [
  for (final path in hrShellRoutePaths())
    '$path/$kHrDelegateDetailSegment/:delegateId',
];

/// Splits a shell [path] into its tab path and the inner-page URL part
/// (`/hr/attendance/delegate/x` → (`/hr/attendance`, `delegate/x`)).
({String tabPath, String? innerUrl}) _splitShellPath(String path) {
  const marker = '/$kHrDelegateDetailSegment/';
  final at = path.lastIndexOf(marker);
  if (at > 0) {
    final inner = path.substring(at + 1);
    if (hrDelegateIdFromUrlPath(inner) != null) {
      return (tabPath: path.substring(0, at), innerUrl: inner);
    }
  }
  return (tabPath: path, innerUrl: null);
}

/// The inner-page URL part of a shell [path] (`delegate/<id>`), or null.
String? hrShellInnerUrlForPath(String path) {
  final split = _splitShellPath(path);
  if (split.innerUrl == null || _tabForSlugPath(split.tabPath) == null) {
    return null;
  }
  return split.innerUrl;
}

/// `/hr/<slug>` of [index]. The retired permissions slot is «الصور».
/// A tab without a slug falls back to `/hr/home`.
String hrShellPathForTab(int index) {
  index = hrShellResolveTab(index);
  for (final item in kHrShellCatalog) {
    if (item.tabIndex == index && item.webSlug != null) {
      return '/hr/${item.webSlug}';
    }
  }
  return '/hr/home';
}

/// The tab of a shell [path], or null when [path] is not a shell page.
/// A delegate detail path (`/hr/<slug>/delegate/<id>`) is on its tab.
int? hrShellTabForPath(String path) =>
    _tabForSlugPath(_splitShellPath(path).tabPath);

int? _tabForSlugPath(String path) {
  if (!path.startsWith('/hr/')) return null;
  final slug = path.substring(4);
  for (final item in kHrShellCatalog) {
    if (item.webSlug == slug) return item.tabIndex;
  }
  return null;
}

/// Location of [index] with [inner] inner pages open.
///
/// When the first inner page has its own address ([innerUrl], TAS-190) it
/// is part of the path and `?inner=` counts only the pages above it:
/// `/hr/attendance/delegate/<id>?inner=1` is two inner pages.
String hrShellLocation(int index, {int inner = 0, String? innerUrl}) {
  var path = hrShellPathForTab(index);
  var count = inner;
  if (innerUrl != null && inner > 0) {
    path = '$path/$innerUrl';
    count--;
  }
  return count > 0 ? '$path?$kHrInnerQueryKey=$count' : path;
}

/// Inner-page count in a shell [uri]; anything that is not a positive
/// number reads as 0. A delegate detail path counts as one more page.
int hrShellInnerDepth(Uri uri) {
  final value = int.tryParse(uri.queryParameters[kHrInnerQueryKey] ?? '');
  final query = value == null || value < 0 ? 0 : value;
  return query + (hrShellInnerUrlForPath(uri.path) == null ? 0 : 1);
}

/// Whether [delegate] may open [index] on this platform: the same rules as
/// the menus ([hrShellItems]), so a hidden tab cannot be opened by URL.
bool hrShellTabAllowed(Delegate delegate, int index, {required bool isWeb}) {
  index = hrShellResolveTab(index);
  return hrShellItems(
    delegate: delegate,
    isWeb: isWeb,
    placement: HrShellPlacement.compactMenu,
  ).any((item) => item.tabIndex == index);
}

/// Where the splash sends a restored session. On the web, a reload of a
/// shell URL (`/hr/payroll`) stays on that page instead of `/hr/home`. Inner
/// pages are not restored, so the query is dropped; a page with its own
/// address (`/hr/attendance/delegate/<id>`, TAS-190) is kept.
String hrShellRestoreLocation(String landing, Uri? current) {
  if (!WebRuntimePolicy.isWeb || landing != kWebHrSystemPath) return landing;
  if (current == null || hrShellTabForPath(current.path) == null) {
    return landing;
  }
  return current.path;
}
