import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-689: the filter follows the role branches of staffAttendanceTenantOk
// (firestore.rules), not just whether companyUID is set.
void main() {
  AttendanceViewerScope scope(String role, {String co = '', String org = ''}) =>
      resolveAttendanceViewerScope(
        role: role,
        companyUID: co,
        organizationUID: org,
      );

  group('resolveAttendanceViewerScope', () {
    test('super admin and technical support read with no filter', () {
      for (final r in [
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
      ]) {
        expect(
          scope(r, co: 'c1', org: 'o1'),
          AttendanceViewerScope.global,
          reason: r,
        );
      }
    });

    test('company roles with a company get the company filter', () {
      for (final r in [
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
        'branches_marketing',
        'branches-marketing',
        'branches_marketing_manager',
        'branches-marketing-manager',
        'branchesmarketingmanager',
        'branchesMarketingManager',
      ]) {
        expect(
          scope(r, co: 'c1', org: 'o1'),
          const AttendanceViewerScope.company('c1'),
          reason: r,
        );
      }
    });

    test('company roles without a company are denied', () {
      for (final r in ['supervisor', 'hr', 'company_admin', 'accountant']) {
        expect(scope(r, org: 'o1'), AttendanceViewerScope.denied, reason: r);
      }
    });

    test('chain roles get the chain filter, even when bound to a company', () {
      for (final r in [
        'organization-admin',
        'organization_admin',
        'organizationadmin',
        'organizationAdmin',
        'marketing',
        'marketing_promotion',
        'marketingpromotion',
        'marketingPromotion',
      ]) {
        expect(
          scope(r, org: 'o1'),
          const AttendanceViewerScope.organization('o1'),
          reason: r,
        );
        expect(
          scope(r, co: 'c1', org: 'o1'),
          const AttendanceViewerScope.organization('o1'),
          reason: r,
        );
      }
    });

    test('branches marketing without a company gets the chain filter', () {
      expect(
        scope('branches_marketing', org: 'o1'),
        const AttendanceViewerScope.organization('o1'),
      );
    });

    test('chain role without a chain, or unknown role, is denied', () {
      expect(scope('marketing'), AttendanceViewerScope.denied);
      expect(
        scope('organization-admin', co: 'c1'),
        AttendanceViewerScope.denied,
      );
      expect(
        scope('promoter', co: 'c1', org: 'o1'),
        AttendanceViewerScope.denied,
      );
    });

    test('values are trimmed', () {
      expect(
        scope(' supervisor ', co: ' c1 '),
        const AttendanceViewerScope.company('c1'),
      );
    });
  });

  group('AttendanceViewerScope.apply', () {
    late FakeFirebaseFirestore db;
    setUp(() async {
      db = FakeFirebaseFirestore();
      final logs = db.collection('attendance_logs');
      await logs.doc('a').set({'companyId': 'c1', 'organizationId': 'o1'});
      await logs.doc('b').set({'companyId': 'c2', 'organizationId': 'o1'});
      await logs.doc('c').set({'companyId': 'c3', 'organizationId': 'o2'});
    });

    Future<List<String>> ids(AttendanceViewerScope s) async =>
        (await s.apply(db.collection('attendance_logs')).get()).docs
            .map((d) => d.id)
            .toList()
          ..sort();

    test('company / chain / global / self', () async {
      expect(await ids(const AttendanceViewerScope.company('c1')), ['a']);
      expect(await ids(const AttendanceViewerScope.organization('o1')), [
        'a',
        'b',
      ]);
      expect(await ids(AttendanceViewerScope.global), ['a', 'b', 'c']);
      expect(await ids(AttendanceViewerScope.self), ['a', 'b', 'c']);
    });

    test('denied throws a ServerFailure and sends nothing', () {
      expect(
        () => AttendanceViewerScope.denied.apply(
          db.collection('attendance_logs'),
        ),
        throwsA(isA<ServerFailure>()),
      );
    });

    test('only staff viewers surface errors', () {
      expect(AttendanceViewerScope.self.isStaffViewer, isFalse);
      expect(AttendanceViewerScope.global.isStaffViewer, isFalse);
      expect(const AttendanceViewerScope.company('c1').isStaffViewer, isTrue);
      expect(AttendanceViewerScope.denied.isStaffViewer, isTrue);
    });
  });

  // TAS-689 review: the Dart role sets must stay a copy of firestore.rules.
  group('role sets match firestore.rules', () {
    final rules = File('firestore.rules').readAsStringSync();
    Set<String> rulesList(String fn) {
      final m = RegExp(
        'function $fn\\(\\)\\s*\\{\\s*return\\s*\\[([^\\]]*)\\]',
      ).firstMatch(rules);
      expect(
        m,
        isNotNull,
        reason: 'function $fn() not found in firestore.rules',
      );
      return RegExp(
        "'([^']+)'",
      ).allMatches(m!.group(1)!).map((x) => x.group(1)!).toSet();
    }

    test('every set equals its rules function', () {
      for (final e in attendanceViewerRoleSetsByRulesFunction.entries) {
        final expected = e.key
            .split('+')
            .map(rulesList)
            .expand((s) => s)
            .toSet();
        expect(e.value, expected, reason: e.key);
      }
    });
  });
}
