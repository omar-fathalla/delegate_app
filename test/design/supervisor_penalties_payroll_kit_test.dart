import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-605 (TAS-599 group و): penalties, payroll and the security audit stay
/// on the m3 kit. Penalty and payroll deductions are values (Money.deduction:
/// minus sign, neutral colour), never painted with the error colour.
void main() {
  const payroll = 'lib/features/hr/presentation/pages/hr_monthly_payroll_screen.dart';
  const penalties = 'lib/features/penalties/presentation/pages/admin_penalties_list_page.dart';
  const audit = 'lib/features/admin/presentation/pages/anti_fraud_audit_screen.dart';

  for (final path in const [payroll, penalties, audit]) {
    test('${path.split('/').last}: no ChoiceChip, ElevatedButton or Colors shades', () {
      final src = File(path).readAsStringSync();
      expect(src, isNot(contains('ChoiceChip')));
      expect(src, isNot(contains('ElevatedButton')));
      expect(
        RegExp(r'Colors\.(red|green|orange|amber|teal|blue|purple|indigo|white)\b').hasMatch(src),
        isFalse,
      );
      expect(RegExp(r'Color\(0x').hasMatch(src), isFalse);
    });
  }

  test('payroll and penalty amounts use Money.deduction, not a red "-"', () {
    for (final path in const [payroll, penalties]) {
      final src = File(path).readAsStringSync();
      expect(src, contains('Money.deductionEgp('), reason: path);
      expect(src, isNot(contains("'-\${")), reason: path);
    }
    final pen = File(penalties).readAsStringSync();
    expect(pen, isNot(contains("fineAmount.toStringAsFixed(0)} ج.م'")));
  });
}
