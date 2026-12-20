/// TAS-800: integrity score of one delegate's day in the supervisor's
/// attendance tab.
///
/// Before, any `security_audit_logs` entry of the day (a confirmed geofence
/// breach written by tracking, a login from an unbound phone, an admin
/// action) turned the delegate into «Fake GPS 15%». Only a real spoofed
/// location is a Fake GPS violation now; the other kinds are warnings, and a
/// geofence breach only counts inside the attendance window.
library;

import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';

/// What a `security_audit_logs` entry means for the attendance tab.
enum AuditLogKind {
  /// A spoofed location: `fake_gps` attempt, `isMocked`, or tracking's
  /// `mock_location_detected_during_tracking`.
  fakeGps,

  /// Tracking's `confirmed_geofence_breach_after_grace`.
  geofenceBreach,

  /// `unauthorized_device_mismatch` (login from a phone that is not bound).
  unauthorizedDevice,

  /// Anything else (admin actions, tracking toggles): no effect on the score.
  other,
}

AuditLogKind classifyAuditLog(Map<String, dynamic> log) {
  final violationType = (log['violationType'] ?? '').toString();
  final action = (log['action'] ?? '').toString();
  final type = (log['type'] ?? '').toString();
  if (violationType == 'fake_gps' ||
      log['isMocked'] == true ||
      action == 'mock_location_detected_during_tracking') {
    return AuditLogKind.fakeGps;
  }
  if (type == 'geofence_violation' ||
      action == 'confirmed_geofence_breach_after_grace') {
    return AuditLogKind.geofenceBreach;
  }
  if (violationType == 'unauthorized_device_mismatch') {
    return AuditLogKind.unauthorizedDevice;
  }
  return AuditLogKind.other;
}

/// One audit log of the day with its time (null when the doc had none).
class DatedAuditLog {
  const DatedAuditLog(this.data, this.at);
  final Map<String, dynamic> data;
  final DateTime? at;
}

/// One attendance session of the day (TAS-808). [end] is null while the
/// session is open, was closed by the auto-close rule or is forgotten: the
/// window then stays open.
class ShiftWindow {
  const ShiftWindow(this.start, this.end);
  final DateTime start;
  final DateTime? end;

  bool contains(DateTime t) =>
      !t.isBefore(start) && (end == null || !t.isAfter(end!));
}

/// The day's [ShiftWindow]s from its `attendance_logs` (TAS-808). Each
/// session uses its own flags. A session with no real check-out (open,
/// auto-closed or forgotten) runs until the next check-in, or stays open
/// when it is the last one, so it never covers a later session that the
/// delegate closed for real.
List<ShiftWindow> shiftWindowsFromLogs(Iterable<Map<String, dynamic>> logs) {
  final sessions = pairAttendanceSessions(logs);
  return [
    for (var i = 0; i < sessions.length; i++)
      ShiftWindow(
        sessions[i].checkInTime,
        (sessions[i].flagged || sessions[i].checkOutTime == null)
            ? (i + 1 < sessions.length ? sessions[i + 1].checkInTime : null)
            : sessions[i].checkOutTime,
      ),
  ];
}

/// Why the day got its score; the tab maps it to an l10n string.
enum IntegrityReason {
  none,
  fakeGpsLog,
  mockCheckIn,
  vpn,
  unauthorizedDevice,
  farAway,
  outsideRadius,
  outsideGeofence,
  geofenceBreach,
  insideClean,
  clean,
}

class AttendanceIntegrity {
  const AttendanceIntegrity({
    required this.status,
    required this.trustScore,
    required this.reason,
    this.hasFakeGps = false,
    this.storedTitle,
    this.meters,
    this.radius,
    this.evidenceLog,
  });

  /// 'none', 'trusted', 'warning' or 'violation'.
  final String status;
  final int trustScore;
  final IntegrityReason reason;

  /// A real spoofed location: drives every «Fake GPS» text of the tab.
  final bool hasFakeGps;

  /// `violationTitle` / `actionType` stored on a Fake GPS log, if any.
  final String? storedTitle;

  /// Distance for the distance and breach reasons.
  final double? meters;
  final int? radius;

  /// The audit log behind the result (device / IP fallback).
  final Map<String, dynamic>? evidenceLog;
}

