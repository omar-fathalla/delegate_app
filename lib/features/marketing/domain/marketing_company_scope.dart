import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-484 (user decision 2026-11-29): a marketing account bound to a company
/// reads its own company's delegates only. The Firestore rules deny a
/// chain-wide delegates query for it, so every marketing delegates query asks
/// this first.
///
/// Returns the company the signed-in user's delegate queries must stay on, or
/// null when the user may query the whole chain (super admin, technical
/// support, chain admin, or any account without a companyUID).
String? marketingCompanyScope(Delegate? user) {
  if (user == null) return null;
  final companyUID = user.companyUID.trim();
  if (companyUID.isEmpty) return null;
  switch (user.role) {
    case UserRole.superAdmin:
    case UserRole.technicalSupport:
    case UserRole.organizationAdmin:
      return null;
    default:
      return companyUID;
  }
}

/// Which company a delegates query targets.
class DelegateQueryTarget {
  /// null means the whole chain.
  final String? companyUID;

  /// True when the screen asked for another company than the user's own:
  /// the rules would deny it, so nothing is queried and the list is empty.
  final bool blocked;

  const DelegateQueryTarget._(this.companyUID, this.blocked);

  /// [requested]: the company the screen asked for (null = whole chain).
  /// [scope]: [marketingCompanyScope] of the signed-in user.
  factory DelegateQueryTarget.resolve({String? requested, String? scope}) {
    final req = (requested ?? '').trim();
    final own = (scope ?? '').trim();
    if (own.isEmpty) {
      return DelegateQueryTarget._(req.isEmpty ? null : req, false);
    }
    if (req.isEmpty || req == own) return DelegateQueryTarget._(own, false);
    return DelegateQueryTarget._(own, true);
  }
}
