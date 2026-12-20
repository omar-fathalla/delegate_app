import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/domain/policies/penalty_edit_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TAS-474: a disputed penalty cannot be edited', () {
    expect(canEditPenalty(PenaltyStatus.disputed), isFalse);
  });

  test('every other status still opens the edit screen', () {
    for (final s in PenaltyStatus.values.where(
      (s) => s != PenaltyStatus.disputed,
    )) {
      expect(canEditPenalty(s), isTrue, reason: s.name);
    }
  });
}
