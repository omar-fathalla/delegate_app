import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:material_ui/material_ui.dart';

class TrackingStatsOverview extends StatelessWidget {
  final int totalCount;
  final int activeTrackingCount;
  final int insideCount;
  final int outsideCount;
  final int offlineCount;
  final String? selectedFilter;
  final ValueChanged<String>? onFilterChanged;

  /// Kept for callers; since TAS-602 the app and HR web share the same card
  /// style (TAS-148): one surface for every card, the selected one in the
  /// secondary container, and only the inside / outside icons in a status
  /// colour (never a tinted card, m3-kit).
  final bool uniformStyle;

  const TrackingStatsOverview({
    super.key,
    required this.totalCount,
    required this.activeTrackingCount,
    required this.insideCount,
    required this.outsideCount,
    required this.offlineCount,
    this.selectedFilter,
    this.onFilterChanged,
    this.uniformStyle = false,
  });

  @override
  Widget build(BuildContext context) => _buildUniform(context);
}

const _shortTitles = {'tracking_active': 'التتبع', 'inside': 'داخل'};

extension on TrackingStatsOverview {
  Widget _buildUniform(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final status = HrStatusColors.of(context);
    final neutral = colorScheme.onSurfaceVariant;
    final cards = <(String, String, int, IconData, Color)>[
      ('all', 'الإجمالي', totalCount, Icons.groups_outlined, neutral),
      (
        'tracking_active',
        'التتبع مفعّل',
        activeTrackingCount,
        Icons.radar_rounded,
        neutral,
      ),
      (
        'inside',
        'داخل النطاق',
        insideCount,
        Icons.check_circle_outline_rounded,
        status.success,
      ),
      (
        'outside',
        'خارج النطاق',
        outsideCount,
        Icons.warning_amber_rounded,
        status.warning,
      ),
      ('offline', 'غير متصل', offlineCount, Icons.cloud_off_rounded, neutral),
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
                      ? (_shortTitles[cards[i].$1] ?? cards[i].$2)
                      : cards[i].$2,
                  value: cards[i].$3,
                  icon: cards[i].$4,
                  iconColor: cards[i].$5,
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
    required Color iconColor,
    required bool compact,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final selected = selectedFilter == filterKey;
    final radius = BorderRadius.circular(HrRadius.card);
    final valueText = Text(
      '$value',
      textDirection: TextDirection.ltr,
      style: (compact
              ? Theme.of(context).textTheme.titleMedium
              : Theme.of(context).textTheme.titleLarge)
          ?.copyWith(
        fontWeight: FontWeight.w600,
        color: value == 0 ? colorScheme.onSurfaceVariant : colorScheme.onSurface,
      ),
    );
    final titleText = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: compact ? TextAlign.center : TextAlign.start,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: colorScheme.onSurfaceVariant,
      ),
    );
    final onTap = onFilterChanged == null
        ? null
        : () => onFilterChanged!(selected ? 'all' : filterKey);

    return Material(
      key: ValueKey('tracking_kpi_$filterKey'),
      color: selected
          ? colorScheme.secondaryContainer
          : colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected ? colorScheme.primary : colorScheme.outlineVariant,
        ),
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
                    Icon(icon, size: 20, color: iconColor),
                    const SizedBox(height: 4),
                    valueText,
                    titleText,
                  ],
                )
              : Row(
                  children: [
                    Icon(icon, size: 24, color: iconColor),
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
