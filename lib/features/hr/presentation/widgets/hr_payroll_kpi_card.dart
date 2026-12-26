import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// One summary card at the top of the HR payroll screen on the phone and
/// tablet (the web build uses `_WebSummaryCard`).
///
/// TAS-577: on a 360dp phone the value and the subtitle sat in one row with
/// no width limit, so the amount ran out of the card. Now the title, the
/// value and the subtitle are three lines; an amount shrinks to fit instead
/// of being cut with «…» (a cut amount reads as a wrong number); the card
/// has a minimum height, not a fixed one, so larger text grows it.
class HrPayrollKpiCard extends StatelessWidget {
  const HrPayrollKpiCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
  });

  static const double minHeight = 84;

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    Widget fitted(Text text) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: text,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(HrRadius.card),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                ),
                child: Icon(icon, color: color, size: 15),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: HrFont.labelSmall,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          fitted(
            Text(
              value,
              key: const Key('hr_payroll_kpi_value'),
              maxLines: 1,
              style: TextStyle(
                fontSize: HrFont.titleMedium,
                fontWeight: FontWeight.bold,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (subtitle != null)
            fitted(
              Text(
                subtitle!,
                key: const Key('hr_payroll_kpi_subtitle'),
                maxLines: 1,
                style: TextStyle(
                  fontSize: HrFont.labelSmall,
                  fontWeight: FontWeight.w500,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
