import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// Where a tapped push (system or local) opens (TAS-584).
///
/// [push] is true for screens the user should be able to leave with "back"
/// to their home (photo permissions); tasks keep `go` as before.
class PushTarget {
  final String location;
  final Object? extra;
  final bool push;

  /// TAS-597: the permission read timed out, so the capture screen opens
  /// without it; the app tells the delegate to pick it from the list.
  final bool permissionNotLoaded;

  const PushTarget(
    this.location, {
    this.extra,
    this.push = false,
    this.permissionNotLoaded = false,
  });

  @override
  String toString() => 'PushTarget($location, push: $push)';
}

/// Arguments for `/photo-permissions/delegate` when a push opens one
/// approved permission straight in the capture screen.
class DelegateCameraArgs {
  final Delegate delegate;
  final PhotoPermission? initialPermission;

  const DelegateCameraArgs(this.delegate, {this.initialPermission});
}

/// A push data value, or null when it is missing, empty or the text "null"
/// (the old local payload wrote `${data['taskId']}` even when absent).
String? pushValue(Map<String, dynamic> data, String key) {
  final raw = data[key];
  if (raw == null) return null;
  final value = raw.toString().trim();
  if (value.isEmpty || value == 'null') return null;
  return value;
}

/// TAS-532: the chain a task link names (`?org=`), or null when it is
/// missing, empty, the text "null", or not a single path segment.
String? taskOrgParam(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty || value == 'null' || value.contains('/')) return null;
  return value;
}

/// TAS-532: `/tasks/<id>`, with `?org=<chain>` when [org] is a usable chain
/// id ([taskOrgParam]), so the loader reads the task from its own chain.
String taskLocation(String taskId, {String? org}) {
  final chain = taskOrgParam(org);
  return Uri(
    path: '/tasks/$taskId',
    queryParameters: chain == null ? null : {'org': chain},
  ).toString();
}

/// Roles that receive a new-request alert and review requests on the
/// marketing permissions screen (same screen each role opens today:
/// admin_main_screen.dart).
const Set<UserRole> _marketingScreenRoles = {
  UserRole.organizationAdmin,
  UserRole.branchesMarketingManager,
  UserRole.marketing,
  UserRole.marketingPromotion,
  UserRole.technicalSupport,
};

/// Whether a photo-permission alert can open a screen for [role] at all
/// (super admin, HR and accountant have none: the in-app list hides the
/// «عرض الطلب» button for them).
bool roleOpensPhotoRequest(UserRole? role) =>
    role == UserRole.delegate ||
    role == UserRole.admin ||
    _marketingScreenRoles.contains(role);

/// True when a delegate's `photo_permission` push needs the permission doc
/// read first (only an approved permission running today opens a screen).
bool pushNeedsPermission(Map<String, dynamic> data, Delegate? viewer) =>
    viewer?.role == UserRole.delegate &&
    pushValue(data, 'taskId') == null &&
    pushValue(data, 'type') == 'photo_permission' &&
    pushValue(data, 'permissionId') != null;

/// Whether [p] is approved, enabled, and running on [now]'s day: the same
/// test the capture screen uses to list a permission
/// (PhotoPermissionRemoteDataSource.getActivePermissions).
bool isPermissionRunningToday(PhotoPermission p, DateTime now) {
  final todayStart = DateTime(now.year, now.month, now.day);
  final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
  return p.status.toLowerCase() == 'approved' &&
      p.isSupervisorEnabled != false &&
      !p.startDate.isAfter(todayEnd) &&
      !p.endDate.isBefore(todayStart);
}

/// The screen a tapped push opens, or null to stay where the app is.
///
/// * `taskId` → `/tasks/<id>?org=<organizationId>` ([taskLocation]; no
///   `org` when the push has none, TAS-532).
/// * `help_video` → «شرح التطبيق» for a delegate or a company supervisor.
/// * `photo_permission` with a `permissionId`, by the signed-in [viewer]'s
///   role: company admin → supervisor list; chain admin, marketing roles and
///   technical support → marketing list; a delegate → the capture screen on
///   that permission when [permission] is approved, running today and in
///   the delegate's current chain.
///   Super admin, HR, accountant, or no viewer → null.
PushTarget? pushTargetFor(
  Map<String, dynamic> data, {
  Delegate? viewer,
  PhotoPermission? permission,
  DateTime? now,
}) {
  final taskId = pushValue(data, 'taskId');
  if (taskId != null) {
    return PushTarget(
      taskLocation(taskId, org: pushValue(data, 'organizationId')),
    );
  }

  // TAS-1106: «شرح التطبيق» and, when the push names one, its video.
  if (pushValue(data, 'type') == 'help_video') {
    if (viewer == null || HelpAudience.of(viewer.role) == null) return null;
    final videoId = pushValue(data, 'videoId');
    return PushTarget(
      Uri(
        path: '/help-videos',
        queryParameters: videoId == null ? null : {'video': videoId},
      ).toString(),
      extra: viewer,
      push: true,
    );
  }

  if (pushValue(data, 'type') != 'photo_permission') return null;
  final permissionId = pushValue(data, 'permissionId');
  if (permissionId == null || viewer == null) return null;
  final query = Uri(queryParameters: {'permissionId': permissionId}).query;

  final role = viewer.role;
  if (role == UserRole.admin) {
    return PushTarget(
      '/photo-permissions/supervisor?$query',
      extra: viewer,
      push: true,
    );
  }
  if (_marketingScreenRoles.contains(role)) {
    return PushTarget(
      '/photo-permissions/marketing?$query',
      extra: viewer,
      push: true,
    );
  }
  if (role == UserRole.delegate) {
    if (permission == null || permission.uid != permissionId) return null;
    // The capture screen lists the selected chain's permissions; a
    // permission of another chain stays on home (the alert is in the list).
    if (permission.organizationUID != viewer.organizationUID) return null;
    if (!isPermissionRunningToday(permission, now ?? DateTime.now())) {
      return null;
    }
    return PushTarget(
      '/photo-permissions/delegate',
      extra: DelegateCameraArgs(viewer, initialPermission: permission),
      push: true,
    );
  }
  return null;
}
