import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// Whether [p] is on [delegate] (by id, public id, phone or name).
bool isPenaltyForDelegate(PenaltyEntity p, Delegate delegate) {
  if (p.targetDelegateId != null && p.targetDelegateId!.trim().isNotEmpty) {
    final tid = p.targetDelegateId!.trim();
    if (tid == delegate.uid) return true;
    if (delegate.delegatePublicId.isNotEmpty &&
        tid == delegate.delegatePublicId) {
      return true;
    }

    final cleanTid = tid.replaceAll(RegExp(r'\D'), '');
    final cleanDelPhone = delegate.phoneNumber.replaceAll(RegExp(r'\D'), '');
    if (cleanTid.isNotEmpty && cleanDelPhone.isNotEmpty) {
      if (cleanTid == cleanDelPhone ||
          cleanTid.endsWith(cleanDelPhone) ||
          cleanDelPhone.endsWith(cleanTid)) {
        return true;
      }
    }
  }

  if (p.targetDelegateName != null && p.targetDelegateName!.trim().isNotEmpty) {
    final tName = p.targetDelegateName!.trim().toLowerCase();
    final delName = delegate.fullName.trim().toLowerCase();
    if (tName == delName) return true;

    final combined = '${delegate.firstName} ${delegate.lastName}'
        .trim()
        .toLowerCase();
    if (combined.isNotEmpty && tName == combined) return true;
  }

  return false;
}

/// A confidential penalty is for the staff listed here only; every list,
/// count and action must ask this first (TAS-1177).
bool canViewPenalty(PenaltyEntity p, Delegate user) {
  if (!p.isConfidential) return true;

  // 1. Super Admin, Technical Support, Organization Admin
  if (user.role == UserRole.superAdmin ||
      user.role == UserRole.technicalSupport ||
      user.role == UserRole.organizationAdmin) {
    return true;
  }

  // 2. The Target Delegate himself
  if (user.role == UserRole.delegate) {
    return isPenaltyForDelegate(p, user);
  }

  // 3. The Company Supervisor of that company
  if (user.role == UserRole.admin) {
    final compId = user.companyUID.isNotEmpty
        ? user.companyUID
        : user.organizationUID;
    if (compId.isNotEmpty &&
        (compId == p.companyId ||
            compId.toLowerCase() == p.companyName.toLowerCase())) {
      return true;
    }
  }

  // Strictly hidden from all other roles (Branches Marketing Manager, Marketing, other supervisors, etc.)
  return false;
}
