import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-733: the currency a company's payroll is shown in.
///
/// Read from `company_payroll_configs/{companyId}.currency` (`EGP` / `AED`).
/// A missing or unknown value is [egp], so existing companies do not change.
/// Labels only: amounts are never converted.
enum PayrollCurrency {
  egp,
  aed;

  String get code => switch (this) {
    PayrollCurrency.egp => 'EGP',
    PayrollCurrency.aed => 'AED',
  };

  static PayrollCurrency fromCode(Object? code) =>
      code?.toString().trim().toUpperCase() == 'AED'
      ? PayrollCurrency.aed
      : PayrollCurrency.egp;

  /// TAS-767: the Arabic label for text stored in Arabic whatever the
  /// reader's language (notification bodies): «ج.م» / «د.إ». Same values as
  /// `hrPayCurrencySuffix` / `payrollCurrencyAed` in `app_ar.arb`.
  String get labelAr => switch (this) {
    PayrollCurrency.egp => 'ج.م',
    PayrollCurrency.aed => 'د.إ',
  };

  /// `EGP` / «ج.م», `AED` / «د.إ».
  String label(AppLocalizations l10n) => switch (this) {
    PayrollCurrency.egp => l10n.hrPayCurrencySuffix,
    PayrollCurrency.aed => l10n.payrollCurrencyAed,
  };

  /// `1,250 AED` / «1,250 د.إ».
  String amount(AppLocalizations l10n, String value) =>
      l10n.payrollAmount(value, label(l10n));

  /// `AED/h` / «د.إ/س».
  String perHour(AppLocalizations l10n) => l10n.payrollPerHour(label(l10n));

  /// `12.5 AED/h` / «12.5 د.إ/س».
  String hourlyRate(AppLocalizations l10n, String rate) =>
      l10n.payrollHourlyRate(rate, label(l10n));

  /// The CSV header with this currency in every money column.
  String csvHeader(AppLocalizations l10n) => l10n.hrPayCsvHeader.replaceAll(
    '(${l10n.hrPayCurrencySuffix})',
    '(${label(l10n)})',
  );
}
