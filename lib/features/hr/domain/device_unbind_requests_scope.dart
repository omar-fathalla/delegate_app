import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-735: which `device_unbind_requests` a staff member may list.
///
/// The requests screen and the menu badge use the same scope, so they never
/// disagree again (the screen used to filter by `companyUID` for everyone,
/// which an organization admin without a company could not read):
/// - super admin and technical support: every request (no filter);
/// - organization admin: their organization, and their company if they have
///   one (the rules' `canReadOrgAdminRequestInOwnOrg`);
/// - anyone else with a company: their company;
/// - nobody else: no query at all ([filters] is null).
class DeviceUnbindRequestsScope {
  /// Field/value equality filters; null when the user has no scope.
  final List<MapEntry<String, String>>? filters;

  const DeviceUnbindRequestsScope._(this.filters);

  factory DeviceUnbindRequestsScope.of(Delegate user) => DeviceUnbindRequestsScope.forRole(
        role: user.role,
        organizationUID: user.organizationUID,
        companyUID: user.companyUID,
      );

  factory DeviceUnbindRequestsScope.forRole({
    required UserRole role,
    required String organizationUID,
    required String companyUID,
  }) {
    if (role == UserRole.superAdmin || role == UserRole.technicalSupport) {
      return const DeviceUnbindRequestsScope._([]);
    }
    if (role == UserRole.organizationAdmin) {
      if (organizationUID.isEmpty) return const DeviceUnbindRequestsScope._(null);
      return DeviceUnbindRequestsScope._([
        MapEntry('organizationUID', organizationUID),
        if (companyUID.isNotEmpty) MapEntry('companyUID', companyUID),
      ]);
    }
    if (companyUID.isNotEmpty) {
      return DeviceUnbindRequestsScope._([MapEntry('companyUID', companyUID)]);
    }
    return const DeviceUnbindRequestsScope._(null);
  }

  /// False when the user may not list any request.
  bool get hasScope => filters != null;

  /// [query] narrowed to this scope; null when [hasScope] is false.
  Query<Map<String, dynamic>>? apply(Query<Map<String, dynamic>> query) {
    final f = filters;
    if (f == null) return null;
    var q = query;
    for (final e in f) {
      q = q.where(e.key, isEqualTo: e.value);
    }
    return q;
  }
}
