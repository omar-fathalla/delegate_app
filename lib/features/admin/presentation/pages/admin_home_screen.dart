import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:delegate_app/features/attendance/domain/attendance_day_logs.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_add_chains_sheet.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:delegate_app/core/widgets/keyed_stream_builder.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_dashboard_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_dashboard_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_dashboard_state.dart';
import 'package:delegate_app/features/profile/domain/awaiting_chain_copy.dart';
import 'package:delegate_app/features/profile/data/models/delegate_identity.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/pull_to_refresh.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/monthly_photo_report_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_choice_screen.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_company_delegates.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/core/services/firestore_resilience_helper.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/core/utils/promo_clock_binding.dart';
import 'package:delegate_app/features/admin/presentation/widgets/company_exclusive_card_intro.dart';

/// Org-admin must query only their organization. Company supervisors
/// keep the company-wide (empty org) path so they can see every chain.
/// TAS-973: a chain (organization) admin with no company. The attendance
/// sheet reads every company of the chain for this user instead of the
/// `companies/''/delegates` path, which was empty (blocked on the web).
@visibleForTesting
bool isChainAdminWithoutCompany(Delegate d) =>
    d.role == UserRole.organizationAdmin &&
    d.organizationUID.isNotEmpty &&
    d.companyUID.isEmpty;

String _dashboardOrganizationUID(Delegate d) {
  if (d.role == UserRole.organizationAdmin) return d.organizationUID;
  return d.companyUID.isNotEmpty ? '' : d.organizationUID;
}

/// TAS-260: the pending-requests badge reads at most this many documents.
const int pendingRequestsBadgeCap = 100;

/// Badge text for [count] pending requests read with [pendingRequestsBadgeCap]:
/// a full page means there may be more, so it shows "100+".
String pendingRequestsBadgeLabel(int count) =>
    count >= pendingRequestsBadgeCap ? '$pendingRequestsBadgeCap+' : '$count';

class AdminHomeScreen extends StatelessWidget {
  final Delegate adminDelegate;

  /// Optional alternate layout (used by the web-only desktop shell). When null
  /// the default mobile layout is used, unchanged.
  final AdminHomeLayoutBuilder? layoutBuilder;

  const AdminHomeScreen({
    super.key,
    required this.adminDelegate,
    this.layoutBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<AdminDashboardBloc>()
        ..add(
          LoadDashboard(
            organizationUID: _dashboardOrganizationUID(adminDelegate),
            companyUID: adminDelegate.companyUID,
          ),
        ),
      child: _AdminHomeBody(
        adminDelegate: adminDelegate,
        layoutBuilder: layoutBuilder,
      ),
    );
  }
}

/// Data handed to an [AdminHomeLayoutBuilder]; built by the same state that
/// owns the dashboard bloc and organisations loading.
class AdminHomeSectionsData {
  final Delegate delegate;
  final List<String> organizations;
  final bool isCompanySupervisor;
  final Future<void> Function() onRefresh;

  const AdminHomeSectionsData({
    required this.delegate,
    required this.organizations,
    required this.isCompanySupervisor,
    required this.onRefresh,
  });
}

typedef AdminHomeLayoutBuilder =
    Widget Function(BuildContext context, AdminHomeSectionsData data);

class _AdminHomeBody extends StatefulWidget {
  final Delegate adminDelegate;
  final AdminHomeLayoutBuilder? layoutBuilder;

  const _AdminHomeBody({required this.adminDelegate, this.layoutBuilder});

  @override
  State<_AdminHomeBody> createState() => _AdminHomeBodyState();
}

class _AdminHomeBodyState extends State<_AdminHomeBody>
    with WidgetsBindingObserver, PromoClockBinding, _AdminHomeHelpers {
  static final Map<String, List<String>> _orgsMemoryCache = {};
  List<String> _supervisorOrganizations = [];

  @override
  Delegate get adminDelegate => widget.adminDelegate;

  @override
  void initState() {
    super.initState();
    _loadCachedAndFreshOrganizations();
  }

  String get _cacheKey => widget.adminDelegate.companyUID.isNotEmpty
      ? widget.adminDelegate.companyUID
      : (widget.adminDelegate.companyName.isNotEmpty
            ? widget.adminDelegate.companyName
            : widget.adminDelegate.organizationUID);

  bool get _isArabic => sl<LocaleProvider>().isArabic;

  Future<void> _loadCachedAndFreshOrganizations({
    bool forceRefresh = false,
  }) async {
    final key = _cacheKey;
    if (key.isEmpty) return;
    final isArabic = _isArabic;

    // 1. In-memory cache first (0ms)
    if (!forceRefresh && _orgsMemoryCache.containsKey(key)) {
      if (mounted) {
        setState(() {
          _supervisorOrganizations = List.from(_orgsMemoryCache[key]!);
        });
      }
      return;
    }

    // 2. Persistent cache (SharedPreferences)
    if (!forceRefresh) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getStringList('supervisor_orgs_$key');
        if (cached != null && cached.isNotEmpty) {
          _orgsMemoryCache[key] = cached;
          if (mounted) {
            setState(() {
              _supervisorOrganizations = cached;
            });
          }
        }
      } catch (_) {}
    }

    // 3. Fallback to supervisor's own organization if empty
    if (_supervisorOrganizations.isEmpty &&
        widget.adminDelegate.organizationName.isNotEmpty) {
      final initialOrg = _normalizeOrgName(
        widget.adminDelegate.organizationName,
        isArabic,
      );
      if (initialOrg.isNotEmpty) {
        _supervisorOrganizations = [initialOrg];
      }
    }

    // 4. Background revalidation from Firestore & Delegate usecase
    _fetchFreshOrganizations(key, isArabic);
  }

  Future<void> _fetchFreshOrganizations(String key, bool isArabic) async {
    try {
      final Set<String> collected = {};

      // Add supervisor's own org
      if (widget.adminDelegate.organizationName.isNotEmpty) {
        final norm = _normalizeOrgName(
          widget.adminDelegate.organizationName,
          isArabic,
        );
        if (norm.isNotEmpty) collected.add(norm);
      }

      // Query delegates via GetCompanyDelegates
      if (widget.adminDelegate.companyUID.isNotEmpty) {
        try {
          final result = await sl<GetCompanyDelegates>()(
            GetCompanyDelegatesParams(
              organizationUID: _dashboardOrganizationUID(widget.adminDelegate),
              companyUID: widget.adminDelegate.companyUID,
            ),
          );
          result.fold((_) {}, (page) {
            for (final d in page.delegates) {
              if (d.organizationName.isNotEmpty) {
                final norm = _normalizeOrgName(d.organizationName, isArabic);
                if (norm.isNotEmpty) collected.add(norm);
              }
            }
          });
        } catch (_) {}
      }

      // Also query users collection by companyUID and companyName.
      // Org-admin cannot list users by company alone (rules require orgScoped).
      try {
        final List<Future<QuerySnapshot<Map<String, dynamic>>>> queries = [];
        if (widget.adminDelegate.role != UserRole.organizationAdmin &&
            widget.adminDelegate.companyUID.isNotEmpty) {
          queries.add(
            FirebaseFirestore.instance
                .collection('users')
                .where('companyUID', isEqualTo: widget.adminDelegate.companyUID)
                .get(),
          );
        }
        // TAS-73: no users-by-companyName list. A name is not a tenant and
        // the rules deny it; the companyUID list above covers the company.
        final snapshots = await Future.wait(queries);
        for (final snap in snapshots) {
          for (final doc in snap.docs) {
            final data = doc.data();
            final org = data['organizationName']?.toString().trim() ?? '';
            if (org.isNotEmpty) {
              final norm = _normalizeOrgName(org, isArabic);
              if (norm.isNotEmpty) collected.add(norm);
            }
          }
        }
      } catch (_) {}

      // If still only 1 org, check if company is registered in other organizations
      // Org-admin stays on their assigned organization only.
      if (widget.adminDelegate.role != UserRole.organizationAdmin &&
          widget.adminDelegate.companyUID.isNotEmpty) {
        try {
          final orgsSnap = await FirebaseFirestore.instance
              .collection('organizations')
              .get()
              .timeout(const Duration(seconds: 4));
          final futures = orgsSnap.docs.map((orgDoc) async {
            try {
              final cDoc = await FirebaseFirestore.instance
                  .collection('organizations')
                  .doc(orgDoc.id)
                  .collection('companies')
                  .doc(widget.adminDelegate.companyUID)
                  .get()
                  .timeout(const Duration(seconds: 3));
              if (cDoc.exists) {
                final orgName = orgDoc.data()['name']?.toString() ?? '';
                final norm = _normalizeOrgName(orgName, isArabic);
                if (norm.isNotEmpty) return norm;
              }
            } catch (_) {}
            return null;
          });
          final results = await Future.wait(futures);
          for (final norm in results) {
            if (norm != null && norm.isNotEmpty) collected.add(norm);
          }
        } catch (_) {}
      }

      final list = collected.toList();
      if (list.isNotEmpty && mounted) {
        _orgsMemoryCache[key] = list;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setStringList('supervisor_orgs_$key', list);
        } catch (_) {}
        setState(() {
          _supervisorOrganizations = list;
        });
      }
    } catch (_) {}
  }

  String _normalizeOrgName(String raw, bool isArabic) =>
      chainDisplayName(raw, isArabic: isArabic);

  Future<void> _refresh() async {
    AdminDashboardBloc.clearCache();
    _loadCachedAndFreshOrganizations(forceRefresh: true);
    context.read<AdminDashboardBloc>().add(
      LoadDashboard(
        organizationUID: _dashboardOrganizationUID(adminDelegate),
        companyUID: adminDelegate.companyUID,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layoutBuilder = widget.layoutBuilder;
    if (layoutBuilder != null) {
      return layoutBuilder(
        context,
        AdminHomeSectionsData(
          delegate: adminDelegate,
          organizations: _supervisorOrganizations,
          isCompanySupervisor: _isCompanySupervisor,
          onRefresh: _refresh,
        ),
      );
    }

    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    // TAS-600: same page skeleton as the delegate and marketing homes: one
    // hero, section titles, kit cards, kit refresh.
    return PullToRefresh(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.lg,
          TashilSpacing.md,
          TashilSpacing.lg,
          TashilSpacing.xxl,
        ),
        children: [
          AdminHomeHeroCard(
            adminDelegate: adminDelegate,
            organizations: _supervisorOrganizations,
          ),
          const SizedBox(height: TashilSpacing.lg),
          AdminHomeTodayOverview(adminDelegate: adminDelegate),
          AdminHomeQuickActions(adminDelegate: adminDelegate),
          if (_isCompanySupervisor) ...[
            const SizedBox(height: TashilSpacing.lg),
            AdminHomeSectionTitle(
              isArabic
                  ? 'مناديبك في كل السلاسل'
                  : 'Your delegates in every chain',
            ),
            AdminHomePromoCard(adminDelegate: adminDelegate),
          ],
          const SizedBox(height: TashilSpacing.lg),
          AdminHomeDutiesGuide(
            adminDelegate: adminDelegate,
            foreground: Theme.of(context).colorScheme.onSurface,
          ),
        ],
      ),
    );
  }
}

