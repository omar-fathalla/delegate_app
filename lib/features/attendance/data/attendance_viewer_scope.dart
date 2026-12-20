import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/core/error/failures.dart';

/// Which `attendance_logs` filter makes a staff member's read of another
/// delegate's attendance provable by the security rules (TAS-689).
///
/// Firestore checks a query against the rules before it runs. The staff read
/// rule (`staffAttendanceTenantOk` in firestore.rules) allows company roles
/// only for logs of their company and chain roles only for logs of their
/// chain, so a query on `delegateId` alone is refused whole
/// (`permission-denied`), even when every matching log is in scope.
enum AttendanceViewerScopeKind {
  /// The delegate reading their own attendance, or no staff account: the
  /// query stays as it was (delegate rules decide).
  self,

  /// Super admin / technical support: every log, no filter.
  global,

  /// Company role with a company: `companyId == value`.
  company,

  /// Chain role (or branches marketing without a company): `organizationId
  /// == value`.
  organization,

  /// A staff account the rules give no attendance read: the query is not
  /// sent, the screen shows an error.
  denied,
}

class AttendanceViewerScope {
  final AttendanceViewerScopeKind kind;

  /// The company or chain id for [AttendanceViewerScopeKind.company] /
  /// [AttendanceViewerScopeKind.organization], '' otherwise.
  final String value;

  const AttendanceViewerScope._(this.kind, [this.value = '']);

  static const self = AttendanceViewerScope._(AttendanceViewerScopeKind.self);
  static const global = AttendanceViewerScope._(
    AttendanceViewerScopeKind.global,
  );
  static const denied = AttendanceViewerScope._(
    AttendanceViewerScopeKind.denied,
  );
  const AttendanceViewerScope.company(String companyId)
    : this._(AttendanceViewerScopeKind.company, companyId);
  const AttendanceViewerScope.organization(String organizationId)
    : this._(AttendanceViewerScopeKind.organization, organizationId);

  /// A staff member reading someone else's attendance: errors must reach
  /// the screen instead of turning into an empty list.
  bool get isStaffViewer =>
      kind != AttendanceViewerScopeKind.self &&
      kind != AttendanceViewerScopeKind.global;

  /// Adds the scope's equality filter to [query]. Throws a [ServerFailure]
  /// for [AttendanceViewerScopeKind.denied].
  Query<Map<String, dynamic>> apply(Query<Map<String, dynamic>> query) {
    switch (kind) {
      case AttendanceViewerScopeKind.self:
      case AttendanceViewerScopeKind.global:
        return query;
      case AttendanceViewerScopeKind.company:
        return query.where('companyId', isEqualTo: value);
      case AttendanceViewerScopeKind.organization:
        return query.where('organizationId', isEqualTo: value);
      case AttendanceViewerScopeKind.denied:
        throw const ServerFailure(kAttendanceViewerDeniedMessage);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AttendanceViewerScope &&
      other.kind == kind &&
      other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);

  @override
  String toString() => 'AttendanceViewerScope($kind, $value)';
}

const String kAttendanceViewerDeniedMessage =
    'حسابك مالوش صلاحية يشوف حضور المندوب ده.';

/// Reading the viewer's token claims failed (network / token refresh): the
/// screen offers a retry instead of a permission error (TAS-689 review).
const String kAttendanceViewerClaimsFailedMessage =
    'تعذّر التحقق من حسابك. اتأكد من الإنترنت وجرّب تاني.';

// Same lists as firestore.rules (superAdminRoleList, techRoleList,
// staffRoleListCompany, staffRoleListOrg, branchesMarketingRoles). Keep them
// in step: a role missing here gets `denied`, a role missing there gets
// permission-denied.
const Set<String> _globalRoles = {
  'super-admin',
  'super_admin',
  'superadmin',
  'superAdmin',
  'Super-Admin',
  'SUPER_ADMIN',
  'technical_support',
  'technical-support',
  'technicalSupport',
  'technicalsupport',
  'tech_support',
  'techsupport',
};

const Set<String> _companyRoles = {
  'company-admin',
  'company_admin',
  'companyadmin',
  'admin',
  'supervisor',
  'company_supervisor',
  'hr',
  'company-hr',
  'company_hr',
  'human_resources',
  'accountant',
  'accounting',
  'account_admin',
  ..._branchesMarketingRoles,
};

const Set<String> _orgRoles = {
  'organization-admin',
  'organization_admin',
  'organizationadmin',
  'organizationAdmin',
  'marketing',
  'marketing_promotion',
  'marketingpromotion',
  'marketingPromotion',
};

const Set<String> _branchesMarketingRoles = {
  'branches_marketing',
  'branches-marketing',
  'branches_marketing_manager',
  'branches-marketing-manager',
  'branchesmarketingmanager',
  'branchesMarketingManager',
};

/// The role sets above keyed by the firestore.rules function they copy;
/// `attendance_viewer_scope_test.dart` compares them with the rules file so a
/// role added on one side only breaks CI (TAS-689 review).
@visibleForTesting
const Map<String, Set<String>> attendanceViewerRoleSetsByRulesFunction = {
  'superAdminRoleList+techRoleList': _globalRoles,
  'staffRoleListCompany': _companyRoles,
  'staffRoleListOrg': _orgRoles,
  'branchesMarketingRoles': _branchesMarketingRoles,
};

/// The filter for a staff member ([role], [companyUID], [organizationUID]
/// from `users/{auth.uid}`, claims as fallback) reading another delegate's
/// attendance. Follows the branches of `staffAttendanceTenantOk`:
/// global → none; company role + company → company; chain role + chain →
/// chain; branches marketing without a company + chain → chain; else denied.
AttendanceViewerScope resolveAttendanceViewerScope({
  required String role,
  required String companyUID,
  required String organizationUID,
}) {
  final r = role.trim();
  final co = companyUID.trim();
  final org = organizationUID.trim();
  if (_globalRoles.contains(r)) return AttendanceViewerScope.global;
  if (co.isNotEmpty && _companyRoles.contains(r)) {
    return AttendanceViewerScope.company(co);
  }
  if (org.isNotEmpty && _orgRoles.contains(r)) {
    return AttendanceViewerScope.organization(org);
  }
  if (org.isNotEmpty && co.isEmpty && _branchesMarketingRoles.contains(r)) {
    return AttendanceViewerScope.organization(org);
  }
  return AttendanceViewerScope.denied;
}

/// The staff scope of the signed-in account from its `users/{uid}` doc
/// ([userDoc]) with the token [claims] as fallback: the same source the
/// rules read (`users/$(request.auth.uid)`). No doc, no role, or role
/// `delegate` is [AttendanceViewerScope.denied]. Shared by the attendance
/// history (TAS-689) and the HR attendance tab (TAS-852).
AttendanceViewerScope staffScopeFromUserDoc(
  Map<String, dynamic>? userDoc,
  Map<String, dynamic> claims,
) {
  final role = (userDoc?['role'] as String?)?.trim() ?? '';
  if (userDoc == null || role.isEmpty || role == 'delegate') {
    return AttendanceViewerScope.denied;
  }
  String pick(String field, String claim) {
    final v = userDoc[field];
    if (v is String && v.trim().isNotEmpty) return v.trim();
    final c = claims[claim];
    return c is String ? c.trim() : '';
  }

  return resolveAttendanceViewerScope(
    role: role,
    companyUID: pick('companyUID', 'companyId'),
    organizationUID: pick('organizationUID', 'orgId'),
  );
}
