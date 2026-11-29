import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/permission_focus.dart';
import 'package:flutter_test/flutter_test.dart';

PhotoPermission _p(
  String id, {
  String status = 'approved',
  DateTime? end,
  bool enabled = true,
}) => PhotoPermission(
  uid: id,
  organizationUID: 'org',
  companyUID: 'co',
  companyName: 'Co',
  branchIds: const [],
  branchNames: const [],
  startDate: DateTime(2026, 11, 1),
  endDate: end ?? DateTime(2026, 12, 1),
  status: status,
  requestedBy: 'u',
  createdAt: DateTime(2026, 11, 1),
  updatedAt: DateTime(2026, 11, 1),
  isSupervisorEnabled: enabled,
);

void main() {
  final list = [_p('a'), _p('b'), _p('c')];

  test('the focused request moves first, the rest keep their order', () {
    expect(focusPermissionFirst(list, 'c').map((p) => p.uid), ['c', 'a', 'b']);
    expect(focusPermissionFirst(list, 'b').map((p) => p.uid), ['b', 'a', 'c']);
  });

  test('no focus, already first, or not in the list: unchanged', () {
    expect(focusPermissionFirst(list, null), same(list));
    expect(focusPermissionFirst(list, ''), same(list));
    expect(focusPermissionFirst(list, 'a'), same(list));
    expect(focusPermissionFirst(list, 'zz'), same(list));
  });

  test('status filter matches the screens\' lists', () {
    final now = DateTime(2026, 11, 29, 12);
    expect(permissionStatusFilter(_p('x', status: 'pending'), now), 'pending');
    expect(permissionStatusFilter(_p('x'), now), 'active');
    expect(permissionStatusFilter(_p('x', status: 'rejected'), now), 'expired');
    expect(
      permissionStatusFilter(_p('x', end: DateTime(2026, 11, 28)), now),
      'expired',
    );
    expect(permissionStatusFilter(_p('x', enabled: false), now), 'expired');
  });
}
