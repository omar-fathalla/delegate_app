import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-755: the sum of [penalties] per company currency, never one number
/// that adds dirhams to pounds. One currency: `1,250.00 AED`. Several (a
/// super admin list over many companies): `1,000.00 EGP · 500.00 AED`, in
/// [PayrollCurrency] order. No penalty: `0.00` in [fallback].
String penaltyTotalLabel(
  Iterable<PenaltyEntity> penalties,
  PayrollCurrency Function(String companyId) currencyOf,
  AppLocalizations l10n, {
  PayrollCurrency fallback = PayrollCurrency.egp,
}) {
  final sums = <PayrollCurrency, double>{};
  for (final p in penalties) {
    final c = currencyOf(p.companyId);
    sums[c] = (sums[c] ?? 0) + p.fineAmount;
  }
  if (sums.isEmpty) return Money.formatEgp(0, currency: fallback.label(l10n));
  return [
    for (final c in PayrollCurrency.values)
      if (sums.containsKey(c))
        Money.formatEgp(sums[c]!, currency: c.label(l10n)),
  ].join(' · ');
}

/// TAS-767: a penalty amount with the currency of one known company
/// (`1,250.00 د.إ`), or the number alone (`1,250.00`) when the screen is not
/// about one company (the shared rules catalog seen by a super admin). The
/// rules are the same numbers in every company: never a fixed «ج.م».
String ruleAmountLabel(
  double amount,
  AppLocalizations l10n, {
  PayrollCurrency? currency,
}) => currency == null
    ? Money.amount((amount * 100).round())
    : Money.formatEgp(amount, currency: currency.label(l10n));
