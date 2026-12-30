import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/layout.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/l10n/full_day_date.dart';
import 'package:delegate_app/core/l10n/short_time.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/features/marketing/data/models/floor_verification_model.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Branch marketing home on a desktop browser (TAS-1161): the day's floor
/// check and who is left on one side, the branches and the duties on the
/// other. Display only: the data and its loading stay in
/// `MarketingHomeScreen`, which keeps the phone layout.
class MarketingHomeDesktop extends StatelessWidget {
  const MarketingHomeDesktop({
    super.key,
    required this.displayName,
    required this.organizationName,
    required this.branches,
    required this.records,
    required this.verifications,
    required this.loading,
    required this.failed,
    required this.duties,
    required this.guidance,
    required this.onOpenBranch,
    required this.onRetry,
  });

  final String displayName;
  final String organizationName;
  final List<String> branches;
  final List<Map<String, dynamic>> records;
  final Map<String, FloorVerificationItem> verifications;
  final bool loading;
  final bool failed;
  final List<(IconData, String, String)> duties;
  final String guidance;

  /// Opens the branches tab, on [branch] when it is given.
  final ValueChanged<String?> onOpenBranch;
  final VoidCallback onRetry;

  /// Rows of the "left to check" card; the rest is in the branches tab.
  static const maxRemainingRows = 6;

  bool _verified(Map<String, dynamic> r) =>
      verifications[r['delegateId']]?.isVerified == true;
  bool _missing(Map<String, dynamic> r) =>
      verifications[r['delegateId']]?.isMissing == true;

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final remaining = [
      for (final r in records)
        if (!_verified(r) && !_missing(r)) r,
    ];
    const gap = SizedBox(height: TashilSpacing.lg);
    const padding = EdgeInsets.symmetric(vertical: TashilSpacing.sm);

