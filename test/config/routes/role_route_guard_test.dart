// TAS-1000: routes a typed web address could open for any signed-in role.
import 'dart:io';

import 'package:delegate_app/config/routes/role_route_guard.dart';
import 'package:delegate_app/config/routes/route_not_found_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Delegate _staff(UserRole role) => Delegate(
  uid: 'seed-fake-tas1000-${role.name}',
  firstName: 'Fake',
  middleName: '',
  lastName: role.name,
  fullName: 'Fake ${role.name}',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000001000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

void main() {
  group('roleRouteDecision', () {
    test('/admin/company-search: only the roles with an entry', () {
      for (final role in UserRole.values) {
        final expected =
            const {
              UserRole.superAdmin,
              UserRole.marketing,
              UserRole.organizationAdmin,
            }.contains(role)
            ? RoleRouteDecision.allow
            : RoleRouteDecision.deny;
        expect(
          roleRouteDecision(role, companySearchRouteRoles),
          expected,
          reason: '$role',
        );
      }
    });

    test('/admin/feedbacks: super admin only', () {
      for (final role in UserRole.values) {
        expect(
          roleRouteDecision(role, adminFeedbacksRouteRoles),
          role == UserRole.superAdmin
              ? RoleRouteDecision.allow
              : RoleRouteDecision.deny,
          reason: '$role',
        );
      }
    });

    test('no session yet: restore it first, never open the screen', () {
      expect(
        roleRouteDecision(null, companySearchRouteRoles),
        RoleRouteDecision.restoreSession,
      );
      expect(
        roleRouteDecision(null, adminFeedbacksRouteRoles),
        RoleRouteDecision.restoreSession,
      );
    });
  });

  group('app_router.dart', () {
    final src = File('lib/config/routes/app_router.dart').readAsStringSync();

    test('has no /marketing/search route (TAS-1000)', () {
      expect(src, isNot(contains("path: '/marketing/search'")));
      expect(src, isNot(contains('marketingSearchShell(')));
    });

    test('the guarded routes go through RoleGuardedRoute', () {
      String routeBody(String path) {
        final start = src.indexOf("path: '$path'");
        expect(start, isNonNegative, reason: path);
        final next = src.indexOf('GoRoute(', start);
        return src.substring(start, next < 0 ? src.length : next);
      }

      expect(
        routeBody('/admin/company-search'),
        contains('allowed: companySearchRouteRoles'),
      );
      expect(
        routeBody('/admin/feedbacks'),
        contains('allowed: adminFeedbacksRouteRoles'),
      );
    });

    test('an unknown address still shows RouteNotFoundScreen', () {
      expect(src, contains('errorBuilder: (context, state) =>'));
      expect(RouteNotFoundScreen, isNotNull);
    });
  });

  group('RoleGuardedRoute', () {
    tearDown(CurrentSession.reset);

    Future<void> pump(WidgetTester t) => t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RoleGuardedRoute(
          allowed: companySearchRouteRoles,
          child: (_) => const Text('guarded-screen'),
        ),
      ),
    );

    testWidgets('an allowed role sees the screen', (t) async {
      CurrentSession.set(_staff(UserRole.organizationAdmin));
      await pump(t);
      expect(find.text('guarded-screen'), findsOneWidget);
    });

    testWidgets('another role gets «page not found»', (t) async {
      for (final role in [UserRole.admin, UserRole.hr, UserRole.delegate]) {
        CurrentSession.set(_staff(role));
        await pump(t);
        expect(find.text('guarded-screen'), findsNothing, reason: '$role');
        expect(find.byType(RouteNotFoundScreen), findsOneWidget);
      }
    });
  });
}