/// Shared, side-effect-free helpers used by the home section widgets.
///
/// TAS-600 (TAS-599): the home follows the kit like the delegate and the
/// marketing homes (TAS-387, TAS-392): one `primary` hero, section titles,
/// `Card.filled` cards with `primary` / `onPrimary` icons (TAS-384), read-only
/// values as icon + text labels, no hand-picked colours or sizes.
mixin _AdminHomeHelpers {
  Delegate get adminDelegate;

  bool get _isCompanySupervisor {
    final isOrgAdmin = adminDelegate.role == UserRole.organizationAdmin;
    final isSuperAdmin = adminDelegate.role == UserRole.superAdmin;
    final isMarketing = adminDelegate.role == UserRole.marketing;
    return !isOrgAdmin && !isSuperAdmin && !isMarketing;
  }

  void _showAttendanceDetailsSheet(BuildContext context, String initialFilter) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (modalContext) {
        return _AttendanceDetailsBottomSheet(
          adminDelegate: adminDelegate,
          initialFilter: initialFilter,
        );
      },
    );
  }

  /// TAS-254: company-level «طلب ضم سلسلة», like the HR web home.
  Future<void> _addCompanyChains(BuildContext context) async {
    final names = await HrAddChainsSheet.show(
      context,
      supervisor: adminDelegate,
    );
    if (!context.mounted || names == null || names.isEmpty) return;
    AppSnackBar.showSuccess(
      context,
      AppLocalizations.of(context)!.adminHomeChainsRequested(names.length),
    );
  }

  void _showHowItWorksDialog(BuildContext context, bool isArabic) {
    final theme = Theme.of(context);
    final steps = <(String, String)>[
      (
        isArabic ? 'إضافة سلاسل للشركة' : 'Add chains to the company',
        isArabic
            ? 'اطلب ضم السلاسل اللي شركتك شغالة فيها (مثل: زهران، جملة ماركت، كارفور). بعد الموافقة تظهر فروعها لكل مناديب الشركة.'
            : 'Request the chains your company works in (e.g. Zahran, Gomla, Carrefour). Once approved, every delegate of the company sees their branches.',
      ),
      (
        isArabic ? 'الضغط على زر إضافة مندوب' : 'Tap Add Delegate',
        isArabic
            ? 'أدخل بيانات المندوب وصوره فقط، من غير اختيار سلاسل.'
            : 'Enter the delegate details and photos only; no chain to pick.',
      ),
      (
        isArabic
            ? 'اعتماد الإدارة والربط التلقائي'
            : 'Approval and automatic linking',
        isArabic
            ? 'بعد اعتماد الإدارة يتربط المندوب تلقائياً بكل سلاسل الشركة.'
            : 'Once approved, the delegate is linked to every chain of the company automatically.',
      ),
      (
        isArabic ? 'متابعة لحظية وموحدة' : 'Instant Real-time Tracking',
        isArabic
            ? 'بمجرد تسجيل حضور المندوب في الفرع، ستظهر بياناته وسجل حضوره وانصرافه فوراً في تقاريرك.'
            : 'Once the delegate checks in at the store, their attendance appears directly on your dashboard.',
      ),
    ];
    showTashilDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          icon: const Icon(Icons.hub_rounded),
          title: Text(
            isArabic
                ? 'كيفية ربط مناديبك بالسلاسل'
                : 'How Multi-Org Linking Works',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isArabic
                      ? 'خطوات بسيطة لمتابعة مناديبك في أي سلسلة تجارية:'
                      : 'Follow these steps to connect your delegates in other chains:',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: TashilSpacing.md),
                for (final (i, (title, desc)) in steps.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      child: Text(
                        Bidi.ltr('${i + 1}'),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onPrimary,
                        ),
                      ),
                    ),
                    title: Text(title, style: theme.textTheme.titleSmall),
                    subtitle: Text(
                      desc,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(isArabic ? 'إغلاق' : 'Close'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogCtx);
                openAdminHomeAddDelegate(context, adminDelegate);
              },
              child: Text(isArabic ? 'ابدأ الإضافة الآن' : 'Start Adding Now'),
            ),
          ],
        );
      },
    );
  }

  String _formatDate(BuildContext context) {
    final now = DateTime.now();
    final locale = Localizations.localeOf(context).languageCode;
    final months = locale == 'ar'
        ? [
            'يناير',
            'فبراير',
            'مارس',
            'أبريل',
            'مايو',
            'يونيو',
            'يوليو',
            'أغسطس',
            'سبتمبر',
            'أكتوبر',
            'نوفمبر',
            'ديسمبر',
          ]
        : [
            'January',
            'February',
            'March',
            'April',
            'May',
            'June',
            'July',
            'August',
            'September',
            'October',
            'November',
            'December',
          ];
    final days = locale == 'ar'
        ? [
            'الأحد',
            'الإثنين',
            'الثلاثاء',
            'الأربعاء',
            'الخميس',
            'الجمعة',
            'السبت',
          ]
        : [
            'Sunday',
            'Monday',
            'Tuesday',
            'Wednesday',
            'Thursday',
            'Friday',
            'Saturday',
          ];

    final dayName = days[now.weekday % 7];
    return '$dayName، ${Bidi.ltr('${now.day}')} ${months[now.month - 1]} ${Bidi.ltr('${now.year}')}';
  }
}

/// Section title on the home (`titleMedium`, bold), like the delegate and the
/// marketing homes.
class AdminHomeSectionTitle extends StatelessWidget {
  const AdminHomeSectionTitle(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: TashilSpacing.xs,
        bottom: TashilSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// Icon in a rounded square on a surface card: `primary` + `onPrimary`
/// (TAS-384), the same on every card of the home.
class AdminHomePrimaryIcon extends StatelessWidget {
  const AdminHomePrimaryIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: colorScheme.primary,
        borderRadius: BorderRadius.circular(TashilRadius.medium),
      ),
      child: Icon(icon, size: 22, color: colorScheme.onPrimary),
    );
  }
}

/// A read-only value as an icon + text label (not a chip, TAS-384).
class AdminHomeInfoLabel extends StatelessWidget {
  const AdminHomeInfoLabel({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: TashilSpacing.xs),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// Hero / welcome card: `primary` in light, `primaryContainer` in dark, the
/// greeting on one line, then the role, the company and (on mobile) the
/// chains of the supervisor's delegates as icon + text labels.
class AdminHomeHeroCard extends StatelessWidget with _AdminHomeHelpers {
  @override
  final Delegate adminDelegate;
  final List<String> organizations;

  /// When false (desktop grid), the chains are a separate card.
  final bool embedSections;

  const AdminHomeHeroCard({
    super.key,
    required this.adminDelegate,
    required this.organizations,
    this.embedSections = true,
  });

  /// Text and icon colour on the hero (its own `on` role).
  static Color foregroundOf(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.dark
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onPrimary;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final isDark = theme.brightness == Brightness.dark;
    final on = foregroundOf(context);

    final displayName = adminDelegate.fullName.isNotEmpty
        ? adminDelegate.fullName
        : 'مشرف الشركة';
    final companyName = adminDelegate.companyName.isNotEmpty
        ? adminDelegate.companyName
        : (adminDelegate.organizationName.isNotEmpty
              ? adminDelegate.organizationName
              : '');
    final isOrgAdmin = adminDelegate.role == UserRole.organizationAdmin;
    final isSuperAdmin = adminDelegate.role == UserRole.superAdmin;
    final isMarketing = adminDelegate.role == UserRole.marketing;

    String roleBadge = AppLocalizations.of(context)!.roleCompanyAdmin2;
    IconData roleIcon = Icons.supervised_user_circle_rounded;
    if (isOrgAdmin) {
      roleBadge = isArabic ? 'المدير العام للمؤسسة' : 'General Manager';
      roleIcon = Icons.admin_panel_settings_rounded;
    } else if (isSuperAdmin) {
      roleBadge = isArabic ? 'المشرف العام' : 'Super Admin';
      roleIcon = Icons.security_rounded;
    } else if (isMarketing) {
      roleBadge = isArabic ? 'إدارة التسويق' : 'Marketing Admin';
      roleIcon = Icons.campaign_rounded;
    }

    String? photoUrl =
        adminDelegate.personalPhotoUrl ??
        (adminDelegate.documents
            .where(
              (d) =>
                  d.documentKey == DocumentKey.personalPhoto &&
                  d.displayUrl.isNotEmpty,
            )
            .firstOrNull
            ?.displayUrl);
    if (photoUrl == null) {
      try {
        photoUrl = FirebaseAuth.instance.currentUser?.photoURL;
      } catch (_) {}
    }

    final showChains =
        embedSections && _isCompanySupervisor && organizations.isNotEmpty;

    return Container(
      key: const Key('admin_home_hero'),
      width: double.infinity,
      padding: const EdgeInsets.all(TashilSpacing.xl),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.primaryContainer : colorScheme.primary,
        borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(
                imageUrl: photoUrl,
                fallbackText: adminDelegate.firstName,
                radius: 26,
                backgroundColor: isDark
                    ? colorScheme.primary
                    : colorScheme.primaryContainer,
                foregroundColor: isDark
                    ? colorScheme.onPrimary
                    : colorScheme.onPrimaryContainer,
                fallbackIcon: isOrgAdmin || isSuperAdmin
                    ? Icons.shield_rounded
                    : Icons.person_pin_rounded,
              ),
              const SizedBox(width: TashilSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isArabic
                          ? 'أهلاً بك، $displayName'
                          : 'Welcome, $displayName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: on,
                      ),
                    ),
                    const SizedBox(height: TashilSpacing.sm),
                    Wrap(
                      spacing: TashilSpacing.lg,
                      runSpacing: TashilSpacing.xs,
                      children: [
                        AdminHomeInfoLabel(
                          icon: roleIcon,
                          text: roleBadge,
                          color: on,
                        ),
                        if (companyName.isNotEmpty)
                          AdminHomeInfoLabel(
                            icon: Icons.business_rounded,
                            text: companyName,
                            color: on,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showChains) ...[
            const SizedBox(height: TashilSpacing.md),
            Divider(color: on.withValues(alpha: 0.24), height: 1),
            const SizedBox(height: TashilSpacing.md),
            AdminHomeChainChips(
              organizations: organizations,
              foreground: on,
              adminDelegate: adminDelegate,
            ),
          ],
        ],
      ),
    );
  }
}

/// The chains the supervisor's delegates belong to, as icon + text labels
/// (read-only values are not chips, TAS-384).
class AdminHomeChainChips extends StatelessWidget with _AdminHomeHelpers {
  final List<String> organizations;
  final Color foreground;

