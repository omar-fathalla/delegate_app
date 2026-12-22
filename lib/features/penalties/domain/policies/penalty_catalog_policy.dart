import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// Who sees the official fines catalog («لائحة المخالفات» / «لائحة الغرامات»).
///
/// Hidden for now from the delegate and the company supervisor
/// ([UserRole.admin]) on the app and the HR web (TAS-1117, user decision
/// 22 Dec 2026). UI only: the `penalty_rules` read rules did not change.
/// To show it again, return true for both roles here.
bool canViewPenaltyCatalog(UserRole role) => switch (role) {
  UserRole.delegate || UserRole.admin => false,
  _ => true,
};
