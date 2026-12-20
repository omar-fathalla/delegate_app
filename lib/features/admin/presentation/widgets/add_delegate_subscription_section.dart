import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_symbols_icons/symbols.dart';

/// TAS-962: the period title in the app language, for example
/// «دورة النصف الأول (2027) • 1 يناير حتى 30 يونيو» in Arabic (the same text
/// as [SubscriptionCycleHelper.getCycleTitleArabic]). [date] as in
/// [SubscriptionCycleHelper.cairoTime] (default: now).
String localizedCycleTitle(AppLocalizations l10n, [DateTime? date]) {
  final d = SubscriptionCycleHelper.cairoTime(date);
  final year = '${d.year}';
  return d.month <= 6 ? l10n.adfCycleTitleH1(year) : l10n.adfCycleTitleH2(year);
}

/// TAS-962: the short period name used inside a sentence, for example
/// «النصف الأول 2027» (same Arabic as
/// [SubscriptionCycleHelper.getCycleShortTitleArabic]).
String localizedCycleShortTitle(AppLocalizations l10n, [DateTime? date]) {
  final d = SubscriptionCycleHelper.cairoTime(date);
  final year = '${d.year}';
  return d.month <= 6 ? l10n.adfCycleShortH1(year) : l10n.adfCycleShortH2(year);
}

/// TAS-962: the last free day as «31 ديسمبر 2026» / "31 December 2026"
/// (Western digits in Arabic too).
String _promoLastDayLong(BuildContext context) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return (DateFormat('d MMMM yyyy', locale)..useNativeDigits = false).format(
    SubscriptionCycleHelper.freePromotionLastDay,
  );
}

/// TAS-962: the last free day as «31/12» (TAS-939: one shared helper, year
/// added when the promo runs into a later year).
String _promoLastDayShort() =>
    SubscriptionCycleHelper.freePromotionLastDayShort();

/// TAS-939: «until the end of the year» only when the promo really ends on
/// 31/12 of this year; otherwise the title names the configured day.
String localizedPromoBannerTitle(AppLocalizations l10n) =>
    SubscriptionCycleHelper.freePromotionEndsWithCurrentYear()
    ? l10n.adfBannerFreeTitle
    : l10n.adfBannerFreeTitleUntil(_promoLastDayShort());

/// Subscription cycle banner, payment cards, and submit CTA used by
/// [AddDelegateFormScreen]. Kept public so tests and screenshots pump the
/// same widget tree the form uses.
class AddDelegateCycleBanner extends StatelessWidget {
  const AddDelegateCycleBanner({
    super.key,
    required this.isFree,
    this.colorScheme,
  });

  final bool isFree;
  final ColorScheme? colorScheme;