  /// Kept for the desktop grid; both layouts flow in a [Wrap].
  final bool wrap;

  @override
  final Delegate adminDelegate;

  const AdminHomeChainChips({
    super.key,
    required this.organizations,
    required this.foreground,
    required this.adminDelegate,
    this.wrap = false,
  });

  @override
  Widget build(BuildContext context) {
    // TAS-888: [organizations] may hold names formatted in the language of
    // the first load (memory / SharedPreferences cache). A known chain is
    // read in either language, so it is localized again here with the
    // current language (same strings as the sheet, TAS-865); a name that now
    // reads the same is shown once.
    final l10n = AppLocalizations.of(context);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final names = <String>{
      for (final org in organizations)
        l10n != null
            ? localizeChainName(org, l10n)
            : chainDisplayName(org, isArabic: isArabic),
    }..remove('');
    return Wrap(
      key: const Key('admin_home_chains'),
      spacing: TashilSpacing.lg,
      runSpacing: TashilSpacing.sm,
      children: [
        for (final name in names)
          AdminHomeInfoLabel(
            icon: Icons.storefront_rounded,
            text: name,
            color: foreground,
          ),
      ],
    );
  }
}

/// One «دليل المهام والمسؤوليات» entry.
class AdminHomeDuty {
  final IconData icon;
  final String title;
  final String desc;

  const AdminHomeDuty({
    required this.icon,
    required this.title,
    required this.desc,
  });
}

/// Duty texts for [delegate]'s role (organization admin or company staff).
List<AdminHomeDuty> adminHomeDuties(
  Delegate delegate, {
  required bool isArabic,
}) {
  if (delegate.role == UserRole.organizationAdmin) {
    return [
      AdminHomeDuty(
        icon: Icons.corporate_fare_rounded,
        title: isArabic
            ? '1. الإشراف العام على العمليات والفروع:'
            : '1. Overall Operations & Branch Oversight:',
        desc: isArabic
            ? 'متابعة تقارير الفروع وسير العمل اليومي للمناديب والشركات على مستوى المؤسسة بالكامل.'
            : 'Monitor branch performance and delegate attendance across all operating companies.',
      ),
      AdminHomeDuty(
        icon: Icons.gavel_rounded,
        title: isArabic
            ? '2. الاعتماد النهائي للمخالفات والغرامات:'
            : '2. Final Approval on Significant Penalties:',
        desc: isArabic
            ? 'مراجعة واعتماد الغرامات والمخالفات الميدانية الكبرى المحالة من إدارة التسويق (> 1000 ج.م).'
            : 'Review and grant final authorization on large penalties escalated by marketing (> 1000 EGP).',
      ),
      AdminHomeDuty(
        icon: Icons.analytics_rounded,
        title: isArabic
            ? '3. متابعة تقارير الحضور والإنجاز:'
            : '3. Performance & Attendance Analytics:',
        desc: isArabic
            ? 'تحليل مؤشرات الأداء ونسب حضور المناديب والتقارير الشهرية المصورة على مستوى الفروع.'
            : 'Analyze key performance metrics, check-in compliance, and monthly photo reports.',
      ),
    ];
  }
  return [
    AdminHomeDuty(
      icon: Icons.groups_rounded,
      title: isArabic
          ? '1. متابعة حضور وانضباط مناديب الشركة:'
          : '1. Delegate Attendance & Compliance Tracking:',
      desc: isArabic
          ? 'الإشراف اليومي على تسجيل حضور وغياب مناديب شركتكم بالفرع ومتابعة نسب التواجد والالتزام بمواعيد العمل.'
          : 'Daily oversight of vendor delegates check-ins, attendance rates, and adherence to working hours.',
    ),
    AdminHomeDuty(
      icon: Icons.camera_enhance_rounded,
      title: isArabic
          ? '2. إدارة وتفعيل أذونات التصوير:'
          : '2. Manage & Activate Photo Permissions:',
      desc: isArabic
          ? 'تقديم طلبات إذن التصوير، وتفعيل أو تعطيل الأذونات لمناديب الشركة، ومتابعة رفع التقارير الشهرية المصورة.'
          : 'Request, activate, or disable photo permits for delegates, and inspect monthly uploaded photo reports.',
    ),
    AdminHomeDuty(
      icon: Icons.gavel_rounded,
      title: isArabic
          ? '3. متابعة وضبط المخالفات والغرامات:'
          : '3. Track Penalties & Rule Enforcement:',
      desc: isArabic
          ? 'مراجعة المخالفات والغرامات المسجلة على مناديب الشركة، والتحقق من تفاصيلها لتلافي الخصومات وضمان الالتزام.'
          : 'Review penalties recorded on vendor delegates, verify incident details, and prevent fine deductions.',
    ),
    AdminHomeDuty(
      icon: Icons.assignment_turned_in_rounded,
      title: isArabic
          ? '4. توجيه وتكليف مهام العمل:'
          : '4. Assign & Supervise Field Tasks:',
      desc: isArabic
          ? 'توزيع المهام الميدانية والتعليمات الترويجية على المناديب ومتابعة نسب الإنجاز عبر تبويب المهام.'
          : 'Distribute field assignments to company delegates and monitor task completion status in real time.',
    ),
  ];
}

/// «دليل المهام والمسؤوليات». On mobile ([columns] 1) a `Card.filled`
/// expansion tile, collapsed by default so the day's numbers come first
/// (TAS-392). On the desktop grid (2 columns) the duties are listed open.
class AdminHomeDutiesGuide extends StatelessWidget with _AdminHomeHelpers {
  @override
  final Delegate adminDelegate;

  /// Title colour on the desktop card.
  final Color foreground;

  /// Background of each duty tile on the desktop card.
  final Color? tileColor;

  /// 1 (mobile) or 2 (desktop) columns of duty tiles.
  final int columns;

