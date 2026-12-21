import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// «المناديب — تعديل وإيقاف» — super-admin and technical support (Mohamed 2026-11-15).
/// The title is `AppLocalizations.adminMenuManageDelegates` (TAS-953).
const manageDelegatesMenuValue = 'manage_delegates';

bool privilegedStaffMenuIncludesManageDelegates(UserRole role) {
  return role == UserRole.superAdmin || role == UserRole.technicalSupport;
}

/// TAS-1003: «المناديب» for a chain admin. Same menu value, so it opens the
/// same [AdminDelegatesScreen], scoped to the chain admin's own chain
/// (`loadCompanyDelegatesFor`). From there the profile and its delete button
/// (`_canDeleteDelegate`, own chain copies only since TAS-667). A chain admin
/// with no chain on the account gets no entry: the list would have no scope.
bool chainAdminMenuIncludesDelegates(Delegate delegate) {
  return delegate.role == UserRole.organizationAdmin &&
      delegate.organizationUID.trim().isNotEmpty;
}
