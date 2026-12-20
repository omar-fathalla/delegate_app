import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// One figure of [PenaltyStatsBar].
class PenaltyStat {
  const PenaltyStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.flex = 1,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  /// Share of the bar's width this figure may take.
  final int flex;
}

/// The figures above the admin penalties list (count / total / awaiting
/// action). TAS-1012: every figure gets a share of the bar's width and its
/// label and value wrap to a second line inside it, so a long English label
/// («Awaiting action») or a total in two currencies
/// («78,403.00 EGP · 200.00 AED») never runs past the bar on 360dp.
class PenaltyStatsBar extends StatelessWidget {
  const PenaltyStatsBar({super.key, required this.stats});

  final List<PenaltyStat> stats;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final divider = Container(
      height: 24,
      width: 1,
      margin: const EdgeInsetsDirectional.symmetric(
        horizontal: TashilSpacing.xs,
      ),
      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
    );
    return Container(
      key: const ValueKey('penalty_stats_bar'),
      margin: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 4),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: TashilSpacing.md,
        vertical: TashilSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(TashilRadius.medium),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) divider,
            Expanded(flex: stats[i].flex, child: _item(context, stats[i])),
          ],
        ],
      ),
    );
  }

  Widget _item(BuildContext context, PenaltyStat s) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(s.icon, size: 16, color: s.color),
        const SizedBox(width: TashilSpacing.xs),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: HrFont.labelSmallOf(context)?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                s.value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: s.color,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
