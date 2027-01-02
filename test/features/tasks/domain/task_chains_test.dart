import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/task_chains.dart';
import 'package:flutter_test/flutter_test.dart';

Delegate _delegate(
  String uid,
  String org, {
  UserRole role = UserRole.delegate,
  DelegateStatus status = DelegateStatus.active,
}) => Delegate(
  uid: uid,
  firstName: 'F',
  middleName: 'M',
  lastName: 'L',
  fullName: uid,
  nationalityID: '12345678901234',
  motherName: 'Mother',
  city: 'City',
  phoneNumber: '+201000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: org,
  organizationName: org,
  companyUID: 'co',
  companyName: 'Co',
  status: status,
  delegatePublicId: uid,
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'system',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

/// TAS-1194: which chains a task goes to, and who works across chains.
void main() {
  final people = [
    _delegate('own', 'fathalla'),
    _delegate('general', 'other'),
    _delegate('general2', 'other'),
    _delegate('refused', 'refusedChain', status: DelegateStatus.rejected),
    _delegate('mk', 'mkChain', role: UserRole.marketing),
  ];
  List<String> chains(String to) =>
      taskChainsFor(senderOrg: 'fathalla', assignedTo: to, delegates: people);

  test('one delegate: that delegate\'s chain only', () {
    expect(chains('own'), ['fathalla']);
    expect(chains('general'), ['other']);
    expect(chains('unknown'), ['fathalla']);
  });

  test('everybody: the sender\'s chain first, then each other chain once', () {
    expect(chains('all'), ['fathalla', 'other']);
    expect(chains('الكل'), ['fathalla', 'other']);
  });

  test('marketing teams stay in the sender\'s chain', () {
    expect(chains('all_branch_marketing'), ['fathalla']);
    expect(chains('all_marketing_promotion'), ['fathalla']);
  });

  test('only company staff with a company work across chains', () {
    final across = {
      for (final r in UserRole.values)
        if (tasksAcrossChains(roleName: r.name, companyId: 'co')) r,
    };
    expect(across, {
      UserRole.admin,
      UserRole.hr,
      UserRole.accountant,
      UserRole.branchesMarketingManager,
    });
    expect(tasksAcrossChains(roleName: 'admin', companyId: ' '), isFalse);
    expect(tasksAcrossChains(roleName: null, companyId: 'co'), isFalse);
  });

  test('a list shows a task with two copies once, in order', () {
    TaskEntity task(String id, String org) => TaskEntity(
      uid: id,
      title: id,
      description: '',
      priority: TaskPriority.medium,
      status: TaskStatus.pending,
      assignedTo: 'all',
      assignedToName: '',
      companyId: 'co',
      createdBy: 'sup',
      createdByName: '',
      dueDate: DateTime(2027),
      createdAt: DateTime(2027),
      organizationId: org,
    );
    final shown = onePerTask([task('a', 'x'), task('a', 'y'), task('b', 'y')]);
    expect(shown.map((t) => '${t.uid}@${t.organizationId}'), ['a@x', 'b@y']);
  });
}
