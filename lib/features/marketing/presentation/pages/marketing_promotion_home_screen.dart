import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/core/services/firestore_resilience_helper.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/keyed_stream_builder.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/private_label/domain/entities/private_label_permissions.dart';
import 'package:delegate_app/features/private_label/data/datasources/private_label_permissions_remote_data_source.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/core/design/tokens.dart';

/// الشاشة الرئيسية الترحيبية لمسؤول تسويق العروض الترويجية (Marketing Promotion Home)
/// تعرض الترحيب بالاسم، ودليل المهام والمسؤوليات، ولوحة المؤشرات المفلترة بالأقسام المثبتة، والإرشادات التشغيلية
class MarketingPromotionHomeScreen extends StatefulWidget {
  final Delegate delegate;
  final Function(int tabIndex) onNavigateTab;
  final FirebaseFirestore? firestore;

  const MarketingPromotionHomeScreen({
    super.key,
    required this.delegate,
    required this.onNavigateTab,
    this.firestore,
  });

  @override
  State<MarketingPromotionHomeScreen> createState() =>
      _MarketingPromotionHomeScreenState();
}

class _MarketingPromotionHomeScreenState
    extends State<MarketingPromotionHomeScreen> {
  Set<String> _pinnedDepartments = {};
  int _cachedPendingCount = 0;
  int _cachedActiveCount = 0;
  StreamSubscription<PrivateLabelPermissions?>? _permissionsSubscription;
  PrivateLabelPermissions? _permissions;

  bool get _isSuperAdmin => widget.delegate.role == UserRole.superAdmin;
  bool get _canCapture => _isSuperAdmin || (_permissions?.canCapture ?? false);
  bool get _canViewReports =>
      _isSuperAdmin || (_permissions?.canViewReports ?? false);
  bool get _canReviewAudit =>
      _isSuperAdmin || (_permissions?.canReviewAudit ?? false);
  bool get _hasPrivateLabelAccess =>
      _isSuperAdmin || _canCapture || _canViewReports || _canReviewAudit;

  @override
  void initState() {
    super.initState();
    _loadPinnedDepartments();
    _listenToPermissions();
  }

  void _listenToPermissions() {
    _permissionsSubscription = sl<PrivateLabelPermissionsRemoteDataSource>()
        .streamUserPermissions(widget.delegate.uid)
        .listen((p) {
          if (mounted) {
            setState(() => _permissions = p);
            // TAS-683: true / false only, never a brand or company name.
            AnalyticsService.setPrivateLabel(_hasPrivateLabelAccess);
          }
        });
  }

  @override
  void dispose() {
    _permissionsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadPinnedDepartments() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'pinned_photo_departments_${widget.delegate.uid}';
      final list = prefs.getStringList(key);
      final orgId = widget.delegate.organizationUID;
      final cachedPending =
          prefs.getInt('photo_permissions_pending_count_$orgId') ?? 0;
      final cachedActive =
          prefs.getInt('photo_permissions_active_count_$orgId') ?? 0;
      if (mounted) {
        setState(() {
          _pinnedDepartments = list != null ? list.toSet() : {};
          _cachedPendingCount = cachedPending;
          _cachedActiveCount = cachedActive;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveCachedPulseCounts(int pending, int active) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final orgId = widget.delegate.organizationUID;
      await prefs.setInt('photo_permissions_pending_count_$orgId', pending);
      await prefs.setInt('photo_permissions_active_count_$orgId', active);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return RefreshIndicator(
      onRefresh: () async {
        await _loadPinnedDepartments();
        setState(() {});
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.lg,
          TashilSpacing.md,
          TashilSpacing.lg,
          TashilSpacing.xxl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. الكارت الترحيبي والتعريفي الرئيسي مع دليل المهام والمسؤوليات
            _buildWelcomeDutiesBanner(context),

            const SizedBox(height: TashilSpacing.lg),

            // 1.1 مدخل وصول سريع لتبويب العلامة الخاصة الموحد (Private Label)
            if (_hasPrivateLabelAccess) ...[
              _buildPrivateLabelShortcutCard(context),
              const SizedBox(height: TashilSpacing.lg),
            ],

            // 2. النبض اللحظي والمؤشرات (طلبات الانتظار والأذونات السارية)
            Row(
              children: [
                Icon(
                  Icons.analytics_rounded,
                  color: colorScheme.primary,
                  size: 22,
                ),
                const SizedBox(width: TashilSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.mpHomePulseTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                // TAS-937: the pinned chip shrinks (ellipsis) instead of
                // pushing the row past the edge on a narrow phone.
                if (_pinnedDepartments.isNotEmpty)
                  Flexible(
                    child: Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: TashilSpacing.sm,
                        vertical: TashilSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(TashilRadius.small),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.push_pin_rounded,
                            size: 12,
                            color: colorScheme.onTertiaryContainer,
                          ),
                          const SizedBox(width: TashilSpacing.xs),
                          Flexible(
                            child: Text(
                              l10n.marketingPinnedDepartments(
                                _pinnedDepartments.length,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: TashilSpacing.md),

            // 3. كروت الإحصائيات الحية (2 كارت فقط: طلبات بانتظار الاعتماد + أذونات نشطة وسارية مفلترة بالأقسام المثبتة)
            _buildLivePulseCards(context),

            const SizedBox(height: TashilSpacing.xl),

            // 4. دليل الإرشادات والتعليمات وسير العمل الميداني
            _buildWorkGuidanceCard(context),
          ],
        ),
      ),
    );
  }

  /// One card style for the whole screen (M3 surfaces): container role, the
  /// theme's medium/large radius, no alpha borders.
  ShapeBorder get _cardShape => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(TashilRadius.large),
  );

  /// بطاقة وصول سريعة وأنيقة لتبويب Private Label الموحد الجديد
  Widget _buildPrivateLabelShortcutCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: colorScheme.surfaceContainerLow,
      shape: _cardShape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            widget.onNavigateTab(3), // الانتقال لتبويب Private Label الموحد
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: TashilSpacing.lg,
            vertical: TashilSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsetsDirectional.all(TashilSpacing.sm),
                // TAS-384: an icon in a square on a card is primary / onPrimary.
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(TashilRadius.medium),
                ),
                child: Icon(
                  Icons.sell_rounded,
                  size: 20,
                  color: colorScheme.onPrimary,
                ),
              ),
              const SizedBox(width: TashilSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // TAS-937: the «Private Label» chip drops under the
                    // title when the line is too short (320dp, text x1.3);
                    // the title is never cut.
                    Wrap(
                      spacing: TashilSpacing.sm,
                      runSpacing: TashilSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.mpHomePrivateLabelHub,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: TashilSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(
                              TashilRadius.small,
                            ),
                          ),
                          child: Text(
                            'Private Label',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: TashilSpacing.xs),
                    Text(
                      l10n.mpHomePrivateLabelHubSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: TashilSpacing.sm),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.mpHomeOpen,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: TashilSpacing.xs),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 12,
                    color: colorScheme.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 1. الكارت الترحيبي الشامل مع المهام والمسؤوليات الرئيسية
  Widget _buildWelcomeDutiesBanner(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final delegate = widget.delegate;
    // TAS-998: an account with no name shows its role, never «Admin».
    final displayName = delegate.firstName.isNotEmpty
        ? delegate.firstName
        : delegate.fullName.isNotEmpty
        ? delegate.fullName
        : l10n.roleMarketingPromotion;

    return Material(
      color: colorScheme.surfaceContainerLow,
      shape: _cardShape,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // رأس الكارت الترحيبي
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Hero(
                  tag: 'header_avatar_${delegate.uid}',
                  child: AppAvatar(
                    imageUrl: delegate.personalPhotoUrl,
                    fallbackText: delegate.firstName,
                    radius: 26,
                    fallbackIcon: Icons.campaign_rounded,
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                  ),
                ),
                const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.mpHomeWelcome(displayName),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: TashilSpacing.xs),
                      // Read-only role: icon + text label, not a chip
                      // (design-system.md, TAS-384).
                      Row(
                        children: [
                          Icon(
                            Icons.badge_rounded,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: TashilSpacing.xs),
                          Flexible(
                            child: Text(
                              l10n.mpHomeRoleTitle,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: TashilSpacing.lg),
            Divider(color: colorScheme.outlineVariant, height: 1),
            const SizedBox(height: TashilSpacing.md),

            // المهام والمسؤوليات الأساسية لليوزر
            Text(
              l10n.mpHomeResponsibilities,
              style: theme.textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: TashilSpacing.sm),

            // 1. مراجعة واعتماد أذونات التصوير
            _buildDutyItem(
              icon: Icons.verified_user_rounded,
              title: l10n.mpHomeDutyApproveTitle,
              subtitle: l10n.mpHomeDutyApproveSubtitle,
            ),

            const SizedBox(height: TashilSpacing.sm),

            // 2. التواصل والتنسيق مع مسؤولي تسويق الفروع عبر المهام
            _buildDutyItem(
              icon: Icons.task_alt_rounded,
              title: l10n.branchMarketingCoordination,
              subtitle: l10n.mpHomeDutyTasksSubtitle,
            ),

            const SizedBox(height: TashilSpacing.sm),

            // 3. متابعة وتوثيق تقارير الصور الميدانية
            _buildDutyItem(
              icon: Icons.photo_camera_rounded,
              title: l10n.mpHomeDutyAuditTitle,
              subtitle: l10n.mpHomeDutyAuditSubtitle,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDutyItem({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsetsDirectional.all(TashilSpacing.sm),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(TashilRadius.medium),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colorScheme.primary, size: 18),
          const SizedBox(width: TashilSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: TashilSpacing.xs),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 2. كروت النبض اللحظي والإحصائيات الحية (2 كارت فقط: طلبات بانتظار الاعتماد + أذونات نشطة وسارية)
  Widget _buildLivePulseCards(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final firestore = widget.firestore;
    final companyUID = widget.delegate.companyUID;
    final organizationUID = widget.delegate.organizationUID;
    return KeyedStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      // TAS-73: scoped to the user's company, or its organization when it
      // has none, so the rules can prove the list. Counted on the client.
      // TAS-90: subscribed once per scope, not on every build.
      streamKey: (firestore, companyUID, organizationUID),
      create: () =>
          photoPermissionsTenantQuery(
            firestore ?? FirebaseFirestore.instance,
            companyUID: companyUID,
            organizationUID: organizationUID,
          ).streamResilient(
            // TAS-260: the builder only counts docs; cache/server metadata-only
            // events would just rebuild with the same counts.
            includeMetadataChanges: false,
          ),
      builder: (context, permissionsSnapshot) {
        int pendingCount = _cachedPendingCount;
        int activeCount = _cachedActiveCount;

        if (permissionsSnapshot.hasData) {
          pendingCount = 0;
          activeCount = 0;
          final now = DateTime.now();
          final todayStart = DateTime(now.year, now.month, now.day);
          final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
          final seenKeys = <String>{};
          final orgUID = widget.delegate.organizationUID;

          for (final doc in permissionsSnapshot.data!.docs) {
            final data = doc.data();
            final docOrg = (data['organizationUID'] ?? '').toString();
            if (orgUID.isNotEmpty && docOrg.isNotEmpty && docOrg != orgUID) {
              continue;
            }
            final compId = (data['companyUID'] ?? '').toString();
            if (!seenKeys.add('${compId}_${doc.id}')) {
              continue;
            }

            final status = (data['status'] ?? '').toString().toLowerCase();
            final isEnabled = data['isSupervisorEnabled'] ?? true;
            final startDate = (data['startDate'] as Timestamp?)?.toDate();
            final endDate = (data['endDate'] as Timestamp?)?.toDate();
            final dept = data['department'] as String?;

            // تطبيق فلترة الأقسام المثبتة إذا كانت مفعلة لدى المستخدم
            if (_pinnedDepartments.isNotEmpty) {
              if (dept == null || !_pinnedDepartments.contains(dept)) {
                continue; // تجاهل أي إذن خارج الأقسام المثبتة
              }
            }

            if (status == 'pending') {
              pendingCount++;
            } else if (status == 'approved' && isEnabled) {
              if (startDate != null && endDate != null) {
                if (!startDate.isAfter(todayEnd) &&
                    !endDate.isBefore(todayStart)) {
                  activeCount++;
                }
              } else {
                activeCount++;
              }
            }
          }

          if (pendingCount != _cachedPendingCount ||
              activeCount != _cachedActiveCount) {
            _cachedPendingCount = pendingCount;
            _cachedActiveCount = activeCount;
            _saveCachedPulseCounts(pendingCount, activeCount);
          }
        }

        return Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                title: l10n.mpHomePendingRequests,
                value: '$pendingCount',
                icon: Icons.pending_actions_rounded,
                onTap: () => widget.onNavigateTab(
                  1,
                ), // الانتقال المباشر لتبويب أذونات التصوير
              ),
            ),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: _buildMetricCard(
                title: l10n.mpHomeActivePermissions,
                value: '$activeCount',
                icon: Icons.verified_rounded,
                onTap: () => widget.onNavigateTab(
                  1,
                ), // الانتقال المباشر لتبويب أذونات التصوير
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // Zero is neutral (design-system.md); a count is a value, not a status.
    final valueColor = value == '0'
        ? colorScheme.onSurfaceVariant
        : colorScheme.onSurface;
    return Material(
      color: colorScheme.surfaceContainerLow,
      shape: _cardShape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(TashilSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // TAS-384: an icon in a square on a card is primary / onPrimary.
                  Container(
                    padding: const EdgeInsetsDirectional.all(TashilSpacing.sm),
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(TashilRadius.medium),
                    ),
                    child: Icon(icon, color: colorScheme.onPrimary, size: 22),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 12,
                    color: colorScheme.outline,
                  ),
                ],
              ),
              const SizedBox(height: TashilSpacing.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: valueColor,
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.xs),
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 3. كارت الإرشادات وسير العمل الميداني
  Widget _buildWorkGuidanceCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: colorScheme.surfaceContainerLow,
      shape: _cardShape,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  color: colorScheme.tertiary,
                  size: 22,
                ),
                const SizedBox(width: TashilSpacing.sm),
                // TAS-937: the title wraps on a narrow phone.
                Expanded(
                  child: Text(
                    l10n.mpHomeGuidanceTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: TashilSpacing.sm),
            _buildGuidanceBullet(l10n.mpHomeGuidancePin),
            const SizedBox(height: TashilSpacing.sm),
            _buildGuidanceBullet(l10n.mpHomeGuidanceContact),
            const SizedBox(height: TashilSpacing.sm),
            _buildGuidanceBullet(l10n.mpHomeGuidanceTasks),
          ],
        ),
      ),
    );
  }

  Widget _buildGuidanceBullet(String text) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: TashilSpacing.sm),
          child: Icon(Icons.circle, size: 6, color: colorScheme.outline),
        ),
        const SizedBox(width: TashilSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