    return PaneLayout(
      split: PaneSplit.flexibleFixed,
      resizable: false,
      first: ListView(
        padding: padding,
        children: [
          _greeting(context, isArabic),
          gap,
          if (branches.isEmpty)
            _noBranches(context, isArabic)
          else ...[
            _floorCard(context, isArabic, remaining.length),
            if (remaining.isNotEmpty) ...[
              gap,
              _remainingCard(context, isArabic, remaining),
            ],
          ],
        ],
      ),
      second: ListView(
        padding: padding,
        children: [
          if (branches.isNotEmpty) ...[_branchesCard(context, isArabic), gap],
          _dutiesCard(context, isArabic),
        ],
      ),
    );
  }

  Widget _greeting(BuildContext context, bool isArabic) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final started = records.any((r) => _verified(r) || _missing(r));
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: TashilSpacing.lg,
      runSpacing: TashilSpacing.md,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isArabic ? 'أهلاً بك، $displayName' : 'Welcome, $displayName',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: TashilSpacing.xs),
            Wrap(
              spacing: TashilSpacing.lg,
              runSpacing: TashilSpacing.xs,
              children: [
                _IconText(Icons.storefront_rounded, l10n.roleBranchMarketing),
                if (organizationName.isNotEmpty)
                  _IconText(Icons.corporate_fare_rounded, organizationName),
                _IconText(
                  Icons.calendar_today_rounded,
                  fullDayDate(
                    DateTime.now(),
                    Localizations.localeOf(context).languageCode,
                    withYear: false,
                  ),
                ),
              ],
            ),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: TashilSpacing.sm,
          children: [
            // No pull to refresh with a mouse.
            if (branches.isNotEmpty)
              IconButton(
                key: const Key('marketing_home_refresh'),
                tooltip: l10n.mktRefresh,
                onPressed: loading ? null : onRetry,
                icon: const Icon(Icons.refresh_rounded),
              ),
            FilledButton.icon(
              key: const Key('marketing_home_floor_cta'),
              onPressed: () => onOpenBranch(null),
              icon: Icon(
                branches.isEmpty
                    ? Icons.add_location_alt_rounded
                    : Icons.directions_walk_rounded,
              ),
              label: Text(
                branches.isEmpty
                    ? l10n.marketingAddBranch
                    : started
                    ? (isArabic ? 'كمّل المرور' : 'Continue the check')
                    : (isArabic ? 'ابدأ المرور' : 'Start the check'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _noBranches(BuildContext context, bool isArabic) {
    final theme = Theme.of(context);
    return _card(
      key: const Key('marketing_home_no_branches'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: TashilSpacing.xxl),
        child: Column(
          children: [
            Icon(
              Icons.store_rounded,
              size: 48,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: TashilSpacing.sm),
            Text(
              isArabic ? 'لسه ماختارتش فروع' : 'No branches picked yet',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: TashilSpacing.sm),
            Text(
              isArabic
                  ? 'ضيف فروعك علشان يظهر حضور المناديب والمرور اليومي هنا.'
                  : 'Add your branches to see attendance and the daily floor check here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _floorCard(BuildContext context, bool isArabic, int remaining) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = TashilSemanticColors.of(context);
    final total = records.length;
    final verified = records.where(_verified).length;
    final missing = records.where(_missing).length;
    final percent = total == 0 ? 0.0 : verified / total;
    final complete = total > 0 && verified == total;

    Color tone(int count, Color color) =>
        count > 0 ? color : scheme.onSurfaceVariant;
    final facts = [
      (isArabic ? 'حاضر' : 'Present', total, scheme.onSurface),
      (
        isArabic ? 'اتراجع' : 'Checked',
        verified,
        tone(verified, semantic.success),
      ),
      (
        isArabic ? 'غير متواجد' : 'Missing',
        missing,
        tone(missing, scheme.onSurface),
      ),
      (
        isArabic ? 'متبقي' : 'Remaining',
        remaining,
        tone(remaining, scheme.primary),
      ),
    ];

    return _card(
      key: const Key('marketing_home_floor_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(
            icon: complete ? Icons.verified_rounded : Icons.fact_check_rounded,
            title: isArabic
                ? 'المرور اليومي على المناديب'
                : 'Daily floor check',
            subtitle: branches.length == 1
                ? branches.first
                : (isArabic
                      ? '${branches.length} فروع مفضلة'
                      : '${branches.length} favourite branches'),
            trailing: Text(
              Bidi.ltr('${(percent * 100).toInt()}%'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: complete
                    ? semantic.success
                    : tone(verified, scheme.primary),
              ),
            ),
          ),
          const SizedBox(height: TashilSpacing.lg),
          LinearProgressIndicator(
            value: percent,
            color: complete ? semantic.success : null,
          ),
          const SizedBox(height: TashilSpacing.lg),
          if (loading && total == 0)
            const Skeleton(height: 48)
          else if (total == 0)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: TashilSpacing.sm,
              children: [
                Text(
                  failed
                      ? (isArabic
                            ? 'تعذّر تحميل الحضور.'
                            : 'Could not load attendance.')
                      : (isArabic
                            ? 'مفيش حضور متسجل النهارده في فروعك'
                            : 'No attendance recorded today'),
                  key: const Key('marketing_home_floor_empty'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                // No pull to refresh with a mouse.
                if (failed)
                  TextButton(
                    key: const Key('marketing_home_retry'),
                    onPressed: onRetry,
                    child: Text(AppLocalizations.of(context)!.retry),
                  ),
              ],
            )
          else
            LayoutBuilder(
              builder: (context, c) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final columns = c.maxWidth >= 380 * scale ? 4 : 2;
                return Wrap(
                  runSpacing: TashilSpacing.md,
                  children: [
                    for (final (label, value, color) in facts)
                      SizedBox(
                        width: c.maxWidth / columns,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              Bidi.ltr('$value'),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                            Text(
                              label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _remainingCard(
    BuildContext context,
    bool isArabic,
    List<Map<String, dynamic>> remaining,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final shown = remaining.take(maxRemainingRows).toList();
    return _card(
      key: const Key('marketing_home_remaining'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(TashilSpacing.lg),
            child: _CardHeader(
              icon: Icons.pending_actions_rounded,
              title: isArabic ? 'متبقي في المرور' : 'Left to check',
              subtitle: isArabic
                  ? 'لسه ماتراجعوش: ${Bidi.ltr('${remaining.length}')}'
                  : 'Not checked yet: ${remaining.length}',
              trailing: TextButton(
                onPressed: () => onOpenBranch(null),
                child: Text(l10n.mktShowAll),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, c) {
              final scale = MediaQuery.textScalerOf(context).scale(1);
              final wide = c.maxWidth >= 480 * scale;
              return Column(
                children: [
                  for (final (i, r) in shown.indexed) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        indent: 72,
                        endIndent: TashilSpacing.lg,
                      ),
                    _remainingRow(context, r, wide: wide, scale: scale),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _remainingRow(
    BuildContext context,
    Map<String, dynamic> record, {
    required bool wide,
    required double scale,
  }) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final rawName = (record['fullName'] as String?)?.trim() ?? '';
    final name = rawName.isEmpty ? l10n.mktDelegateFallback : rawName;
    final company = (record['companyName'] as String?)?.trim() ?? '';
    final branch = (record['branchName'] as String?)?.trim() ?? '';
    final photo =
        record['personalPhotoURL'] as String? ?? record['imageUrl'] as String?;
    // The local cache keeps names only; the time comes with the live read.
    final checkIn = record['checkInTime'];
    final subtitle = [
      if (company.isNotEmpty) company,
      if (!wide && branch.isNotEmpty) branch,
    ].join(' • ');

    return ListTile(
      key: ValueKey('marketing_home_remaining_${record['delegateId']}'),
      onTap: () => onOpenBranch(branch.isEmpty ? null : branch),
      leading: AppAvatar(
        imageUrl: photo,
        fallbackText: name,
        radius: 20,
        backgroundColor: theme.colorScheme.primaryContainer,
        foregroundColor: theme.colorScheme.onPrimaryContainer,
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (wide) ...[
            SizedBox(
              width: 140 * scale,
              child: _IconText(Icons.store_rounded, branch),
            ),
            SizedBox(
              width: 96 * scale,
              child: checkIn is Timestamp
                  ? _IconText(
                      Icons.login_rounded,
                      shortTime(context, checkIn.toDate()),
                    )
                  : null,
            ),
          ],
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }

  Widget _branchesCard(BuildContext context, bool isArabic) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _card(
      key: const Key('marketing_home_branches'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(TashilSpacing.lg),
            child: _CardHeader(
              icon: Icons.store_rounded,
              title: isArabic ? 'فروعي' : 'My branches',
              subtitle: isArabic
                  ? 'اللي اتراجعوا من الحاضرين'
                  : 'Checked out of those present',
            ),
          ),
          for (final branch in branches)
            Builder(
              builder: (context) {
                final rows = [
                  for (final r in records)
                    if (r['branchName'] == branch) r,
                ];
                final done = rows.where(_verified).length;
                return InkWell(
                  key: ValueKey('marketing_home_branch_$branch'),
                  onTap: () => onOpenBranch(branch),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TashilSpacing.lg,
                      vertical: TashilSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                branch,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: TashilSpacing.sm),
                            Text(
                              isArabic
                                  ? '$done من ${rows.length}'
                                  : '$done of ${rows.length}',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: TashilSpacing.sm),
                        LinearProgressIndicator(
                          value: rows.isEmpty ? 0 : done / rows.length,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: TashilSpacing.sm),
        ],
      ),
    );
  }

  Widget _dutiesCard(BuildContext context, bool isArabic) {
    final theme = Theme.of(context);
    Widget line(IconData icon, String? title, String text) => Padding(
      padding: const EdgeInsetsDirectional.only(top: TashilSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: TashilSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Text(
                  text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return _card(
      key: const Key('marketing_home_duties'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(
            icon: Icons.checklist_rounded,
            title: isArabic ? 'دليل المهام اليومية' : 'Daily duties',
            subtitle: isArabic
                ? '3 مهام لفرعك كل يوم'
                : '3 duties for your branch',
          ),
          for (final (icon, title, text) in duties) line(icon, title, text),
          const SizedBox(height: TashilSpacing.lg),
          const Divider(height: 1),
          line(Icons.lightbulb_outline_rounded, null, guidance),
        ],
      ),
    );
  }

  Widget _card({
    required Key key,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(TashilSpacing.lg),
  }) => Card.filled(
    key: key,
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

/// Icon in a filled square, title and one line under it (TAS-384).
class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(TashilRadius.medium),
          ),
          child: Icon(icon, size: 22, color: scheme.onPrimary),
        ),
        const SizedBox(width: TashilSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// A read-only value: icon and text, not a chip (TAS-384).
class _IconText extends StatelessWidget {
  const _IconText(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: TashilSpacing.xs),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
