import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';

/// TAS-1194: staff who work with one company in every chain it is in (the
/// rules let them read and manage that company's tasks in any chain). Chain
/// admins and marketing stay in their own chain.
const _companyWideRoles = {
  UserRole.admin,
  UserRole.hr,
  UserRole.accountant,
  UserRole.branchesMarketingManager,
};

/// Whether this staff member's tasks live in every chain of [companyId].
bool tasksAcrossChains({
  required String? roleName,
  required String companyId,
}) =>
    companyId.trim().isNotEmpty &&
    _companyWideRoles.any((r) => r.name == roleName);

/// The chains a new task is stored in, the sender's own first.
///
/// A delegate reads tasks of their own chain only, and a «الشركات العامة»
/// delegate has no copy in the sender's chain:
///  * one delegate: the chain of the copy in [delegates];
///  * «الكل»: the sender's chain, plus the chain of every delegate who has no
///    copy there.
/// [delegates] holds one copy a person, the one in [senderOrg] when there is
/// one (`GetCompanyDelegatesParams.forStaff`).
List<String> taskChainsFor({
  required String senderOrg,
  required String assignedTo,
  required Iterable<Delegate> delegates,
}) {
  final assigned = assignedTo.trim();
  if (assigned == 'all' || assigned == 'الكل') {
    return {
      senderOrg,
      for (final d in delegates)
        if (d.role == UserRole.delegate &&
            d.status != DelegateStatus.rejected &&
            d.organizationUID.isNotEmpty)
          d.organizationUID,
    }.toList();
  }
  for (final d in delegates) {
    if (d.uid == assigned && d.organizationUID.isNotEmpty) {
      return [d.organizationUID];
    }
  }
  return [senderOrg];
}

/// A list read from several chains holds a task once for each copy. The copies
/// are equal, so the first one stands for the task. Count pages before this.
List<TaskEntity> onePerTask(Iterable<TaskEntity> tasks) {
  final seen = <String>{};
  return [
    for (final t in tasks)
      if (seen.add(t.uid)) t,
  ];
}
