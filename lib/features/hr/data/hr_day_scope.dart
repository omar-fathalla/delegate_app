// TAS-852: which filter the HR attendance tab's day queries use.
//
// The tab reads three collections for a day (attendance_logs,
// security_audit_logs, approved leave_requests). Each read must carry a
// filter the rules can prove for the signed-in viewer, or the whole query is
// refused (`permission-denied`). A chain admin has an empty companyUID, so
// the old `companyId == ''` query always failed.
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';

/// Why the tab sends no query for the day.
enum HrDayBlockReason {
  /// Super admin / technical support with no company or chain picked: an
  /// unfiltered read of every log is not allowed here.
  pickCompanyOrChain,

  /// The account has no staff attendance read (also a non-staff `self`).
  denied,
}

/// The fields and value of the day queries, or why none is sent.
class HrDayQueryPlan {
  /// `attendance_logs` filter field: `companyId` or `organizationId`.
  final String attendanceField;

  /// `security_audit_logs` and `leave_requests` filter field: `companyUID`
  /// or `organizationUID`.
  final String scopeField;

  /// The company or chain id ('' when [blocked]).
  final String value;

  /// Set when no query may be sent.
  final HrDayBlockReason? blocked;

  const HrDayQueryPlan._({
    this.attendanceField = '',
    this.scopeField = '',
    this.value = '',
    this.blocked,
  });

  const HrDayQueryPlan.blocked(HrDayBlockReason reason)
    : this._(blocked: reason);

  bool get isBlocked => blocked != null;

  @override
  bool operator ==(Object other) =>
      other is HrDayQueryPlan &&
      other.attendanceField == attendanceField &&
      other.scopeField == scopeField &&
      other.value == value &&
      other.blocked == blocked;

  @override
  int get hashCode => Object.hash(attendanceField, scopeField, value, blocked);

  @override
  String toString() =>
      'HrDayQueryPlan($attendanceField/$scopeField=$value, blocked: $blocked)';
}

/// The day queries for [scope]. Only a staff viewer with a company or a chain
/// gets queries (`scope.isStaffViewer`); `global`, `self` and `denied` get a
/// block reason and nothing is read (TAS-852 review: no unfiltered read).
HrDayQueryPlan hrDayQueryPlan(AttendanceViewerScope scope) {
  switch (scope.kind) {
    case AttendanceViewerScopeKind.company:
      if (scope.value.trim().isEmpty) {
        return const HrDayQueryPlan.blocked(HrDayBlockReason.denied);
      }
      return HrDayQueryPlan._(
        attendanceField: 'companyId',
        scopeField: 'companyUID',
        value: scope.value.trim(),
      );
    case AttendanceViewerScopeKind.organization:
      if (scope.value.trim().isEmpty) {
        return const HrDayQueryPlan.blocked(HrDayBlockReason.denied);
      }
      return HrDayQueryPlan._(
        attendanceField: 'organizationId',
        scopeField: 'organizationUID',
        value: scope.value.trim(),
      );
    case AttendanceViewerScopeKind.global:
      return const HrDayQueryPlan.blocked(HrDayBlockReason.pickCompanyOrChain);
    case AttendanceViewerScopeKind.self:
    case AttendanceViewerScopeKind.denied:
      return const HrDayQueryPlan.blocked(HrDayBlockReason.denied);
  }
}

/// The signed-in viewer's scope from the same source the rules read:
/// `users/{auth.uid}` with the token claims as fallback
/// ([staffScopeFromUserDoc]). A failed claims read is a [NetworkFailure]
/// with [kAttendanceViewerClaimsFailedMessage] (retry), not «no permission».
Future<AttendanceViewerScope> resolveHrDayViewerScope({
  required Future<Map<String, dynamic>> Function() readClaims,
  required Future<Map<String, dynamic>?> Function() readUserDoc,
}) async {
  final Map<String, dynamic> claims;
  try {
    claims = await readClaims();
  } catch (_) {
    throw const NetworkFailure(kAttendanceViewerClaimsFailedMessage);
  }
  return staffScopeFromUserDoc(await readUserDoc(), claims);
}
