import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/core/design/money.dart';

void main() {
  test('formats piastres with grouping and two decimals', () {
    expect(Money.amount(0), '0.00');
    expect(Money.amount(5), '0.05');
    expect(Money.amount(125050), '1,250.50');
    expect(Money.amount(-100000000), '-1,000,000.00');
    expect(Money.format(4550), '45.50 ج.م');
  });

  test('formats quantities without trailing zeros', () {
    expect(Money.qty(2), '2');
    expect(Money.qty(1.25), '1.25');
    expect(Money.qty(0.5), '0.5');
  });

  // TAS-357: display helper for amounts still stored as double pounds.
  test('formatEgp rounds once to piastres and shows two decimals', () {
    expect(Money.formatEgp(0), '0.00 ج.م');
    expect(Money.formatEgp(5000), '5,000.00 ج.م');
    expect(Money.formatEgp(1250.5), '1,250.50 ج.م');
    expect(Money.formatEgp(0.1 + 0.2), '0.30 ج.م');
    expect(Money.formatEgp(-75), '-75.00 ج.م');
  });

  // TAS-605: deductions are values with a minus sign, LTR-isolated.
  test('deduction shows a minus sign inside an LTR isolate', () {
    expect(Money.deduction(5000), '\u2066\u221250.00\u2069 ج.م');
    expect(Money.deduction(-5000), '\u2066\u221250.00\u2069 ج.م');
    expect(Money.deduction(0), '0.00 ج.م');
    expect(Money.deductionEgp(1250.5), '\u2066\u22121,250.50\u2069 ج.م');
    expect(Money.deductionEgp(0.1 + 0.2), '\u2066\u22120.30\u2069 ج.م');
  });

  // TAS-605 (Grok note 2): payroll shows whole pounds everywhere.
  test('deductionWholeEgp rounds to whole pounds with a minus sign', () {
    expect(Money.deductionWholeEgp(50.4), '\u2066\u221250\u2069 ج.م');
    expect(Money.deductionWholeEgp(-1234.6), '\u2066\u22121,235\u2069 ج.م');
    expect(Money.deductionWholeEgp(0.4), '0 ج.م');
  });
}
