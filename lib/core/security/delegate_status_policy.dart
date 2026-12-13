/// Firestore-aligned guards for delegate status changes (Mohamed 2026-11-15).
library;

import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// `statusReason` the server writes when a supervisor's new ID card sends the
/// delegate to review (`SUPERVISOR_ID_REUPLOAD_REASON` in functions).
const String kSupervisorIdReuploadReason = 'supervisor_id_reupload';

bool _isCompanySupervisorOf({
  required Delegate target,
  required UserRole? viewerRole,
  required String viewerUid,
  required String? viewerCompanyUID,
  required bool viewerIsDocApprover,
}) {
  if (viewerUid == target.uid) return false;
  if (viewerRole != UserRole.admin) return false;
  if (viewerIsDocApprover) return false;
  final company = (viewerCompanyUID ?? '').trim();
  return company.isNotEmpty && company == target.companyUID;
}

bool _pendingForSupervisorIdReupload(Delegate target) =>
    target.status == DelegateStatus.pending &&
    target.statusReason == kSupervisorIdReuploadReason;

/// Company supervisor ([UserRole.admin] without company-admin approver path)
/// replaces a delegate's document through the server callable
/// `supervisorReuploadDelegateDocument`. Since TAS-373 only an ID card sends
/// the delegate back to review ([supervisorReuploadSendsDelegateToReview]).
///
/// TAS-771: the callable also takes an ID card (front or back) while the
/// delegate is `pending` because of an earlier supervisor ID upload (the back
/// after the front, or a new card after a rejection), the same rule as
/// `decideSupervisorDocReupload` on the server.
bool shouldSupervisorMarkDelegatePendingOnDocReplace({
  required Delegate target,
  required UserRole? viewerRole,
  required String viewerUid,
  required String? viewerCompanyUID,
  required bool viewerIsDocApprover,
  required String docType,
}) {
  if (!_isCompanySupervisorOf(
    target: target,
    viewerRole: viewerRole,
    viewerUid: viewerUid,
    viewerCompanyUID: viewerCompanyUID,
    viewerIsDocApprover: viewerIsDocApprover,
  )) {
    return false;
  }
  if (target.status == DelegateStatus.active) return true;
  return _pendingForSupervisorIdReupload(target) &&
      supervisorReuploadSendsDelegateToReview(docType);
}

/// TAS-771: a supervisor may not change the personal photo or the payment
/// receipt while the delegate waits for review of a new ID card (the server
/// refuses it). The screen says so before uploading anything.
bool supervisorDocReplaceBlockedDuringIdReview({
  required Delegate target,
  required UserRole? viewerRole,
  required String viewerUid,
  required String? viewerCompanyUID,
  required bool viewerIsDocApprover,
  required String docType,
}) =>
    _isCompanySupervisorOf(
      target: target,
      viewerRole: viewerRole,
      viewerUid: viewerUid,
      viewerCompanyUID: viewerCompanyUID,
      viewerIsDocApprover: viewerIsDocApprover,
    ) &&
    _pendingForSupervisorIdReupload(target) &&
    !supervisorReuploadSendsDelegateToReview(docType);

/// TAS-373 (user decision 2026-11-27): a new ID card (front or back) sends
/// the delegate back to `pending` until an admin approves it; a new personal
/// photo or payment receipt keeps the delegate `active`.
bool supervisorReuploadSendsDelegateToReview(String docType) =>
    docType == 'nationalIdFront' || docType == 'nationalIdBack';

/// Only global roles may change status away from suspended (rules mirror).
bool canClientLiftSuspendedDelegateStatus(UserRole? role) {
  return role == UserRole.superAdmin || role == UserRole.technicalSupport;
}

/// `statusReason` values whose suspension is a real admin suspension the
/// chain admin may lift through `setDelegateHold` (TAS-721). In authoritative
/// mode `statusReason` is the highest-priority hold and `admin_suspend` comes
/// first, so `admin_suspend` here means the hold is on the delegate. Legacy
/// `suspend` / `manual` seed an `admin_suspend` without a backfill note.
/// Anything else (billing_cycle_reset, subscription_expired, an empty or
/// unknown reason, which the server seeds as `backfill_unknown` / `backfill:*`)
/// is not the chain admin's to lift from the app. Known gap: once any
/// authoritative hold write saves a `backfill_*` seed, `statusReason` reads
/// `admin_suspend` and the button shows; the server still refuses with
/// `seeded_hold_not_allowed` and the app shows its message. The delegate
/// entity has no `holds` map to tell the two apart.
const Set<String> chainAdminLiftableStatusReasons = {
  'admin_suspend',
  'suspend',
  'manual',
};

/// TAS-721 (user decision 2026-12-10): the chain admin lifts an admin
/// suspension on a delegate of their chain from the app. Scope (own chain) is
/// `canSetDelegateHold`; this only checks the suspension reason.
bool canChainAdminLiftAdminSuspend({
  required UserRole? viewerRole,
  required String? statusReason,
}) {
  if (viewerRole != UserRole.organizationAdmin) return false;
  final reason = (statusReason ?? '').trim().toLowerCase().replaceAll('-', '_');
  return chainAdminLiftableStatusReasons.contains(reason);
}

/// Mirrors delegate hold pill visibility in admin delegates list.
bool delegateHoldShowsReactivate({
  required bool canSetHold,
  required bool delegateSuspended,
  required UserRole? viewerRole,
  String? statusReason,
}) {
  return canSetHold &&
      (!delegateSuspended ||
          canClientLiftSuspendedDelegateStatus(viewerRole) ||
          canChainAdminLiftAdminSuspend(
            viewerRole: viewerRole,
            statusReason: statusReason,
          ));
}

bool _isSupervisorFirestoreRole(String role) {
  final norm = role
      .trim()
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(' ', '_');
  return norm == 'supervisor' || norm == 'company_supervisor';
}

/// Unpaid [new_delegate] cancel: createdBy, supervisor, or global staff.
bool canCancelUnpaidNewDelegateRequest({
  required String requestType,
  required String? paymentStatus,
  required String callerUid,
  required String? createdBy,
  required String? supervisorUid,
  required String? callerFirestoreRole,
  required String? callerCompanyUID,
  required String? requestCompanyUID,
  UserRole? callerMappedRole,
}) {
  if (requestType != 'new_delegate') return true;
  if ((paymentStatus ?? '').trim().toLowerCase() == 'paid') return false;
  if (callerMappedRole == UserRole.superAdmin ||
      callerMappedRole == UserRole.technicalSupport) {
    return true;
  }
  if (callerUid == (createdBy ?? '').trim()) return true;
  if (callerUid == (supervisorUid ?? '').trim()) return true;
  final role = callerFirestoreRole ?? '';
  if (!_isSupervisorFirestoreRole(role)) return false;
  final co = (callerCompanyUID ?? '').trim();
  final reqCo = (requestCompanyUID ?? '').trim();
  return co.isNotEmpty && co == reqCo;
}