/// [checkIn] is the day's first check-in. [shifts] are the day's sessions
/// (TAS-808): a geofence breach counts only inside one of them, so a breach
/// after the check-out or in the break between two sessions does not.
AttendanceIntegrity evaluateAttendanceIntegrity({
  required DateTime? checkIn,
  required List<ShiftWindow> shifts,
  required List<DatedAuditLog> auditLogs,
  bool isMockLocation = false,
  bool isVpnUsed = false,
  bool? isInsideGeofence,
  double? distanceMeters,
  double? geofenceRadius,
}) {
  Map<String, dynamic>? fakeGpsLog;
  Map<String, dynamic>? deviceLog;
  Map<String, dynamic>? breachLog;
  for (final log in auditLogs) {
    switch (classifyAuditLog(log.data)) {
      case AuditLogKind.fakeGps:
        fakeGpsLog ??= log.data;
      case AuditLogKind.unauthorizedDevice:
        deviceLog ??= log.data;
      case AuditLogKind.geofenceBreach:
        final at = log.at;
        final inWindow = at != null && shifts.any((w) => w.contains(at));
        if (inWindow) breachLog ??= log.data;
      case AuditLogKind.other:
        break;
    }
  }

  if (checkIn == null) {
    // No attendance to score. A refused Fake GPS check-in (no attendance
    // log) still shows as «Fake GPS» in the details and the CSV.
    return AttendanceIntegrity(
      status: 'none',
      trustScore: 100,
      reason: IntegrityReason.none,
      hasFakeGps: fakeGpsLog != null || isMockLocation,
      evidenceLog: fakeGpsLog,
    );
  }

  if (fakeGpsLog != null) {
    final title =
        fakeGpsLog['violationTitle']?.toString() ??
        fakeGpsLog['actionType']?.toString();
    return AttendanceIntegrity(
      status: 'violation',
      trustScore: 15,
      reason: IntegrityReason.fakeGpsLog,
      hasFakeGps: true,
      storedTitle: (title == null || title.trim().isEmpty) ? null : title,
      evidenceLog: fakeGpsLog,
    );
  }
  if (isMockLocation) {
    return const AttendanceIntegrity(
      status: 'violation',
      trustScore: 15,
      reason: IntegrityReason.mockCheckIn,
      hasFakeGps: true,
    );
  }
  if (isVpnUsed) {
    return const AttendanceIntegrity(
      status: 'warning',
      trustScore: 55,
      reason: IntegrityReason.vpn,
    );
  }
  if (deviceLog != null) {
    return AttendanceIntegrity(
      status: 'warning',
      trustScore: 55,
      reason: IntegrityReason.unauthorizedDevice,
      evidenceLog: deviceLog,
    );
  }

  final radius = geofenceRadius ?? 100.0;
  final outside =
      isInsideGeofence == false ||
      (distanceMeters != null &&
          geofenceRadius != null &&
          distanceMeters > geofenceRadius);
  if (outside) {
    if (distanceMeters != null && distanceMeters > 500.0) {
      return AttendanceIntegrity(
        status: 'warning',
        trustScore: 60,
        reason: IntegrityReason.farAway,
        meters: distanceMeters,
      );
    }
    if (distanceMeters != null && distanceMeters > radius) {
      return AttendanceIntegrity(
        status: 'warning',
        trustScore: 75,
        reason: IntegrityReason.outsideRadius,
        meters: distanceMeters,
        radius: radius.toInt(),
      );
    }
    return const AttendanceIntegrity(
      status: 'warning',
      trustScore: 80,
      reason: IntegrityReason.outsideGeofence,
    );
  }
  if (breachLog != null) {
    final m =
        (breachLog['breachDistanceMeters'] as num?)?.toDouble() ??
        (breachLog['totalDistanceMeters'] as num?)?.toDouble();
    return AttendanceIntegrity(
      status: 'warning',
      trustScore: 75,
      reason: IntegrityReason.geofenceBreach,
      meters: m,
      evidenceLog: breachLog,
    );
  }
  if (isInsideGeofence == true) {
    return AttendanceIntegrity(
      status: 'trusted',
      trustScore: 100,
      reason: IntegrityReason.insideClean,
      meters: distanceMeters,
    );
  }
  return const AttendanceIntegrity(
    status: 'trusted',
    trustScore: 100,
    reason: IntegrityReason.clean,
  );
}
