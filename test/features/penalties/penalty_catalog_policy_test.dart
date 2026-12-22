import 'package:delegate_app/features/penalties/domain/policies/penalty_catalog_policy.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TAS-1117: only the delegate and the company supervisor lose it', () {
    expect(UserRole.values.where((r) => !canViewPenaltyCatalog(r)), [
      UserRole.delegate,
      UserRole.admin,
    ]);
  });
}
