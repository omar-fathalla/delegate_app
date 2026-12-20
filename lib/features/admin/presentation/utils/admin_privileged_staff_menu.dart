import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// «المناديب — تعديل وإيقاف» — super-admin and technical support (Mohamed 2026-11-15).
/// The title is `AppLocalizations.adminMenuManageDelegates` (TAS-953).
const manageDelegatesMenuValue = 'manage_delegates';

bool privilegedStaffMenuIncludesManageDelegates(UserRole role) {
  return role == UserRole.superAdmin || role == UserRole.technicalSupport;
}
