import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Badge row, title, and body of the company multi-org card on admin home.
///
/// TAS-934: every text comes from the ARB (`hrShellExclusive*`, the same keys
/// the HR web card uses), so the card follows the app language as one unit.
/// TAS-939: the last free day comes from `config/subscriptions` through
/// [SubscriptionCycleHelper.freePromotionLastDayShort]. Known limit: the
/// config is read async after sign-in (TAS-745), so a build before that
/// shows the default day until the screen rebuilds.
class CompanyExclusiveCardIntro extends StatelessWidget {
  const CompanyExclusiveCardIntro({super.key, required this.isFreePromotion});

  final bool isFreePromotion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final semantic = TashilSemanticColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final lastDay = SubscriptionCycleHelper.freePromotionLastDayShort();
    // TAS-600: compact status labels (SummaryLabel) and a primary icon, no
    // hand-picked greens or sizes.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: TashilSpacing.sm,
          runSpacing: TashilSpacing.xs,
          children: [
            SummaryLabel(
              l10n.hrShellExclusiveBadge,
              container: colorScheme.primaryContainer,
              onContainer: colorScheme.onPrimaryContainer,
            ),
            if (isFreePromotion)
              SummaryLabel(
                l10n.hrShellExclusiveFreeUntil(lastDay),
                container: semantic.successContainer,
                onContainer: semantic.onSuccessContainer,
              ),
          ],
        ),
        const SizedBox(height: TashilSpacing.md),
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(TashilRadius.medium),
              ),
              child: Icon(
                Icons.hub_rounded,
                size: 22,
                color: colorScheme.onPrimary,
              ),
            ),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Text(
                l10n.hrShellExclusiveTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: TashilSpacing.sm),
        Text(
          isFreePromotion
              ? l10n.hrShellExclusiveBodyFree(lastDay)
              : l10n.hrShellExclusiveBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: TashilSpacing.md),
      ],
    );
  }
}