  @override
  Widget build(BuildContext context) {
    final cs = colorScheme ?? Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final cycleTitle = localizedCycleTitle(l10n);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isFree
            ? cs.surfaceContainerLow
            : cs.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isFree
              ? cs.outlineVariant
              : cs.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isFree
                  ? TashilSemanticColors.of(context).success
                  : cs.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isFree ? Icons.local_offer_rounded : Symbols.date_range_rounded,
              color: isFree ? Colors.white : cs.onPrimary,
              size: 20,
              fill: 0,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isFree
                      ? localizedPromoBannerTitle(l10n)
                      : l10n.adfBannerPaidTitle,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isFree
                        ? TashilSemanticColors.of(context).onSuccessContainer
                        : cs.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isFree
                      ? l10n.adfBannerFreeBody(_promoLastDayLong(context))
                      : cycleTitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: isFree
                        ? TashilSemanticColors.of(context).onSuccessContainer
                        : cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The paid subscription card (from 2027). TAS-711: with [onMethodChanged]
/// the supervisor picks Paymob (online, activated after payment) or
/// «يخصم من الشركة» (the super admin approves, the company is billed).
class AddDelegatePaymobCard extends StatelessWidget {
  const AddDelegatePaymobCard({
    super.key,
    this.companyUID,
    this.colorScheme,
    this.method = SubscriptionPaymentMethod.paymob,
    this.onMethodChanged,
  });

  final String? companyUID;
  final ColorScheme? colorScheme;
  final SubscriptionPaymentMethod method;
  final ValueChanged<SubscriptionPaymentMethod>? onMethodChanged;

  bool get _byCompany => method == SubscriptionPaymentMethod.companyDeduction;

  @override
  Widget build(BuildContext context) {
    final cs = colorScheme ?? Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final months = SubscriptionCycleHelper.getRemainingMonthsInCycle();
    final fee = SubscriptionCycleHelper.getProratedSubscriptionFee(
      null,
      companyUID,
    );
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.outlineVariant),
      ),
      color: cs.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onMethodChanged != null) ...[
              ButtonGroup<SubscriptionPaymentMethod>(
                key: const Key('add_delegate_payment_method'),
                variant: ButtonGroupVariant.connected,
                expand: true,
                selected: {method},
                onSelectionChanged: (v) => onMethodChanged!(v.first),
                items: [
                  ButtonGroupItem(
                    key: const Key('add_delegate_payment_paymob'),
                    value: SubscriptionPaymentMethod.paymob,
                    label: l10n.adfPayOnline,
                    icon: Symbols.credit_card_rounded,
                  ),
                  ButtonGroupItem(
                    key: const Key('add_delegate_payment_company'),
                    value: SubscriptionPaymentMethod.companyDeduction,
                    label: l10n.adfPayByCompany,
                    icon: Symbols.domain_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Icon(
                  _byCompany
                      ? Symbols.domain_rounded
                      : Symbols.credit_card_rounded,
                  color: cs.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _byCompany
                        ? l10n.adfPayByCompanyTitle
                        : l10n.adfPayPaymobTitle,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  l10n.amountEgp(SubscriptionCycleHelper.formatEgp(fee)),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${l10n.adfPaidMonthsUntil(months, localizedCycleShortTitle(l10n))} '
              '${l10n.adfOneSubscriptionAllChains} '
              '${_byCompany ? l10n.adfPayByCompanyNote : l10n.adfPaymobNote}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class AddDelegateSubmitButton extends StatelessWidget {
  const AddDelegateSubmitButton({
    super.key,
    required this.isFree,
    required this.isBusy,
    this.onSubmit,
  });

  final bool isFree;
  final bool isBusy;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    // TAS-962 review: the label keeps the page direction, so an English
    // label is not laid out RTL (its «...» / «)» would jump to the left).
    final pageDirection = Directionality.of(context);
    // Force RTL so IconAlignment.start places the send icon on the right
    // (RTL start), even when the ambient app direction is LTR (F12).
    return Directionality(
      textDirection: TextDirection.rtl,
      // TAS-1001: no fixed height; minimumSize keeps 56, and the button grows
      // when a large font wraps the label to two lines.
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            minimumSize: const Size(48, 56),
            shape: const StadiumBorder(),
            elevation: 1,
            iconAlignment: IconAlignment.start,
          ),
          onPressed: isBusy ? null : onSubmit,
          icon: isBusy
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colorScheme.onPrimary,
                  ),
                )
              : const Icon(Symbols.send_rounded, size: 24, fill: 0),
          label: Text(
            isBusy
                ? l10n.adfSubmitBusy
                : (isFree ? l10n.adfSubmitFree : l10n.adfSubmit),
            textDirection: pageDirection,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}

class AddDelegateSubscriptionSection extends StatelessWidget {
  const AddDelegateSubscriptionSection({
    super.key,
    required this.isFree,
    this.companyUID,
    this.isBusy = false,
    this.onSubmit,
    this.showSubmit = true,
  });

  final bool isFree;
  final String? companyUID;
  final bool isBusy;
  final VoidCallback? onSubmit;
  final bool showSubmit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final months = SubscriptionCycleHelper.getRemainingMonthsInCycle();
    final fee = SubscriptionCycleHelper.getProratedSubscriptionFee(
      null,
      companyUID,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AddDelegateCycleBanner(isFree: isFree),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(
              isFree ? Icons.card_giftcard_rounded : Symbols.payments_rounded,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isFree
                    ? AppLocalizations.of(
                        context,
                      )!.adfPromoSectionTitle(_promoLastDayShort())
                    : 'الاشتراك والدفع الإلكتروني ($months أشهر - ${SubscriptionCycleHelper.formatEgp(fee)} ج.م)',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (isFree)
          AddDelegateFreePromotionCard(colorScheme: colorScheme)
        else
          AddDelegatePaymobCard(
            companyUID: companyUID,
            colorScheme: colorScheme,
          ),
        if (showSubmit) ...[
          const SizedBox(height: 24),
          AddDelegateSubmitButton(
            isFree: isFree,
            isBusy: isBusy,
            onSubmit: onSubmit,
          ),
        ],
      ],
    );
  }
}

class AddDelegateFreePromotionCard extends StatelessWidget {
  const AddDelegateFreePromotionCard({super.key, this.colorScheme});

  final ColorScheme? colorScheme;

  @override
  Widget build(BuildContext context) {
    final cs = colorScheme ?? Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? cs.outlineVariant : cs.outlineVariant,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: TashilSemanticColors.of(
              context,
            ).success.withValues(alpha: isDark ? 0.05 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: badges. A Wrap so they never overflow on a 360dp phone
          // with a large font (TAS-601 review).
          Wrap(
            spacing: TashilSpacing.sm,
            runSpacing: TashilSpacing.xs,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? TashilSemanticColors.of(
                          context,
                        ).onSuccessContainer.withValues(alpha: 0.4)
                      : TashilSemanticColors.of(context).successContainer,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? TashilSemanticColors.of(context).success
                        : TashilSemanticColors.of(context).success,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_offer_rounded,
                      size: 15,
                      color: TashilSemanticColors.of(context).success,
                    ),
                    const SizedBox(width: 6),
                    // TAS-924: wraps instead of overflowing with a large font.
                    Flexible(
                      child: Text(
                        l10n.adfFreeOfferBadge(_promoLastDayLong(context)),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? TashilSemanticColors.of(context).success
                                  : TashilSemanticColors.of(
                                      context,
                                    ).onSuccessContainer,
                            ),
                      ),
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
                  color: TashilSemanticColors.of(context).success,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    SizedBox(width: 4),
                    Text(
                      l10n.adfFreeZero,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Main Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark
                      ? TashilSemanticColors.of(
                          context,
                        ).onSuccessContainer.withValues(alpha: 0.4)
                      : TashilSemanticColors.of(context).successContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.card_giftcard_rounded,
                  color: TashilSemanticColors.of(context).success,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.adfFreeCardTitle(_promoLastDayShort()),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? cs.onSurface
                        : TashilSemanticColors.of(context).onSuccessContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Clarifying Announcement Message Box (User exact words)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? cs.surfaceContainer : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? cs.outlineVariant
                    : TashilSemanticColors.of(context).successContainer,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: TashilSemanticColors.of(context).success,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.adfFreeCardNote(_promoLastDayShort()),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Benefit Checkpoints
          _AddDelegatePromotionBenefitItem(
            cs,
            icon: Icons.storefront_rounded,
            title: l10n.adfBenefitChainsTitle,
            subtitle: l10n.adfBenefitChainsBody,
            isDark: isDark,
          ),
          const SizedBox(height: 8),
          _AddDelegatePromotionBenefitItem(
            cs,
            icon: Icons.access_time_filled_rounded,
            title: l10n.adfBenefitAttendanceTitle,
            subtitle: l10n.adfBenefitAttendanceBody,
            isDark: isDark,
          ),
          const SizedBox(height: 8),
          _AddDelegatePromotionBenefitItem(
            cs,
            icon: Icons.camera_alt_rounded,
            title: l10n.adfBenefitPhotosTitle,
            subtitle: l10n.adfBenefitPhotosBody,
            isDark: isDark,
          ),
          const SizedBox(height: 8),
          _AddDelegatePromotionBenefitItem(
            cs,
            icon: Icons.money_off_rounded,
            title: l10n.adfBenefitNoPaymentTitle,
            subtitle: l10n.adfBenefitNoPaymentBody,
            isDark: isDark,
          ),
          const SizedBox(height: 12),

          // Reassurance Note
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? cs.surfaceContainerHigh
                  : Theme.of(context).colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.adfFreeCardReassurance,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddDelegatePromotionBenefitItem extends StatelessWidget {
  const _AddDelegatePromotionBenefitItem(
    this.colorScheme, {
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  final ColorScheme colorScheme;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: isDark
                ? TashilSemanticColors.of(
                    context,
                  ).onSuccessContainer.withValues(alpha: 0.3)
                : TashilSemanticColors.of(context).successContainer,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(
            icon,
            size: 15,
            color: TashilSemanticColors.of(context).success,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark
                      ? colorScheme.onSurface
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// TAS-727: the company is only in free chains (e.g. the base chain), so a
/// new delegate costs nothing. The server checks it again when the request
/// arrives and rejects it if the company joined a paid chain.
class AddDelegateFreeChainCard extends StatelessWidget {
  const AddDelegateFreeChainCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    return Card.filled(
      key: const ValueKey('add_delegate_free_chain_card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
              child: const Icon(Icons.storefront_rounded),
            ),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.adfFreeChainTitle, style: text.titleMedium),
                  const SizedBox(height: TashilSpacing.xs),
                  Text(
                    l10n.adfFreeChainBody,
                    style: text.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
