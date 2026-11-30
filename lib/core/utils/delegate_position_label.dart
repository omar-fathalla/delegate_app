import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Job title shown under a person's name (TAS-404, TAS-433).
///
/// Never the raw enum name ("PROMOTER"). A delegate account is always
/// «مندوب», whatever its `position` (TAS-434: there is no "supervisor
/// delegate"). Only a staff model whose position is supervisor reads «مشرف».
String delegatePositionLabel(
  AppLocalizations l10n, {
  required UserRole role,
  required DelegatePosition position,
}) {
  if (role != UserRole.delegate && position == DelegatePosition.supervisor) {
    return l10n.roleSupervisor;
  }
  return l10n.roleDelegate;
}
