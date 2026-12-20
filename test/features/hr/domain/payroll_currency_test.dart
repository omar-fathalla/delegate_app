import 'package:delegate_app/features/hr/data/models/company_payroll_config_model.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-733: payroll shows the company's currency; EGP stays the default.
void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  test('missing or unknown currency is EGP (existing companies unchanged)', () {
    expect(PayrollCurrency.fromCode(null), PayrollCurrency.egp);
    expect(PayrollCurrency.fromCode('SAR'), PayrollCurrency.egp);
    expect(PayrollCurrency.fromCode(' aed '), PayrollCurrency.aed);
    final cfg = CompanyPayrollConfigModel.fromMap(const {}, 'co');
    expect(cfg.currency, PayrollCurrency.egp);
  });

  test('config reads currency, and toMap never writes it', () {
    final cfg = CompanyPayrollConfigModel.fromMap(const {
      'currency': 'AED',
    }, 'co');
    expect(cfg.currency, PayrollCurrency.aed);
    expect(cfg.toMap().containsKey('currency'), isFalse);
  });

  test('EGP labels are the same text as before', () {
    const c = PayrollCurrency.egp;
    expect(c.amount(en, '1200'), en.amountEgp('1200'));
    expect(c.amount(ar, '1200'), ar.amountEgp('1200'));
    expect(c.hourlyRate(en, '12.5'), en.hrPayHourlyRateValue('12.5'));
    expect(c.hourlyRate(ar, '12.5'), ar.hrPayHourlyRateValue('12.5'));
    expect(c.perHour(en), en.hrPayPerHourSuffix);
    expect(c.perHour(ar), ar.hrPayPerHourSuffix);
    expect(c.csvHeader(en), en.hrPayCsvHeader);
    expect(c.csvHeader(ar), ar.hrPayCsvHeader);
  });

  test('AED labels in English and Arabic', () {
    const c = PayrollCurrency.aed;
    expect(c.amount(en, '1200'), '1200 AED');
    expect(c.amount(ar, '1200'), '1200 د.إ');
    expect(c.hourlyRate(en, '12.5'), '12.5 AED/h');
    expect(c.perHour(ar), 'د.إ/س');
    expect(c.csvHeader(en), contains('Net payout (AED)'));
    expect(c.csvHeader(en), isNot(contains('EGP')));
    expect(c.csvHeader(ar), isNot(contains('ج.م')));
  });
}
