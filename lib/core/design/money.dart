import 'package:delegate_app/core/design/bidi.dart';

/// Display helpers for money stored as integer piastres (1 EGP = 100).
///
/// Rule: amounts are shown with Western digits and two decimals, followed by
/// the currency label, e.g. `1,250.50 ج.م`. Never format a double.
abstract final class Money {
  static const currency = 'ج.م';

  /// `125050` -> `1,250.50`
  static String amount(int piastres) {
    final negative = piastres < 0;
    final abs = piastres.abs();
    final pounds = abs ~/ 100;
    final cents = (abs % 100).toString().padLeft(2, '0');
    final grouped = pounds.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '${negative ? '-' : ''}$grouped.$cents';
  }

  /// `125050` -> `1,250.50 ج.م`. [currency] is the label after the number
  /// (TAS-755: the company's currency, `AED` / `EGP` in English).
  static String format(int piastres, {String currency = currency}) =>
      '${amount(piastres)} $currency';

  /// Display only (TAS-357): amounts that are still stored as a double in
  /// pounds (penalties). Rounded to piastres once, after any sums, then
  /// shown like [format]. Never write the result back.
  static String formatEgp(double egp, {String currency = currency}) =>
      format((egp * 100).round(), currency: currency);

  /// A deduction (penalty, payroll cut) as a value, not an error (TAS-599 /
  /// TAS-605): a minus sign (U+2212) before the amount, the number kept
  /// left-to-right inside Arabic text, and no colour of its own (callers
  /// show it neutral). Zero has no sign. `5000` -> `\u2066−50.00\u2069 ج.م`.
  static String deduction(int piastres, {String currency = currency}) {
    final abs = piastres.abs();
    if (abs == 0) return format(0, currency: currency);
    return '${Bidi.ltr('\u2212${amount(abs)}')} $currency';
  }

  /// [deduction] for amounts still stored as double pounds (penalties,
  /// payroll); rounded to piastres once, like [formatEgp].
  static String deductionEgp(double egp, {String currency = currency}) =>
      deduction((egp * 100).round(), currency: currency);

  /// [deductionEgp] in whole pounds, for screens that show every other
  /// amount without piastres (payroll, TAS-605): one money format per
  /// screen. `50.4` -> `\u2066−50\u2069 ج.م`, `1234` -> `−1,234`.
  /// [currency] is the label after the number (TAS-731: `EGP` in English).
  static String deductionWholeEgp(double egp, {String currency = currency}) {
    final pounds = egp.abs().round();
    if (pounds == 0) return '0 $currency';
    final grouped = pounds.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '${Bidi.ltr('\u2212$grouped')} $currency';
  }

  /// Quantities are reals (weighed goods). Drop a trailing `.0`.
  static String qty(double q) => q == q.roundToDouble()
      ? q.toInt().toString()
      : q.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
}
