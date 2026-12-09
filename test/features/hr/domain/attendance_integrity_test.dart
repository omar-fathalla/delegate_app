import 'package:delegate_app/features/hr/domain/attendance_integrity.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-800: only a real spoofed location is «Fake GPS 15%».
void main() {
  final checkIn = DateTime(2026, 12, 9, 9);
  final checkOut = DateTime(2026, 12, 9, 18);

  DatedAuditLog at(Map<String, dynamic> data, DateTime? time) =>
      DatedAuditLog(data, time);

  // Shapes as the app writes them.
  Map<String, dynamic> fakeGpsAttempt() => {
    'violationType': 'fake_gps',
    'violationTitle': 'استخدام برنامج تزييف الموقع (Fake GPS)',
    'actionType': 'تسجيل حضور/انصراف',
    'isMocked': true,
    'status': 'pending_review',
  };
  Map<String, dynamic> trackingMock() => {
    'action': 'mock_location_detected_during_tracking',
    'type': 'security_violation',
  };
  Map<String, dynamic> geofenceBreach() => {
    'action': 'confirmed_geofence_breach_after_grace',
    'type': 'geofence_violation',
    'breachDistanceMeters': 120,
  };
  Map<String, dynamic> deviceMismatch() => {
    'violationType': 'unauthorized_device_mismatch',
    'violationTitle': 'محاولة فتح الحساب من هاتف غير مقترن',
    'isMocked': false,
  };
  Map<String, dynamic> adminAction() => {
    'actionType': 'إنهاء جلسة مندوب (فردي)',
    'status': 'executed',
  };

  AttendanceIntegrity eval(
    List<DatedAuditLog> logs, {
    DateTime? out,
    bool mock = false,
    bool? inside = true,
    double? distance = 20,
  }) => evaluateAttendanceIntegrity(
    checkIn: checkIn,
    realCheckOut: out ?? checkOut,
    auditLogs: logs,
    isMockLocation: mock,
    isInsideGeofence: inside,
    distanceMeters: distance,
    geofenceRadius: 300,
  );

  group('classifyAuditLog', () {
    test('each written shape gets its kind', () {
      expect(classifyAuditLog(fakeGpsAttempt()), AuditLogKind.fakeGps);
      expect(classifyAuditLog(trackingMock()), AuditLogKind.fakeGps);
      expect(classifyAuditLog(geofenceBreach()), AuditLogKind.geofenceBreach);
      expect(
        classifyAuditLog(deviceMismatch()),
        AuditLogKind.unauthorizedDevice,
      );
      expect(classifyAuditLog(adminAction()), AuditLogKind.other);
    });
  });

  group('evaluateAttendanceIntegrity', () {
    test('(a) fake_gps attempt: violation 15 with the stored title', () {
      final r = eval([at(fakeGpsAttempt(), DateTime(2026, 12, 9, 10))]);
      expect(r.status, 'violation');
      expect(r.trustScore, 15);
      expect(r.hasFakeGps, isTrue);
      expect(r.storedTitle, contains('Fake GPS'));
    });

    test('(b) mock detected during tracking: violation', () {
      final r = eval([at(trackingMock(), DateTime(2026, 12, 9, 12))]);
      expect(r.status, 'violation');
      expect(r.hasFakeGps, isTrue);
      expect(r.storedTitle, isNull);
    });

    test('(c) geofence breach in the shift: warning, never Fake GPS', () {
      final r = eval([at(geofenceBreach(), DateTime(2026, 12, 9, 15))]);
      expect(r.status, 'warning');
      expect(r.trustScore, 75);
      expect(r.reason, IntegrityReason.geofenceBreach);
      expect(r.meters, 120);
      expect(r.hasFakeGps, isFalse);
    });

    test('(d) unbound phone and admin action: not Fake GPS', () {
      final device = eval([at(deviceMismatch(), DateTime(2026, 12, 9, 8))]);
      expect(device.status, 'warning');
      expect(device.reason, IntegrityReason.unauthorizedDevice);
      expect(device.hasFakeGps, isFalse);

      final admin = eval([at(adminAction(), DateTime(2026, 12, 9, 11))]);
      expect(admin.status, 'trusted');
      expect(admin.trustScore, 100);
      expect(admin.hasFakeGps, isFalse);
    });

    test('(e) breach after the real check-out does not count', () {
      final r = eval([at(geofenceBreach(), DateTime(2026, 12, 9, 18, 20))]);
      expect(r.status, 'trusted');
      expect(r.trustScore, 100);
    });

    test('(e) breach before the check-in does not count', () {
      final r = eval([at(geofenceBreach(), DateTime(2026, 12, 9, 8, 30))]);
      expect(r.status, 'trusted');
    });

    test('(e) breach with no real check-out (session open) counts', () {
      final r = evaluateAttendanceIntegrity(
        checkIn: checkIn,
        realCheckOut: null,
        auditLogs: [at(geofenceBreach(), DateTime(2026, 12, 9, 22))],
        isInsideGeofence: true,
        distanceMeters: 20,
        geofenceRadius: 300,
      );
      expect(r.reason, IntegrityReason.geofenceBreach);
    });

    test('(e) fake_gps after the check-out still counts', () {
      final r = eval([at(fakeGpsAttempt(), DateTime(2026, 12, 9, 20))]);
      expect(r.status, 'violation');
      expect(r.hasFakeGps, isTrue);
    });

    test('(e) fake_gps with no time (pending_review) counts', () {
      final r = eval([at(fakeGpsAttempt(), null)]);
      expect(r.hasFakeGps, isTrue);
    });

    test('(f) mocked check-in with no audit logs: violation', () {
      final r = eval(const [], mock: true);
      expect(r.status, 'violation');
      expect(r.reason, IntegrityReason.mockCheckIn);
      expect(r.hasFakeGps, isTrue);
    });

    test('Shahd case: breach after check-out, inside the zone at check-in', () {
      final r = eval([
        at(geofenceBreach(), DateTime(2026, 12, 9, 18, 5)),
      ], distance: 75.6);
      expect(r.hasFakeGps, isFalse);
      expect(r.status, 'trusted');
    });

    test('check-in outside the radius keeps its distance warning', () {
      final r = eval(const [], inside: false, distance: 350);
      expect(r.status, 'warning');
      expect(r.reason, IntegrityReason.outsideRadius);
      expect(r.radius, 300);
    });

    test('no check-in: none, a refused Fake GPS attempt is still flagged', () {
      final r = evaluateAttendanceIntegrity(
        checkIn: null,
        realCheckOut: null,
        auditLogs: [at(fakeGpsAttempt(), DateTime(2026, 12, 9, 10))],
      );
      expect(r.status, 'none');
      expect(r.hasFakeGps, isTrue);

      final breachOnly = evaluateAttendanceIntegrity(
        checkIn: null,
        realCheckOut: null,
        auditLogs: [at(geofenceBreach(), DateTime(2026, 12, 9, 10))],
      );
      expect(breachOnly.status, 'none');
      expect(breachOnly.hasFakeGps, isFalse);
    });
  });
}
