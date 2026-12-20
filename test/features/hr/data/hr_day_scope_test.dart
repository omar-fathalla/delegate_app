// TAS-852: the HR attendance tab's day queries take the viewer's scope.
import 'dart:convert';
import 'dart:io';

import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'package:delegate_app/features/hr/data/hr_day_scope.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('hrDayQueryPlan', () {
    test('company admin: companyId / companyUID of the company', () {
      final plan = hrDayQueryPlan(
        resolveAttendanceViewerScope(
          role: 'admin',
          companyUID: 'co1',
          organizationUID: 'org1',
        ),
      );
      expect(plan.isBlocked, isFalse);
      expect(plan.attendanceField, 'companyId');
      expect(plan.scopeField, 'companyUID');
      expect(plan.value, 'co1');
    });

    test('supervisor (company role): company filter', () {
      final plan = hrDayQueryPlan(
        resolveAttendanceViewerScope(
          role: 'supervisor',
          companyUID: 'co1',
          organizationUID: '',
        ),
      );
      expect(plan.attendanceField, 'companyId');
      expect(plan.value, 'co1');
    });

    test('chain admin with empty companyUID: organizationId / '
        'organizationUID, never companyId == ""', () {
      final plan = hrDayQueryPlan(
        resolveAttendanceViewerScope(
          role: 'organization_admin',
          companyUID: '',
          organizationUID: 'seed-fake-tas304-org',
        ),
      );
      expect(plan.isBlocked, isFalse);
      expect(plan.attendanceField, 'organizationId');
      expect(plan.scopeField, 'organizationUID');
      expect(plan.value, 'seed-fake-tas304-org');
    });

    test('super admin / technical support (global): no query, pick a '
        'company or chain', () {
      for (final role in ['super_admin', 'technical_support']) {
        final plan = hrDayQueryPlan(
          resolveAttendanceViewerScope(
            role: role,
            companyUID: '',
            organizationUID: '',
          ),
        );
        expect(plan.blocked, HrDayBlockReason.pickCompanyOrChain, reason: role);
        expect(plan.value, isEmpty);
      }
    });

    test('self (not a staff viewer): no query, denied', () {
      final plan = hrDayQueryPlan(AttendanceViewerScope.self);
      expect(plan.blocked, HrDayBlockReason.denied);
      expect(plan.attendanceField, isEmpty);
    });

    test('denied: no query', () {
      final plan = hrDayQueryPlan(
        resolveAttendanceViewerScope(
          role: 'admin',
          companyUID: '',
          organizationUID: '',
        ),
      );
      expect(plan.blocked, HrDayBlockReason.denied);
    });

    test('a scope with an empty id is blocked', () {
      expect(
        hrDayQueryPlan(const AttendanceViewerScope.company(' ')).blocked,
        HrDayBlockReason.denied,
      );
      expect(
        hrDayQueryPlan(const AttendanceViewerScope.organization('')).blocked,
        HrDayBlockReason.denied,
      );
    });
  });

  group('resolveHrDayViewerScope (users/{uid} + claims)', () {
    test('reads role and chain from the users doc', () async {
      final scope = await resolveHrDayViewerScope(
        readClaims: () async => const {},
        readUserDoc: () async => {
          'role': 'organization_admin',
          'companyUID': '',
          'organizationUID': 'org1',
        },
      );
      expect(scope, const AttendanceViewerScope.organization('org1'));
    });

    test('falls back to the claims for an empty doc field', () async {
      final scope = await resolveHrDayViewerScope(
        readClaims: () async => {'companyId': 'co-claim'},
        readUserDoc: () async => {'role': 'hr', 'companyUID': ''},
      );
      expect(scope, const AttendanceViewerScope.company('co-claim'));
    });

    test('the doc wins over the claims', () async {
      final scope = await resolveHrDayViewerScope(
        readClaims: () async => {'companyId': 'co-claim'},
        readUserDoc: () async => {'role': 'hr', 'companyUID': 'co-doc'},
      );
      expect(scope, const AttendanceViewerScope.company('co-doc'));
    });

    test('no users doc, or role delegate: denied', () async {
      expect(
        await resolveHrDayViewerScope(
          readClaims: () async => const {},
          readUserDoc: () async => null,
        ),
        AttendanceViewerScope.denied,
      );
      expect(
        await resolveHrDayViewerScope(
          readClaims: () async => const {},
          readUserDoc: () async => {'role': 'delegate'},
        ),
        AttendanceViewerScope.denied,
      );
    });

    test('a failed claims read is a retryable NetworkFailure, not a '
        'permission error', () async {
      var docRead = false;
      await expectLater(
        resolveHrDayViewerScope(
          readClaims: () async => throw Exception('token refresh'),
          readUserDoc: () async {
            docRead = true;
            return {'role': 'admin'};
          },
        ),
        throwsA(
          isA<NetworkFailure>().having(
            (f) => f.message,
            'message',
            kAttendanceViewerClaimsFailedMessage,
          ),
        ),
      );
      expect(docRead, isFalse);
    });
  });

  test('firestore.indexes.json has security_audit_logs organizationUID + '
      'timestamp for the chain day query', () {
    final json =
        jsonDecode(File('firestore.indexes.json').readAsStringSync())
            as Map<String, dynamic>;
    final indexes = (json['indexes'] as List).cast<Map<String, dynamic>>();
    List<String> fields(Map<String, dynamic> i) => (i['fields'] as List)
        .cast<Map<String, dynamic>>()
        .map((f) => '${f['fieldPath']} ${f['order']}')
        .toList();
    for (final scope in ['companyUID', 'organizationUID']) {
      expect(
        indexes.where(
          (i) =>
              i['collectionGroup'] == 'security_audit_logs' &&
              i['queryScope'] == 'COLLECTION' &&
              fields(i).join(',') == '$scope ASCENDING,timestamp ASCENDING',
        ),
        hasLength(1),
        reason: 'the $scope day query needs its index (TAS-852)',
      );
    }
  });
}
