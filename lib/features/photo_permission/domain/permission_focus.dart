import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';

/// TAS-584: a screen opened from a push on one request shows that request
/// first. Returns [list] unchanged when [focusId] is empty or not in it.
List<PhotoPermission> focusPermissionFirst(
  List<PhotoPermission> list,
  String? focusId,
) {
  if (focusId == null || focusId.isEmpty) return list;
  final i = list.indexWhere((p) => p.uid == focusId);
  if (i <= 0) return list;
  return [list[i], ...list.sublist(0, i), ...list.sublist(i + 1)];
}

/// The status filter a permission falls in on the permission screens:
/// `pending`, `active` (approved and not ended), or `expired` (rejected,
/// ended, or switched off). Same tests the screens' lists use.
String permissionStatusFilter(PhotoPermission p, DateTime now) {
  final todayStart = DateTime(now.year, now.month, now.day);
  final status = p.status.toLowerCase();
  if (status == 'pending') return 'pending';
  if (status == 'rejected' ||
      p.endDate.isBefore(todayStart) ||
      p.isSupervisorEnabled == false) {
    return 'expired';
  }
  return 'active';
}
