import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_selected_card_colors.dart';

class TrackingStatsOverview extends StatelessWidget {
  final int totalCount;
  final int activeTrackingCount;
  final int insideCount;
  final int outsideCount;
  final int offlineCount;
  final String? selectedFilter;
  final ValueChanged<String>? onFilterChanged;

  // TAS-602: the app and HR web share one card style (TAS-148), the same
  // as the attendance tab: one surface, the selected card in the primary
  // container (HrSelectedCardColors), primary / onPrimary icons (TAS-384),
  // zero counts neutral, never a status-tinted card (m3-kit).

  const TrackingStatsOverview({
    super.key,
    required this.totalCount,
    required this.activeTrackingCount,
    required this.insideCount,
    required this.outsideCount,
    required this.offlineCount,
    this.selectedFilter,
    this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) => _buildUniform(context);
}

extension on TrackingStatsOverview {
  Widget _buildUniform(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final status = HrStatusColors.of(context);
    final neutral = colorScheme.onSurface;
    final l10n = AppLocalizations.of(context)!;
    final shortTitles = {
      'tracking_active': l10n.ltStatTracking,
      'inside': l10n.ltStatInside,
    };
    final cards = <(String, String, int, IconData, Color)>[
      ('all', l10n.total, totalCount, Icons.groups_outlined, neutral),
      (
        'tracking_active',
        l10n.ltFilterTrackingActive,
        activeTrackingCount,
        Icons.radar_rounded,
        neutral,
      ),
      (
        'inside',
        l10n.ltFilterInside,
        insideCount,
        Icons.check_circle_outline_rounded,
        status.success,
      ),
      (
        'outside',
        l10n.ltFilterOutside,
        outsideCount,
        Icons.warning_amber_rounded,
        status.warning,
      ),
      (
        'offline',
        l10n.ltStatusOffline,
        offlineCount,
        Icons.cloud_off_rounded,
        neutral,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        // Narrow windows stack icon, number and label in each card.
        final compact = constraints.maxWidth < 720;
        return Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              if (i > 0) SizedBox(width: compact ? 8 : 12),
              Expanded(
                child: _uniformCard(
                  context,
                  filterKey: cards[i].$1,
                  // Short titles on a phone so five cards fit one row.
                  title: compact
                      ? (shortTitles[cards[i].$1] ?? cards[i].$2)
                      : cards[i].$2,
                  value: cards[i].$3,
                  icon: cards[i].$4,
                  valueColor: cards[i].$5,
                  compact: compact,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _uniformCard(
    BuildContext context, {
    required String filterKey,
    required String title,
    required int value,
    required IconData icon,
    required Color valueColor,
    required bool compact,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final selected = selectedFilter == filterKey;
    final radius = BorderRadius.circular(HrRadius.card);
    final valueText = Text(
      '$value',
      textDirection: TextDirection.ltr,
      style:
          (compact
                  ? Theme.of(context).textTheme.titleMedium
                  : Theme.of(context).textTheme.titleLarge)
              ?.copyWith(
                fontWeight: FontWeight.w600,
                // Like the attendance tab: the status colour sits on the number only;
                // zero is neutral.
                color: value == 0 ? colorScheme.onSurfaceVariant : valueColor,
              ),
    );
    final titleText = Text(
      title,
      // Two lines on a phone: five cards on 360dp (TAS-602 review).
      maxLines: compact ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      textAlign: compact ? TextAlign.center : TextAlign.start,
      style: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(color: colorScheme.onSurfaceVariant),
    );
    final onTap = onFilterChanged == null
        ? null
        : () => onFilterChanged!(selected ? 'all' : filterKey);

    final selectedColors = HrSelectedCardColors.of(colorScheme);
    Widget badge(double size) => Container(
      padding: const EdgeInsets.all(TashilSpacing.xs),
      decoration: BoxDecoration(
        color: colorScheme.primary,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: size, color: colorScheme.onPrimary),
    );

    return Material(
      key: ValueKey('tracking_kpi_$filterKey'),
      color: selected
          ? selectedColors.background
          : colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: selected
            ? BorderSide(color: selectedColors.accent, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: compact
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    badge(16),
                    const SizedBox(height: 4),
                    valueText,
                    titleText,
                  ],
                )
              : Row(
                  children: [
                    badge(20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [valueText, titleText],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