  const AdminHomeDutiesGuide({
    super.key,
    required this.adminDelegate,
    required this.foreground,
    this.tileColor,
    this.columns = 1,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final isOrgAdmin = adminDelegate.role == UserRole.organizationAdmin;
    final duties = adminHomeDuties(adminDelegate, isArabic: isArabic);
    // TAS-433: no emoji in labels; text from l10n.
    final title = isOrgAdmin
        ? l10n.dutiesGuideOrgAdmin
        : l10n.dutiesGuideCompanySupervisor;

    Widget tile(AdminHomeDuty d) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(d.icon, color: colorScheme.primary),
      title: Text(
        d.title,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        d.desc,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );

    if (columns <= 1) {
      return Card.filled(
        key: const Key('admin_home_duties'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const AdminHomePrimaryIcon(Icons.checklist_rounded),
          title: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            isArabic
                ? '${Bidi.ltr('${duties.length}')} مهام أساسية'
                : '${duties.length} main duties',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          childrenPadding: const EdgeInsetsDirectional.fromSTEB(
            TashilSpacing.lg,
            0,
            TashilSpacing.lg,
            TashilSpacing.md,
          ),
          children: [for (final d in duties) tile(d)],
        ),
      );
    }

    return Column(
      key: const Key('admin_home_duties'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
        const SizedBox(height: TashilSpacing.sm),
        LayoutBuilder(
          builder: (context, c) {
            const gap = TashilSpacing.md;
            final w = (c.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: TashilSpacing.sm,
              children: [
                for (final d in duties)
                  SizedBox(
                    width: w,
                    child: Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: TashilSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: tileColor,
                        borderRadius: BorderRadius.circular(
                          TashilRadius.medium,
                        ),
                      ),
                      child: tile(d),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// TAS-900: the chains the promo card lists, in display order.
const adminHomePromoChains = <ChainKey>[
  ChainKey.zahran,
  ChainKey.gomla,
  ChainKey.carrefour,
  ChainKey.beitElGomla,
];

/// Promo card «متابعة مناديبك في كافة السلاسل…» with «إضافة مندوب».
class AdminHomePromoCard extends StatelessWidget with _AdminHomeHelpers {
  @override
  final Delegate adminDelegate;

  const AdminHomePromoCard({super.key, required this.adminDelegate});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    // TAS-900: the chain names follow the app language, in the order the
    // card always showed (not ChainKey.values, whose order differs).
    final l10n = AppLocalizations.of(context)!;
    final supported = <String>[
      for (final key in adminHomePromoChains) localizeChainKey(key, '', l10n),
    ];

    return Card.filled(
      key: const Key('admin_home_promo'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CompanyExclusiveCardIntro(
              isFreePromotion: SubscriptionCycleHelper.isFreePromotionActive(
                null,
                adminDelegate.companyUID,
              ),
            ),
            Text(
              isArabic
                  ? 'السلاسل والمنظمات المتاحة للربط'
                  : 'Supported Chains & Organizations',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: TashilSpacing.sm),
            Wrap(
              spacing: TashilSpacing.lg,
              runSpacing: TashilSpacing.sm,
              children: [
                for (final name in supported)
                  AdminHomeInfoLabel(
                    icon: Icons.storefront_rounded,
                    text: name,
                    color: colorScheme.onSurface,
                  ),
                AdminHomeInfoLabel(
                  icon: Icons.schedule_rounded,
                  text: isArabic ? 'سلاسل أخرى قريباً' : 'More chains soon',
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: TashilSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('admin_home_add_delegate'),
                    onPressed: () =>
                        openAdminHomeAddDelegate(context, adminDelegate),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: Text(isArabic ? 'إضافة مندوب' : 'Add Delegate'),
                  ),
                ),
                const SizedBox(width: TashilSpacing.sm),
                OutlinedButton.icon(
                  onPressed: () => _showHowItWorksDialog(context, isArabic),
                  icon: const Icon(Icons.info_outline_rounded),
                  label: Text(isArabic ? 'كيفية الربط' : 'Guide'),
                ),
              ],
            ),
            const SizedBox(height: TashilSpacing.sm),
            // TAS-254: chains are added to the company, same sheet as the HR web.
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const ValueKey('admin_home_add_company_chains'),
                onPressed: () => _addCompanyChains(context),
                icon: const Icon(Icons.add_business_rounded),
                label: Text(
                  isArabic ? 'إضافة سلاسل للشركة' : 'Add chains to the company',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The promo card's «إضافة مندوب» action.
///
/// Inside the web HR shell it opens as an inner page with a
/// breadcrumb (TAS-140). Elsewhere (mobile, narrow web) it is a normal
/// full-screen push, as before.
///
/// TAS-1189: «فتح الله ماركت» / «الشركات العامة» comes first.
/// [debugChainsLoader] is for tests only (fake chains, no Firestore).
void openAdminHomeAddDelegate(
  BuildContext context,
  Delegate supervisor, {
  @visibleForTesting AddDelegateChainsLoader? debugChainsLoader,
}) {
  openAddDelegateChoice(
    context,
    supervisor,
    debugChainsLoader: debugChainsLoader,
  );
}

/// The promo card's «كيفية الربط» dialog.
void showAdminHomeLinkingGuide(BuildContext context, Delegate supervisor) {
  final isArabic = Localizations.localeOf(context).languageCode == 'ar';
  _AdminHomeActions(supervisor)._showHowItWorksDialog(context, isArabic);
}

class _AdminHomeActions with _AdminHomeHelpers {
  _AdminHomeActions(this.adminDelegate);

  @override
  final Delegate adminDelegate;
}

/// «ملخص اليوم»: today's attendance of the company's delegates in one
/// `Card.filled` (like the marketing «المرور اليومي» card): a header with the
/// share present, a progress bar and the label-over-value facts. Each fact
/// opens the attendance sheet on its filter.
class AdminHomeTodayOverview extends StatelessWidget with _AdminHomeHelpers {
  @override
  final Delegate adminDelegate;

  const AdminHomeTodayOverview({super.key, required this.adminDelegate});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    Widget fact({
      required Key key,
      required String label,
      required String value,
      required bool muted,
      VoidCallback? onTap,
    }) => Expanded(
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(TashilRadius.medium),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: TashilSpacing.xs),
          child: Column(
            children: [
              Text(
                Bidi.ltr(value),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: muted
                      ? colorScheme.onSurfaceVariant
                      : colorScheme.onSurface,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      key: const Key('admin_home_today'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AdminHomeSectionTitle(
          l10n.todayOverview,
          subtitle: _formatDate(context),
        ),
        BlocBuilder<AdminDashboardBloc, AdminDashboardState>(
          builder: (context, state) {
            if (state is AdminDashboardError) {
              return Card.filled(
                margin: EdgeInsets.zero,
                child: EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: isArabic
                      ? 'ماقدرناش نحمّل ملخص اليوم'
                      : 'Could not load today',
                  message: state.message,
                  action: FilledButton.tonalIcon(
                    onPressed: () {
                      AdminDashboardBloc.clearCache();
                      context.read<AdminDashboardBloc>().add(
                        LoadDashboard(
                          organizationUID: _dashboardOrganizationUID(
                            adminDelegate,
                          ),
                          companyUID: adminDelegate.companyUID,
                        ),
                      );
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(l10n.retry),
                  ),
                ),
              );
            }

            final loaded = state is AdminDashboardLoaded ? state : null;
            final summary = loaded?.summary;
            final total = summary?.totalDelegates ?? 0;
            final present = summary?.checkedInToday ?? 0;
            final absent = summary?.absentToday ?? 0;
            final onLeave = summary?.onLeaveToday ?? 0;
            final percent = total > 0 ? (present / total).clamp(0.0, 1.0) : 0.0;
            final percentInt = (percent * 100).round();
            final canSeeCompaniesCount =
                adminDelegate.role == UserRole.superAdmin ||
                adminDelegate.role == UserRole.marketing;

            return Card.filled(
              key: const Key('admin_home_today_card'),
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(TashilSpacing.lg),
                child: SkeletonSwitcher(
                  loading: loaded == null,
                  skeleton: const Column(
                    children: [
                      Skeleton(height: 40),
                      SizedBox(height: TashilSpacing.md),
                      Row(
                        children: [
                          Expanded(child: Skeleton(height: 36)),
                          SizedBox(width: TashilSpacing.md),
                          Expanded(child: Skeleton(height: 36)),
                          SizedBox(width: TashilSpacing.md),
                          Expanded(child: Skeleton(height: 36)),
                        ],
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const AdminHomePrimaryIcon(Icons.groups_rounded),
                          const SizedBox(width: TashilSpacing.md),
                          Expanded(
                            child: Text(
                              isArabic
                                  ? 'حضور المناديب النهارده'
                                  : 'Delegates today',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            Bidi.ltr('$percentInt%'),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: percentInt == 0
                                  ? colorScheme.onSurfaceVariant
                                  : colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: TashilSpacing.md),
                      LinearProgressIndicator(value: percent),
                      const SizedBox(height: TashilSpacing.md),
                      Row(
                        children: [
                          if (canSeeCompaniesCount)
                            fact(
                              key: const Key('admin_home_fact_companies'),
                              label: l10n.companiesCount,
                              value: '${summary?.totalCompanies ?? 0}',
                              muted: (summary?.totalCompanies ?? 0) == 0,
                            ),
                          fact(
                            key: const Key('admin_home_fact_total'),
                            label: l10n.totalDelegates,
                            value: '$total',
                            muted: total == 0,
                            onTap: () =>
                                _showAttendanceDetailsSheet(context, 'all'),
                          ),
                          if (!canSeeCompaniesCount) ...[
                            fact(
                              key: const Key('admin_home_fact_present'),
                              label: l10n.checkedInToday,
                              value: '$present',
                              muted: present == 0,
                              onTap: () => _showAttendanceDetailsSheet(
                                context,
                                'checked_in',
                              ),
                            ),
                            fact(
                              key: const Key('admin_home_fact_absent'),
                              label: l10n.absentToday,
                              value: '$absent',
                              // Absence is a value, not an error (TAS-387).
                              muted: absent == 0,
                              onTap: () => _showAttendanceDetailsSheet(
                                context,
                                'absent',
                              ),
                            ),
                            // TAS-739: approved leave is not an absence.
                            if (onLeave > 0)
                              fact(
                                key: const Key('admin_home_fact_on_leave'),
                                label: l10n.onLeaveToday,
                                value: '$onLeave',
                                muted: false,
                                onTap: () =>
                                    _showAttendanceDetailsSheet(context, 'all'),
                              ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// «الوصول السريع»: one card style and one icon colour for every
/// destination (no per-card gold / tinted cards), two per row on phones.
class AdminHomeQuickActions extends StatelessWidget with _AdminHomeHelpers {
  @override
  final Delegate adminDelegate;

  const AdminHomeQuickActions({super.key, required this.adminDelegate});

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    // Scope of the pending subscription requests badge (unchanged).
    final String? pendingCompanyUID =
        (adminDelegate.role == UserRole.superAdmin ||
            adminDelegate.role == UserRole.technicalSupport ||
            adminDelegate.role == UserRole.organizationAdmin)
        ? null
        : (adminDelegate.companyUID.isNotEmpty
              ? adminDelegate.companyUID
              : null);
    final String? pendingOrganizationUID =
        adminDelegate.role == UserRole.organizationAdmin
        ? (adminDelegate.organizationUID.isNotEmpty
              ? adminDelegate.organizationUID
              : null)
        : null;
    final isStaff =
        adminDelegate.role == UserRole.admin ||
        adminDelegate.role == UserRole.organizationAdmin;
    final isOrgAdmin = adminDelegate.role == UserRole.organizationAdmin;

    if (!isStaff) {
      if (adminDelegate.role != UserRole.marketing &&
          adminDelegate.role != UserRole.superAdmin) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: TashilSpacing.lg),
          AdminHomeSectionTitle(isArabic ? 'الوصول السريع' : 'Quick access'),
          // TAS-600 review: the «إدارة الشركات» button had no action
          // (`onPressed: () {}`), so it is gone; company search stays.
          FilledButton.tonalIcon(
            key: const Key('admin_quick_company_search'),
            // TAS-979: the app is `MaterialApp.router`, so open the go_router
            // route; `Navigator.pushNamed` had no route table and never opened.
            onPressed: () => context.push('/admin/company-search'),
            icon: const Icon(Icons.search_rounded),
            label: Text(AppLocalizations.of(context)!.searchCompanies),
          ),
        ],
      );
    }

    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    final requestsBadge = KeyedStreamBuilder<List<DelegateSubscriptionRequest>>(
      // Subscribed once per scope, not on every build (TAS-90).
      streamKey: (
        'pending_subscription_requests',
        pendingCompanyUID,
        pendingOrganizationUID,
      ),
      create: () =>
          sl<DelegateSubscriptionRepository>().getSubscriptionRequestsStream(
            statusFilter: SubscriptionRequestStatus.pending,
            companyUID: pendingCompanyUID,
            organizationUID: pendingOrganizationUID,
            // TAS-260: the badge only counts, so read at most this many pending
            // documents.
            limit: pendingRequestsBadgeCap,
          ),
      builder: (context, snapshot) {
        // TAS-534 / TAS-1129: doc_reupload requests are not shown to scoped
        // staff, so the badge matches the list it opens.
        final count = (snapshot.data ?? const [])
            .where((r) => !r.isDocReuploadRequest)
            .length;
        return Badge(
          key: const Key('admin_home_requests_badge'),
          isLabelVisible: count > 0,
          label: Text(Bidi.ltr(pendingRequestsBadgeLabel(count))),
          child: const AdminHomePrimaryIcon(Icons.how_to_reg_rounded),
        );
      },
    );

    final items = <(Key, Widget, String, String, VoidCallback)>[
      (
        const Key('admin_quick_requests'),
        requestsBadge,
        isArabic ? 'طلبات المناديب' : 'Delegate requests',
        adminDelegate.role == UserRole.admin
            ? (isArabic ? 'متابعة الاعتماد' : 'Approval status')
            : (isArabic ? 'مراجعة واعتماد' : 'Review & approve'),
        // TAS-1129: the supervisor's own tab of «الطلبات».
        SupervisorRequestsScope.maybeOf(context)?.openSubscriptions ??
            () => push(
              DelegateSubscriptionRequestsPage(currentAdmin: adminDelegate),
            ),
      ),
      if (!isOrgAdmin)
        (
          const Key('admin_quick_camera'),
          const AdminHomePrimaryIcon(Icons.photo_camera_rounded),
          isArabic ? 'الكاميرا' : 'Field camera',
          isArabic ? 'صور العروض' : 'Display photos',
          () => push(
            BlocProvider(
              create: (_) => sl<PhotoPermissionBloc>(),
              child: DelegateCameraCaptureScreen(delegate: adminDelegate),
            ),
          ),
        ),
      // TAS-979: a chain admin reaches company search (TAS-557 delegate
      // counts) scoped to their own organization.
      if (isOrgAdmin)
        (
          const Key('admin_quick_company_search'),
          const AdminHomePrimaryIcon(Icons.search_rounded),
          AppLocalizations.of(context)!.searchCompanies,
          isArabic ? 'شركات السلسلة' : 'Chain companies',
          () => context.push(
            '/admin/company-search',
            extra: adminDelegate.organizationUID.isNotEmpty
                ? adminDelegate.organizationUID
                : null,
          ),
        ),
      (
        const Key('admin_quick_permissions'),
        const AdminHomePrimaryIcon(Icons.camera_alt_rounded),
        isArabic ? 'أذونات التصوير' : 'Photo permissions',
        isOrgAdmin
            ? (isArabic ? 'للعلم فقط' : 'View only')
            : (isArabic ? 'طلب وتفعيل' : 'Request & activate'),
        () =>
            context.push('/photo-permissions/supervisor', extra: adminDelegate),
      ),
      (
        const Key('admin_quick_photo_reports'),
        const AdminHomePrimaryIcon(Icons.photo_library_rounded),
        isArabic ? 'تقارير الصور' : 'Photo reports',
        isArabic ? 'التقارير الشهرية' : 'Monthly reports',
        () => push(
          BlocProvider(
            create: (context) => sl<PhotoPermissionBloc>(),
            child: MonthlyPhotoReportScreen(
              delegate: adminDelegate,
              showAppBar: true,
            ),
          ),
        ),
      ),
      (
        const Key('admin_quick_penalties'),
        const AdminHomePrimaryIcon(Icons.gavel_rounded),
        isArabic ? 'المخالفات' : 'Penalties',
        isArabic ? 'سجل مناديب الشركة' : 'Company record',
        () => push(
          BlocProvider(
            create: (_) => sl<PenaltyBloc>(),
            child: CompanyPenaltiesSettingsPage(
              delegate: adminDelegate,
              showAppBar: true,
            ),
          ),
        ),
      ),
    ];

    return Column(
      key: const Key('admin_home_quick'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: TashilSpacing.lg),
        AdminHomeSectionTitle(isArabic ? 'الوصول السريع' : 'Quick access'),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 600 ? 3 : 2;
            final width =
                (constraints.maxWidth - TashilSpacing.sm * (columns - 1)) /
                columns;
            return Wrap(
              spacing: TashilSpacing.sm,
              runSpacing: TashilSpacing.sm,
              children: [
                for (final (i, (key, icon, title, subtitle, onTap))
                    in items.indexed)
                  SizedBox(
                    // An odd last card takes the whole row on phones.
                    width:
                        columns == 2 &&
                            items.length.isOdd &&
                            i == items.length - 1
                        ? constraints.maxWidth
                        : width,
                    child: _AdminHomeActionCard(
                      key: key,
                      icon: icon,
                      title: title,
                      subtitle: subtitle,
                      onTap: onTap,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AdminHomeActionCard extends StatelessWidget {
  const _AdminHomeActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(TashilSpacing.md),
          child: Row(
            children: [
              icon,
              const SizedBox(width: TashilSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Two lines so a title never gets cut at 360dp or
                    // with a large system font (TAS-600 review).
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// TAS-840: the attendance sheet with fixed rows and no Firestore fetch, so
/// widget tests can check its text in both languages.
@visibleForTesting
Widget debugAdminAttendanceSheet({
  required Delegate adminDelegate,
  required List<
    ({
      Delegate delegate,
      DateTime? checkInTime,
      DateTime? checkOutTime,
      String? branchName,
      bool isOnLeave,
    })
  >
  rows,
  Map<String, String> chains = const {},
  String initialFilter = 'all',
  // TAS-865: raw chain of a row by delegate uid (organization id and name as
  // stored, before any formatting).
  Map<String, ({String organizationId, String organizationName})> rowChains =
      const {},
}) {
  _AttendanceDetailsBottomSheetState
      ._sheetMemoryCache['${adminDelegate.companyUID}_${adminDelegate.organizationUID}'] = (
    data: [
      for (final r in rows)
        _DelegateAttendanceData(
          delegate: r.delegate,
          checkInTime: r.checkInTime,
          checkOutTime: r.checkOutTime,
          branchName: r.branchName,
          organizationId: rowChains[r.delegate.uid]?.organizationId,
          organizationName: rowChains[r.delegate.uid]?.organizationName,
          isOnLeave: r.isOnLeave,
        ),
    ],
    orgs: {'all': '', ...chains},
  );
  return _AttendanceDetailsBottomSheet(
    adminDelegate: adminDelegate,
    initialFilter: initialFilter,
    debugSkipFetch: true,
  );
}

class _AttendanceDetailsBottomSheet extends StatefulWidget {
  final Delegate adminDelegate;
  final String initialFilter;

  /// Tests only (see [debugAdminAttendanceSheet]).
  final bool debugSkipFetch;

  const _AttendanceDetailsBottomSheet({
    required this.adminDelegate,
    required this.initialFilter,
    this.debugSkipFetch = false,
  });

  @override
  State<_AttendanceDetailsBottomSheet> createState() =>
      _AttendanceDetailsBottomSheetState();
}

class _AttendanceDetailsBottomSheetState
    extends State<_AttendanceDetailsBottomSheet> {
  static final Map<
    String,
    ({List<_DelegateAttendanceData> data, Map<String, String> orgs})
  >
  _sheetMemoryCache = {};

  bool _isLoading = true;
  late String _filter;
  String _selectedOrgId = 'all';
  String _searchQuery = '';
  List<_DelegateAttendanceData> _allData = [];
  Map<String, String> _availableOrgs = {'all': ''};

  String get _sheetCacheKey =>
      '${widget.adminDelegate.companyUID}_${widget.adminDelegate.organizationUID}';

  @override
  void initState() {
    super.initState();
    BranchDisplayCache.instance.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
    // Default to 'checked_in' (الحاضرون اليوم) as requested
    _filter = (widget.initialFilter.isNotEmpty && widget.initialFilter != 'all')
        ? widget.initialFilter
        : 'checked_in';
    final cached = _sheetMemoryCache[_sheetCacheKey];
    if (cached != null) {
      _allData = cached.data;
      _availableOrgs = cached.orgs;
      if (_filter == 'checked_in' &&
          _allData.isNotEmpty &&
          _allData.every((i) => i.checkInTime == null)) {
        _filter = 'all';
      }
      _isLoading = false;
      if (!widget.debugSkipFetch) _fetchAttendanceData(silent: true);
    } else {
      _fetchAttendanceData();
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    if (widget.debugSkipFetch) return;
    _fetchAttendanceData(silent: _allData.isNotEmpty);
  }

  /// Set in [didChangeDependencies]; chain names follow the app language
  /// (TAS-865).
  AppLocalizations? _l10n;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _l10n = AppLocalizations.of(context);
  }

  /// Display name of a chain in the app language (TAS-865): the branch name
  /// prefix wins over the organization name, as before; unknown names stay
  /// as they are.
  String _formatChainName(String raw, {String? branchName}) {
    final key = chainKeyOfBranchPrefix(branchName) ?? _chainKey(raw);
    final l10n = _l10n;
    // No l10n in the tree (tests without delegates): Arabic, as before.
    if (l10n == null) return chainDisplayNameOfKey(key, raw, isArabic: true);
    return localizeChainKey(key, raw, l10n);
  }

  /// Two chain names point at the same chain: equal text, or the same known
  /// chain in any language. The sheet cache may hold names formatted in the
  /// previous language and delegate docs hold raw names (TAS-865).
  static bool _sameChainName(String a, String b) {
    final ca = a.trim();
    final cb = b.trim();
    if (ca.isEmpty || cb.isEmpty) return false;
    if (ca == cb) return true;
    final key = _chainKey(ca);
    return key != ChainKey.other && key == _chainKey(cb);
  }

  /// [chainKeyOf] memo: the chain menu counts compare names on every build.
  static final Map<String, ChainKey> _chainKeyMemo = {};
  static ChainKey _chainKey(String raw) =>
      _chainKeyMemo.putIfAbsent(raw, () => chainKeyOf(raw));

  String _cleanBranchName(String rawBranchName) {
    final trimmed = rawBranchName.trim();
    if (trimmed.isEmpty) return trimmed;
    final prefixRegex = RegExp(
      r'^(?:جملة\s*ماركت|جمله\s*ماركت|فتح\s*الله\s*ماركت|فتح\s*الله|زهران\s*ماركت|زهران|كارفور|بيت\s*الجملة|fathalla\s*market|fathallah\s*market|fathalla|gomla\s*market|jomla\s*market|zahran\s*market|carrefour)\s*[-–—:،/]\s*',
      caseSensitive: false,
    );
    final cleaned = trimmed.replaceFirst(prefixRegex, '').trim();
    return cleaned.isNotEmpty ? cleaned : trimmed;
  }

  Future<void> _fetchAttendanceData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    final firestore = FirebaseFirestore.instance;
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    // TAS-585: a session from last night that is still running counts
    // today, so yesterday's logs are read too and logsForDay picks today's.
    final readFrom = startOfDay.subtract(const Duration(days: 1));
    // Without the rule's start date, isRunning only accepts same-day
    // check-ins (same as the HR tab, TAS-576).
    try {
      await MissingCheckOutRule.ensureLoaded(firestore);
    } catch (_) {}

    // TAS-739: same leave set as the «Today's Overview» card.
    final onLeaveFuture = loadTodayOnLeaveDelegateIds(
      firestore,
      organizationUID: _dashboardOrganizationUID(widget.adminDelegate),
      companyUID: widget.adminDelegate.companyUID,
      now: now,
    );

    try {
      final List<DelegateModel> delegates = [];
      final Map<String, String> orgNamesById = {};
      final Map<String, String> discoveredOrgs = {'all': ''};

      // 1. Fetch delegates for the company across organizations resiliently
      // Org-admin: only the assigned organization (rules deny other chains).
      if (widget.adminDelegate.role == UserRole.organizationAdmin &&
          widget.adminDelegate.organizationUID.isNotEmpty &&
          widget.adminDelegate.companyUID.isNotEmpty) {
        final orgId = widget.adminDelegate.organizationUID;
        try {
          final orgDoc = await firestore
              .collection('organizations')
              .doc(orgId)
              .get();
          final rawName =
              (orgDoc.data()?['name'] ?? orgDoc.data()?['title'] ?? orgId)
                  .toString();
          final orgName = _formatChainName(rawName);
          orgNamesById[orgId] = orgName;
          discoveredOrgs[orgId] = orgName;
          final res = await firestore
              .collection('organizations')
              .doc(orgId)
              .collection('companies')
              .doc(widget.adminDelegate.companyUID)
              .collection('delegates')
              .getResilient(
                timeout: const Duration(seconds: 4),
                forceServer: false,
              );
          for (final doc in res.docs) {
            if (!delegateDocHasIdentity(doc.data())) {
              logSkippedGhostDelegate(doc.reference.path);
              continue;
            }
            try {
              final rawMap = Map<String, dynamic>.from(doc.data());
              if ((rawMap['organizationUID'] as String?)?.isEmpty ?? true) {
                rawMap['organizationUID'] = orgId;
              }
              if ((rawMap['organizationName'] as String?)?.isEmpty ?? true) {
                rawMap['organizationName'] = orgName;
              }
              delegates.add(
                DelegateModel.fromJson(
                  rawMap,
                  doc.id,
                ).copyWith(organizationName: orgName),
              );
            } catch (_) {}
          }
        } catch (_) {}
      } else if (widget.adminDelegate.companyUID.isNotEmpty) {
        final orgsSnap = await firestore
            .collection('organizations')
            .getResilient(
              timeout: const Duration(seconds: 4),
              forceServer: false,
            );
        for (final doc in orgsSnap.docs) {
          final data = doc.data();
          final rawName = (data['name'] ?? data['title'] ?? doc.id).toString();
          orgNamesById[doc.id] = _formatChainName(rawName);
        }

        final futures = orgsSnap.docs.map((orgDoc) async {
          try {
            return await firestore
                .collection('organizations')
                .doc(orgDoc.id)
                .collection('companies')
                .doc(widget.adminDelegate.companyUID)
                .collection('delegates')
                .getResilient(
                  timeout: const Duration(seconds: 4),
                  forceServer: false,
                );
          } catch (_) {
            return null;
          }
        });
        final results = await Future.wait(futures);

        final Map<String, DelegateModel> unique = {};
        final Map<String, Set<String>> delegateOrgs = {};
        for (var i = 0; i < results.length; i++) {
          final res = results[i];
          if (res == null) continue;
          final orgId = orgsSnap.docs[i].id;
          final orgName = orgNamesById[orgId] ?? _formatChainName(orgId);
          if (res.docs.isNotEmpty) {
            discoveredOrgs[orgId] = orgName;
          }
          for (final doc in res.docs) {
            if (!delegateDocHasIdentity(doc.data())) {
              logSkippedGhostDelegate(doc.reference.path);
              continue;
            }
            try {
              final rawMap = Map<String, dynamic>.from(doc.data());
              if ((rawMap['organizationUID'] as String?)?.isEmpty ?? true) {
                rawMap['organizationUID'] = orgId;
              }
              if ((rawMap['organizationName'] as String?)?.isEmpty ?? true) {
                rawMap['organizationName'] = orgName;
              }
              final model = DelegateModel.fromJson(rawMap, doc.id);
              final key = model.uid.isNotEmpty ? model.uid : doc.id;
              final shown = unique[key];
              final settled = shown == null
                  ? null
                  : settledCopyWins(current: shown, candidate: model);
              // TAS-1193: a chain still to approve neither hides the working
              // copy nor counts as the delegate's chain.
              if (settled == false) continue;
              if (settled == true) delegateOrgs.remove(key);
              final orgsSet = delegateOrgs.putIfAbsent(key, () => {});
              if (orgName.isNotEmpty) orgsSet.add(orgName);
              if (model.organizationName.isNotEmpty) {
                orgsSet.add(_formatChainName(model.organizationName));
              }
              for (final o in model.allOrganizationNames) {
                final formatted = _formatChainName(o);
                if (formatted.isNotEmpty) orgsSet.add(formatted);
              }
              unique[key] = model;
            } catch (_) {}
          }
        }
        for (final entry in unique.entries) {
          final orgsList = delegateOrgs[entry.key]?.toList() ?? [];
          delegates.add(
            entry.value.copyWith(
              organizationName: _formatChainName(entry.value.organizationName),
              allOrganizationNames: orgsList.isNotEmpty
                  ? orgsList
                  : entry.value.allOrganizationNames,
            ),
          );
        }
      } else if (isChainAdminWithoutCompany(widget.adminDelegate)) {
        // TAS-973: a chain admin with no company reads every company of the
        // chain, the same list the «إجمالي المناديب» count and the HR tab use.
        final orgId = widget.adminDelegate.organizationUID;
        var orgName = _formatChainName(widget.adminDelegate.organizationName);
        if (orgName.isEmpty) {
          try {
            final orgDoc = await firestore
                .collection('organizations')
                .doc(orgId)
                .get();
            orgName = _formatChainName(
              (orgDoc.data()?['name'] ?? orgDoc.data()?['title'] ?? orgId)
                  .toString(),
            );
          } catch (_) {
            orgName = _formatChainName(orgId);
          }
        }
        orgNamesById[orgId] = orgName;
        discoveredOrgs[orgId] = orgName;
        final result = await sl<GetCompanyDelegates>()(
          GetCompanyDelegatesParams(organizationUID: orgId, companyUID: ''),
        );
        result.fold((_) {}, (page) {
          // The data source builds DelegateModel; the entity type is wider.
          for (final d in page.delegates.whereType<DelegateModel>()) {
            delegates.add(
              d.copyWith(
                organizationUID: d.organizationUID.isEmpty
                    ? orgId
                    : d.organizationUID,
                organizationName: d.organizationName.isEmpty
                    ? orgName
                    : _formatChainName(d.organizationName),
              ),
            );
          }
        });
      } else if (!WebRuntimePolicy.skipEmptyCompanyDelegateDirectory(
        companyUID: widget.adminDelegate.companyUID,
      )) {
        final delegatesSnapshot = await firestore
            .collection('organizations')
            .doc(widget.adminDelegate.organizationUID)
            .collection('companies')
            .doc(widget.adminDelegate.companyUID)
            .collection('delegates')
            .getResilient(
              timeout: const Duration(seconds: 4),
              forceServer: false,
            );
        for (final doc in delegatesSnapshot.docs) {
          if (!delegateDocHasIdentity(doc.data())) {
            logSkippedGhostDelegate(doc.reference.path);
            continue;
          }
          try {
            final model = DelegateModel.fromJson(doc.data(), doc.id);
            delegates.add(
              model.copyWith(
                organizationName: _formatChainName(model.organizationName),
                allOrganizationNames: model.allOrganizationNames
                    .map(_formatChainName)
                    .where((s) => s.isNotEmpty)
                    .toSet()
                    .toList(),
              ),
            );
          } catch (_) {}
        }
        if (widget.adminDelegate.organizationUID.isNotEmpty) {
          final rawName = widget.adminDelegate.organizationName.isNotEmpty
              ? widget.adminDelegate.organizationName
              : widget.adminDelegate.organizationUID;
          final name = _formatChainName(rawName);
          discoveredOrgs[widget.adminDelegate.organizationUID] = name;
          orgNamesById[widget.adminDelegate.organizationUID] = name;
        }
      }

      // 2. Fetch today's attendance logs resiliently
      Query<Map<String, dynamic>> baseAttendanceQuery = firestore.collection(
        kAttendanceCollection,
      );
      if (widget.adminDelegate.role == UserRole.organizationAdmin &&
          widget.adminDelegate.organizationUID.isNotEmpty) {
        baseAttendanceQuery = baseAttendanceQuery.where(
          'organizationId',
          isEqualTo: widget.adminDelegate.organizationUID,
        );
        if (widget.adminDelegate.companyUID.isNotEmpty) {
          baseAttendanceQuery = baseAttendanceQuery.where(
            'companyId',
            isEqualTo: widget.adminDelegate.companyUID,
          );
        }
      } else if (widget.adminDelegate.companyUID.isNotEmpty) {
        baseAttendanceQuery = baseAttendanceQuery.where(
          'companyId',
          isEqualTo: widget.adminDelegate.companyUID,
        );
      } else if (widget.adminDelegate.organizationUID.isNotEmpty) {
        baseAttendanceQuery = baseAttendanceQuery.where(
          'organizationId',
          isEqualTo: widget.adminDelegate.organizationUID,
        );
      }

      QuerySnapshot<Map<String, dynamic>> attendanceSnapshot;
      try {
        attendanceSnapshot = await baseAttendanceQuery
            .where(
              'timestamp',
              isGreaterThanOrEqualTo: Timestamp.fromDate(readFrom),
            )
            .where('timestamp', isLessThan: Timestamp.fromDate(endOfDay))
            .getResilient(
              timeout: const Duration(seconds: 4),
              forceServer: false,
            );
      } catch (e, st) {
        // TAS-585: the range needs the (companyId|organizationId, timestamp)
        // index. Until it exists, read the scope and filter here (a limit
        // without orderBy would return an arbitrary slice without today's
        // logs), and report it so a missing index is seen.
        CrashlyticsService.recordError(
          e,
          st,
          reason: 'TAS-585 admin home attendance range query failed',
        ).ignore();
        attendanceSnapshot = await baseAttendanceQuery.getResilient(
          timeout: const Duration(seconds: 4),
          forceServer: false,
        );
      }

      // TAS-585: every log of the delegate with its doc id (TAS-574), then
      // today's logs with logsForDay, like the HR attendance tab.
      final Map<String, List<Map<String, dynamic>>> allLogsByDelegate = {};
      for (var doc in attendanceSnapshot.docs) {
        final data = doc.data();
        final delegateId = (data['delegateId'] ?? data['userId'] ?? '')
            .toString();
        if (delegateId.isNotEmpty) {
          allLogsByDelegate.putIfAbsent(delegateId, () => []).add({
            ...data,
            kAttendanceDocIdKey: doc.id,
          });
        }
      }
      final Map<String, List<Map<String, dynamic>>> logsByDelegate = {
        for (final e in allLogsByDelegate.entries)
          e.key: logsForDay(e.value, startOfDay, now),
      };

      final onLeaveIds = await onLeaveFuture;
      final List<_DelegateAttendanceData> list = [];
      for (var d in delegates) {
        final logs = List<Map<String, dynamic>>.from(
          logsByDelegate[d.uid] ?? [],
        );
        logs.sort((a, b) {
          final ta = a['timestamp'];
          final tb = b['timestamp'];
          final da = ta is Timestamp ? ta.toDate() : DateTime(1970);
          final db = tb is Timestamp ? tb.toDate() : DateTime(1970);
          return db.compareTo(da); // Newest first
        });

        DateTime? checkIn;
        DateTime? checkOut;
        String? branch;
        String? orgId;
        String? orgName;
        final List<
          ({String branchName, String chainName, String organizationId})
        >
        todayVisits = [];
        final Set<String> seenVisitKeys = {};
        final Set<String> mergedDelegateChains = {
          ...d.allOrganizationNames
              .map(_formatChainName)
              .where((s) => s.isNotEmpty),
          if (d.organizationName.isNotEmpty)
            _formatChainName(d.organizationName),
        };

        for (var log in logs) {
          final type = (log['type'] ?? '').toString();
          final ts = log['timestamp'];
          DateTime? logTime;
          if (ts is Timestamp) logTime = ts.toDate();

          if (type == 'check_in') {
            if (checkIn == null ||
                (logTime != null && logTime.isBefore(checkIn))) {
              checkIn = logTime;
            }
            final logBranch = (log['branchName'] ?? '').toString().trim();
            final logOrgId = (log['organizationId'] ?? '').toString().trim();
            final rawOrg =
                log['organizationName']?.toString() ??
                orgNamesById[logOrgId] ??
                (logOrgId.isNotEmpty ? logOrgId : d.organizationName);
            final logChainName = _formatChainName(
              rawOrg,
              branchName: logBranch,
            );

            if (logChainName.isNotEmpty) {
              mergedDelegateChains.add(logChainName);
              if (logOrgId.isNotEmpty) {
                discoveredOrgs.putIfAbsent(logOrgId, () => logChainName);
              }
            }

            if (branch == null && logBranch.isNotEmpty) {
              branch = logBranch;
              orgId = logOrgId.isNotEmpty ? logOrgId : d.organizationUID;
              orgName = logChainName;
            } else if (orgId == null && logOrgId.isNotEmpty) {
              orgId = logOrgId;
              orgName = logChainName;
            }

            if (logBranch.isNotEmpty || logChainName.isNotEmpty) {
              final cleanedB = _cleanBranchName(logBranch);
              final visitKey = '$logChainName|$cleanedB';
              if (seenVisitKeys.add(visitKey)) {
                todayVisits.add((
                  branchName: logBranch,
                  chainName: logChainName,
                  organizationId: logOrgId,
                ));
              }
            }
          } else if (type == 'check_out') {
            if (checkOut == null ||
                (logTime != null && logTime.isAfter(checkOut))) {
              checkOut = logTime;
            }
          }
        }

        // Fallbacks for organization metadata if not checked-in today
        orgId ??= d.organizationUID;
        orgName ??= _formatChainName(
          d.organizationName.isNotEmpty
              ? d.organizationName
              : (orgNamesById[d.organizationUID] ?? ''),
          branchName: branch,
        );

        final updatedDelegate = d.copyWith(
          organizationName: _formatChainName(d.organizationName),
          allOrganizationNames: mergedDelegateChains.toList(),
        );

        list.add(
          _DelegateAttendanceData(
            delegate: updatedDelegate,
            checkInTime: checkIn,
            checkOutTime: checkOut,
            branchName: branch,
            organizationId: orgId,
            organizationName: orgName,
            todayVisits: todayVisits,
            isOnLeave: checkIn == null && onLeaveIds.contains(d.uid),
          ),
        );
      }

      _sheetMemoryCache[_sheetCacheKey] = (data: list, orgs: discoveredOrgs);

      if (mounted) {
        setState(() {
          _allData = list;
          _availableOrgs = discoveredOrgs;
          if (_filter == 'checked_in' &&
              _allData.isNotEmpty &&
              _allData.every((i) => i.checkInTime == null)) {
            _filter = 'all';
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<_DelegateAttendanceData> get _filteredData {
    return _allData.where((item) {
      final matchesSearch =
          _searchQuery.isEmpty ||
          item.delegate.fullName.toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ) ||
          item.delegate.phoneNumber.contains(_searchQuery);

      if (!matchesSearch) return false;

      // Status filter
      if (_filter == 'checked_in') {
        if (item.checkInTime == null) return false;
      } else if (_filter == 'absent') {
        if (!item.isAbsent) return false;
      }

      // Organization chain filter
      if (_selectedOrgId != 'all') {
        final targetOrgName = _availableOrgs[_selectedOrgId] ?? '';
        final matchesCheckedInOrg =
            item.organizationId == _selectedOrgId ||
            _sameChainName(item.organizationName ?? '', targetOrgName) ||
            item.todayVisits.any(
              (v) =>
                  v.organizationId == _selectedOrgId ||
                  _sameChainName(v.chainName, targetOrgName),
            );
        final matchesAssignedOrg =
            item.delegate.organizationUID == _selectedOrgId ||
            item.delegate.allOrganizationNames.any(
              (n) => _sameChainName(n, targetOrgName),
            ) ||
            _sameChainName(item.delegate.organizationName, targetOrgName);

        if (!matchesCheckedInOrg && !matchesAssignedOrg) return false;
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final media = MediaQuery.of(context);

    final checkedInCount = _allData.where((i) => i.checkInTime != null).length;
    final absentCount = _allData.where((i) => i.isAbsent).length;
    final l10n = AppLocalizations.of(context)!;

    // TAS-625: colour, shape and drag handle come from the sheet theme.
    return Material(
      type: MaterialType.transparency,
      child: Container(
        height: media.size.height * 0.85,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          children: [
            // Sheet Title & Close
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // TAS-999: the title takes the room left by × and wraps on
                // 360dp (English / larger text overflowed by up to 180 px).
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.badge_rounded,
                        color: colorScheme.primary,
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          l10n.adminAttSheetTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Dual Dropdown Menu Bar (Attendance Status + Chain Filter)
            Row(
              children: [
                // 1. Attendance Status Dropdown (الحاضرون اليوم، الغائبون اليوم، إجمالي المناديب)
                Expanded(
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _filter != 'all'
                            ? colorScheme.primary
                            : colorScheme.outlineVariant.withValues(alpha: 0.6),
                        width: _filter != 'all' ? 1.4 : 1,
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _filter,
                        isExpanded: true,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                        ),
                        items: [
                          DropdownMenuItem<String>(
                            value: 'checked_in',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 16,
                                  color: TashilSemanticColors.of(
                                    context,
                                  ).success,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    l10n.adminAttSheetCheckedIn(checkedInCount),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: _filter == 'checked_in'
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: _filter == 'checked_in'
                                          ? colorScheme.primary
                                          : colorScheme.onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DropdownMenuItem<String>(
                            value: 'absent',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.cancel_rounded,
                                  size: 16,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    l10n.adminAttSheetAbsent(absentCount),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: _filter == 'absent'
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: _filter == 'absent'
                                          ? colorScheme.primary
                                          : colorScheme.onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DropdownMenuItem<String>(
                            value: 'all',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.people_alt_rounded,
                                  size: 16,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    l10n.adminAttSheetTotal(_allData.length),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: _filter == 'all'
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: _filter == 'all'
                                          ? colorScheme.primary
                                          : colorScheme.onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _filter = val);
                        },
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // 2. Organization Chain Dropdown
                Expanded(
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _selectedOrgId != 'all'
                            ? colorScheme.primary
                            : colorScheme.outlineVariant.withValues(alpha: 0.6),
                        width: _selectedOrgId != 'all' ? 1.4 : 1,
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _availableOrgs.containsKey(_selectedOrgId)
                            ? _selectedOrgId
                            : 'all',
                        isExpanded: true,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                        ),
                        items: _availableOrgs.entries.map((entry) {
                          final isAll = entry.key == 'all';
                          final count = isAll
                              ? _allData.length
                              : _allData.where((item) {
                                  final targetName = entry.value;
                                  return item.organizationId == entry.key ||
                                      _sameChainName(
                                        item.organizationName ?? '',
                                        targetName,
                                      ) ||
                                      item.todayVisits.any(
                                        (v) =>
                                            v.organizationId == entry.key ||
                                            _sameChainName(
                                              v.chainName,
                                              targetName,
                                            ),
                                      ) ||
                                      item.delegate.organizationUID ==
                                          entry.key ||
                                      item.delegate.allOrganizationNames.any(
                                        (n) => _sameChainName(n, targetName),
                                      ) ||
                                      _sameChainName(
                                        item.delegate.organizationName,
                                        targetName,
                                      );
                                }).length;

                          return DropdownMenuItem<String>(
                            value: entry.key,
                            child: Row(
                              children: [
                                Icon(
                                  isAll
                                      ? Icons.storefront_rounded
                                      : Icons.business_rounded,
                                  size: 16,
                                  color: isAll
                                      ? colorScheme.primary
                                      : (_selectedOrgId == entry.key
                                            ? colorScheme.primary
                                            : colorScheme.onSurfaceVariant),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${isAll ? l10n.hrAttAllChains : _formatChainName(entry.value)} ($count)',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: entry.key == _selectedOrgId
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: entry.key == _selectedOrgId
                                          ? colorScheme.primary
                                          : colorScheme.onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedOrgId = val);
                          }
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Search Bar
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: l10n.adminAttSheetSearchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colorScheme.outlineVariant),
                ),
                filled: true,
                fillColor: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.3,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Content List
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _filteredData.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.person_off_rounded,
                            size: 56,
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l10n.adminAttSheetEmpty,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _filteredData.length,
                      itemBuilder: (context, index) {
                        final item = _filteredData[index];
                        final isCheckedIn = item.checkInTime != null;
                        final timeFormat = DateFormat(
                          'hh:mm a',
                          Localizations.localeOf(context).toLanguageTag(),
                        );

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: isCheckedIn
                                  ? colorScheme.primary.withValues(alpha: 0.3)
                                  : colorScheme.outlineVariant.withValues(
                                      alpha: 0.5,
                                    ),
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => AttendanceScreen(
                                    delegate: item.delegate,
                                    viewOnly: true,
                                  ),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      AppAvatar(
                                        imageUrl:
                                            item.delegate.personalPhotoUrl,
                                        fallbackText:
                                            item.delegate.firstName.isNotEmpty
                                            ? item.delegate.firstName
                                            : item.delegate.fullName,
                                        radius: 20,
                                        backgroundColor: isCheckedIn
                                            ? colorScheme.primaryContainer
                                            : colorScheme
                                                  .surfaceContainerHighest,
                                        foregroundColor: isCheckedIn
                                            ? colorScheme.primary
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.delegate.fullName,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Row(
                                              children: [
                                                Text(
                                                  l10n.adminAttSheetPhone(
                                                    Bidi.ltr(
                                                      item.delegate.phoneNumber,
                                                    ),
                                                  ),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                                if (item.organizationName !=
                                                        null &&
                                                    item
                                                        .organizationName!
                                                        .isNotEmpty &&
                                                    !isCheckedIn) ...[
                                                  const SizedBox(width: 8),
                                                  Flexible(
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 6,
                                                            vertical: 1.5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: colorScheme
                                                            .secondaryContainer
                                                            .withValues(
                                                              alpha: 0.5,
                                                            ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              6,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        _formatChainName(
                                                          item.organizationName!,
                                                        ),
                                                        style: theme
                                                            .textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color: colorScheme
                                                                  .onSecondaryContainer,
                                                            ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isCheckedIn
                                              ? colorScheme.primaryContainer
                                              // Absence is a value, not an error (TAS-387).
                                              : colorScheme
                                                    .surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          isCheckedIn
                                              ? l10n.adminAttSheetPresent
                                              : item.isOnLeave
                                              ? l10n.onLeaveToday
                                              : l10n.hrAttAbsent,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color: isCheckedIn
                                                    ? colorScheme
                                                          .onPrimaryContainer
                                                    : colorScheme
                                                          .onSurfaceVariant,
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.arrow_forward_ios_rounded,
                                        size: 14,
                                        color: colorScheme.outline.withValues(
                                          alpha: 0.6,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (isCheckedIn) ...[
                                    const Divider(height: 20),
                                    // TAS-999: check-in and check-out wrap to two lines
                                    // when «من الأمس» makes them too wide (360dp).
                                    Wrap(
                                      spacing: 16,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Row(
                                          key: const ValueKey(
                                            'admin_att_sheet_in_row',
                                          ),
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.login_rounded,
                                              size: 16,
                                              color: colorScheme.primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                l10n.adminAttSheetCheckIn(
                                                  // TAS-585: a session from last night says «from yesterday».
                                                  sameDay(
                                                        item.checkInTime!,
                                                        DateTime.now(),
                                                      )
                                                      ? Bidi.ltr(
                                                          timeFormat.format(
                                                            item.checkInTime!,
                                                          ),
                                                        )
                                                      : l10n.hrAttFromYesterday(
                                                          Bidi.ltr(
                                                            timeFormat.format(
                                                              item.checkInTime!,
                                                            ),
                                                          ),
                                                        ),
                                                ),
                                                key: const ValueKey(
                                                  'admin_att_sheet_check_in',
                                                ),
                                                style: theme
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Row(
                                          key: const ValueKey(
                                            'admin_att_sheet_out_row',
                                          ),
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.logout_rounded,
                                              size: 16,
                                              color: item.checkOutTime != null
                                                  ? colorScheme.secondary
                                                  : colorScheme.outline,
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                item.checkOutTime != null
                                                    ? l10n.adminAttSheetCheckOut(
                                                        Bidi.ltr(
                                                          timeFormat.format(
                                                            item.checkOutTime!,
                                                          ),
                                                        ),
                                                      )
                                                    : l10n.adminAttSheetNoCheckOut,
                                                style: theme
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          item.checkOutTime !=
                                                              null
                                                          ? FontWeight.bold
                                                          : FontWeight.normal,
                                                      color:
                                                          item.checkOutTime !=
                                                              null
                                                          ? colorScheme
                                                                .onSurface
                                                          : colorScheme
                                                                .onSurfaceVariant,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    if (item.todayVisits.isNotEmpty)
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          for (
                                            int vIdx = 0;
                                            vIdx < item.todayVisits.length;
                                            vIdx++
                                          ) ...[
                                            if (vIdx > 0)
                                              const SizedBox(height: 6),
                                            Builder(
                                              builder: (ctx) {
                                                final visit =
                                                    item.todayVisits[vIdx];
                                                final displayChain =
                                                    _formatChainName(
                                                      visit.chainName,
                                                      branchName:
                                                          visit.branchName,
                                                    );
                                                final (
                                                  bg,
                                                  fg,
                                                  border,
                                                ) = getOrgBadgeColors(
                                                  ctx,
                                                  displayChain,
                                                );
                                                return Row(
                                                  children: [
                                                    if (displayChain
                                                        .isNotEmpty) ...[
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 8,
                                                              vertical: 3.5,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: bg,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                8,
                                                              ),
                                                          border: Border.all(
                                                            color: border,
                                                            width: 0.8,
                                                          ),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Icon(
                                                              Icons
                                                                  .storefront_rounded,
                                                              size: 13,
                                                              color: fg,
                                                            ),
                                                            const SizedBox(
                                                              width: 4,
                                                            ),
                                                            Text(
                                                              displayChain,
                                                              style: theme
                                                                  .textTheme
                                                                  .labelSmall
                                                                  ?.copyWith(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .bold,
                                                                    color: fg,
                                                                  ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                    ],
                                                    if (visit
                                                        .branchName
                                                        .isNotEmpty) ...[
                                                      Icon(
                                                        Icons
                                                            .location_on_rounded,
                                                        size: 16,
                                                        color:
                                                            colorScheme.primary,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Expanded(
                                                        child: BranchNameLabel(
                                                          branchName:
                                                              visit.branchName,
                                                          prefix: l10n
                                                              .adminAttSheetBranchPrefix,
                                                          transform:
                                                              _cleanBranchName,
                                                          style: theme
                                                              .textTheme
                                                              .bodySmall
                                                              ?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: colorScheme
                                                                    .onSurface,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                );
                                              },
                                            ),
                                          ],
                                        ],
                                      )
                                    else
                                      Row(
                                        children: [
                                          if (item.organizationName != null &&
                                              item
                                                  .organizationName!
                                                  .isNotEmpty) ...[
                                            Builder(
                                              builder: (ctx) {
                                                final displayChain =
                                                    _formatChainName(
                                                      item.organizationName!,
                                                      branchName:
                                                          item.branchName,
                                                    );
                                                final (
                                                  bg,
                                                  fg,
                                                  border,
                                                ) = getOrgBadgeColors(
                                                  ctx,
                                                  displayChain,
                                                );
                                                return Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3.5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: bg,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    border: Border.all(
                                                      color: border,
                                                      width: 0.8,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .storefront_rounded,
                                                        size: 13,
                                                        color: fg,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        displayChain,
                                                        style: theme
                                                            .textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
                                                              color: fg,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
                                            ),
                                            const SizedBox(width: 8),
                                          ],
                                          if (item.branchName != null &&
                                              item.branchName!.isNotEmpty) ...[
                                            Icon(
                                              Icons.location_on_rounded,
                                              size: 16,
                                              color: colorScheme.primary,
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: BranchNameLabel(
                                                branchName: item.branchName,
                                                prefix: l10n
                                                    .adminAttSheetBranchPrefix,
                                                transform: _cleanBranchName,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          colorScheme.onSurface,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                  ] else if (item
                                      .delegate
                                      .allOrganizationNames
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: item
                                          .delegate
                                          .allOrganizationNames
                                          .map((orgName) {
                                            final displayChain =
                                                _formatChainName(orgName);
                                            final (
                                              bg,
                                              fg,
                                              border,
                                            ) = getOrgBadgeColors(
                                              context,
                                              displayChain,
                                            );
                                            return Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: bg,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: border,
                                                  width: 0.5,
                                                ),
                                              ),
                                              child: Text(
                                                displayChain,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: fg,
                                                    ),
                                              ),
                                            );
                                          })
                                          .toList(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DelegateAttendanceData {
  final Delegate delegate;
  final DateTime? checkInTime;
  final DateTime? checkOutTime;
  final String? branchName;
  final String? organizationId;
  final String? organizationName;
  final List<({String branchName, String chainName, String organizationId})>?
  _todayVisits;

  List<({String branchName, String chainName, String organizationId})>
  get todayVisits => _todayVisits ?? const [];

  _DelegateAttendanceData({
    required this.delegate,
    this.checkInTime,
    this.checkOutTime,
    this.branchName,
    this.organizationId,
    this.organizationName,
    List<({String branchName, String chainName, String organizationId})>?
    todayVisits,
    this.isOnLeave = false,
  }) : _todayVisits = todayVisits;

  /// TAS-739: an approved full-day leave covers today and there is no
  /// check-in. Not counted or listed as absent.
  final bool isOnLeave;

  bool get isAbsent => checkInTime == null && !isOnLeave;
}
