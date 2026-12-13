import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Badge row, title, and body of the company multi-org card on admin home.
class CompanyExclusiveCardIntro extends StatelessWidget {
  const CompanyExclusiveCardIntro({
    super.key,
    required this.isArabic,
    required this.isFreePromotion,
  });

  final bool isArabic;
  final bool isFreePromotion;

  static const String badgeAr = 'ميزة حصرية للشركات';
  static const String titleAr = 'متابعة مناديبك في كافة السلاسل من مكان واحد';
  static const String bodyFreeAr =
      'يمكنك الآن إضافة المناديب للسلاسل والمنظمات الأخرى ومتابعة حضورهم وانصرافهم ورفع التصوير مجاناً بالكامل حتى 31/12 بدون أي رسوم اشتراك.';
  static const String bodyAr =
      'الآن يمكن لشركتك إضافة ومتابعة حضور وانصراف مناديبها المتواجدين في فروع السلاسل التجارية والمنظمات الأخرى، مع تقارير انضباط ميداني موحدة ولحظية.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final semantic = TashilSemanticColors.of(context);
    final l10n = AppLocalizations.of(context)!;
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
              isArabic ? badgeAr : 'Exclusive for Companies',
              container: colorScheme.primaryContainer,
              onContainer: colorScheme.onPrimaryContainer,
            ),
            if (isFreePromotion)
              // TAS-934: the badge follows the app language.
              SummaryLabel(
                l10n.hrShellExclusiveFreeUntil,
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
              child: Icon(Icons.hub_rounded, size: 22, color: colorScheme.onPrimary),
            ),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Text(
                isArabic
                    ? titleAr
                    : 'Track Your Delegates Across All Retail Chains',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: TashilSpacing.sm),
        Text(
          isArabic
              ? (isFreePromotion ? bodyFreeAr : bodyAr)
              : isFreePromotion
              ? l10n.hrShellExclusiveBodyFree
              : 'Your company can now add and track delegate attendance across partner retail chains and organizations in real time from this dashboard.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: TashilSpacing.md),
      ],
    );
  }
}
