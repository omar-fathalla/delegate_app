import 'dart:io';

import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-605 (TAS-599 group و): penalties, payroll and the security audit stay
/// on the m3 kit. Penalty and payroll deductions are values (Money.deduction:
/// minus sign, neutral colour), never painted with the error colour.
void main() {
  const payroll =
      'lib/features/hr/presentation/pages/hr_monthly_payroll_screen.dart';
  const penalties =
      'lib/features/penalties/presentation/pages/admin_penalties_list_page.dart';
  const audit =
      'lib/features/admin/presentation/pages/anti_fraud_audit_screen.dart';

  for (final path in const [payroll, penalties, audit]) {
    test(
      '${path.split('/').last}: no ChoiceChip, ElevatedButton or Colors shades',
      () {
        final src = File(path).readAsStringSync();
        expect(src, isNot(contains('ChoiceChip')));
        expect(src, isNot(contains('ElevatedButton')));
        expect(
          RegExp(
            r'Colors\.(red|green|orange|amber|teal|blue|purple|indigo|white)\b',
          ).hasMatch(src),
          isFalse,
        );
        expect(RegExp(r'Color\(0x').hasMatch(src), isFalse);
      },
    );
  }

  test('payroll and penalty amounts use Money.deduction, not a red "-"', () {
    for (final path in const [payroll, penalties]) {
      final src = File(path).readAsStringSync();
      expect(src, contains('Money.deduction'), reason: path);
      expect(src, isNot(contains("'-\${")), reason: path);
    }
    final pen = File(penalties).readAsStringSync();
    expect(pen, isNot(contains("fineAmount.toStringAsFixed(0)} ج.م'")));
  });

  // Grok TAS-605 note 3: call, edit and delete on the penalty card share one
  // style (TAS-384), no hand-made alpha containers.
  test('penalty card icon buttons are all filled, no alpha backgrounds', () {
    final pen = File(penalties).readAsStringSync();
    expect(pen, isNot(contains('secondary.withValues(alpha: 0.1)')));
    expect(
      pen,
      isNot(
        contains(
          'primary.withValues(alpha: 0.1),\n                        foregroundColor',
        ),
      ),
    );
  });

  // Grok TAS-605 note 1: «−» only when payroll deducts the penalty.
  group('penaltyAmountLabel', () {
    PenaltyEntity penalty(PenaltyStatus status) => PenaltyEntity(
      penaltyId: 'p',
      companyId: 'c',
      companyName: 'C',
      createdById: 'u',
      createdByName: 'U',
      title: 't',
      category: ViolationCategory.dataMissing,
      incidentDescription: '',
      fineAmount: 50,
      currency: 'EGP',
      status: status,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      evidenceFiles: const [],
    );

    test('issued, acknowledged and deducted carry the minus sign', () {
      for (final s in [
        PenaltyStatus.issued,
        PenaltyStatus.acknowledged,
        PenaltyStatus.deducted,
      ]) {
        expect(
          penaltyAmountLabel(penalty(s)),
          contains('\u2212'),
          reason: '$s',
        );
      }
    });

    test('pending, rejected, disputed and cancelled show the plain amount', () {
      for (final s in [
        PenaltyStatus.pendingBranchesMarketing,
        PenaltyStatus.pendingGeneralManager,
        PenaltyStatus.rejectedByBranchesMarketing,
        PenaltyStatus.rejectedByGeneralManager,
        PenaltyStatus.disputed,
        PenaltyStatus.cancelled,
      ]) {
        expect(penaltyAmountLabel(penalty(s)), '50.00 ج.م', reason: '$s');
      }
    });
  });
}
