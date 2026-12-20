import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-735 / TAS-738: which `device_unbind_requests` a staff member may list.
///
/// Every request carries `scopeKeys`, written by the server only: one
/// `org:<id>` per chain and one `co:<id>` per company of the delegate, so the
/// admin of any chain and the staff of any company the delegate is in see
/// the request (TAS-738, user decision 2026-12-07). The requests screen and
/// every badge use the same key:
/// - super admin and technical support: every request (no filter);
/// - organization admin: `co:<company>` when they have a company, else
///   `org:<organization>`;
/// - anyone else with a company: `co:<company>`;
/// - nobody else: no query at all ([scopeKey] is null and [isGlobal] false).
class DeviceUnbindRequestsScope {
  /// The `scopeKeys` value to match; null for global staff and for no scope.
  final String? scopeKey;

  /// True for super admin and technical support (no filter).
  final bool isGlobal;

  const DeviceUnbindRequestsScope._(this.scopeKey, {this.isGlobal = false});

  static const String field = 'scopeKeys';

  static String orgKey(String organizationUID) => 'org:$organizationUID';
  static String companyKey(String companyUID) => 'co:$companyUID';

  factory DeviceUnbindRequestsScope.of(Delegate user) =>
      DeviceUnbindRequestsScope.forRole(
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
      return const DeviceUnbindRequestsScope._(null, isGlobal: true);
    }
    if (role == UserRole.organizationAdmin) {
      if (organizationUID.isEmpty)
        return const DeviceUnbindRequestsScope._(null);
      return DeviceUnbindRequestsScope._(
        companyUID.isNotEmpty
            ? companyKey(companyUID)
            : orgKey(organizationUID),
      );
    }
    if (companyUID.isNotEmpty) {
      return DeviceUnbindRequestsScope._(companyKey(companyUID));
    }
    return const DeviceUnbindRequestsScope._(null);
  }

  /// Company staff (a badge with only a company id): `co:<company>`.
  factory DeviceUnbindRequestsScope.company(String companyUID) =>
      companyUID.isEmpty
      ? const DeviceUnbindRequestsScope._(null)
      : DeviceUnbindRequestsScope._(companyKey(companyUID));

  /// False when the user may not list any request.
  bool get hasScope => isGlobal || scopeKey != null;

  /// [query] narrowed to this scope; null when [hasScope] is false.
  Query<Map<String, dynamic>>? apply(Query<Map<String, dynamic>> query) {
    if (isGlobal) return query;
    final key = scopeKey;
    if (key == null) return null;
    return query.where(field, arrayContains: key);
  }

  /// The pending requests of this scope (badges); null without a scope.
  Query<Map<String, dynamic>>? pending(Query<Map<String, dynamic>> query) =>
      apply(query)?.where('status', isEqualTo: 'pending');
}

/// TAS-738: the pending-badge query of [collection] for company staff. A
/// device-change request matches by `co:<company>` (any company of the
/// delegate); every other collection keeps `companyUID == company`.
Query<Map<String, dynamic>> companyPendingBadgeQuery(
  FirebaseFirestore db,
  String collection,
  String companyUID,
) {
  final col = db.collection(collection);
  if (collection == deviceUnbindRequestsCollection) {
    return DeviceUnbindRequestsScope.company(companyUID).pending(col) ??
        col
            .where('companyUID', isEqualTo: companyUID)
            .where('status', isEqualTo: 'pending');
  }
  return col
      .where('companyUID', isEqualTo: companyUID)
      .where('status', isEqualTo: 'pending');
}

const String deviceUnbindRequestsCollection = 'device_unbind_requests';
