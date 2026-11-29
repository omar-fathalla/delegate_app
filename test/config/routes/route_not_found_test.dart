// TAS-359: unknown locations show an Arabic page with «back to home» (to `/`)
// instead of GoRouter's English default; a deleted task says so, with no
// retry, while a failed load keeps «retry».
import 'dart:io';

import 'package:delegate_app/config/routes/route_not_found_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_loader_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Delegate _delegate({String org = 'org1'}) => Delegate(
  uid: 'd1',
  firstName: 'مندوب',
  middleName: 'M',
  lastName: 'تجريبي',
  fullName: 'مندوب تجريبي',
  nationalityID: '12345678901234',
  motherName: 'Mother',
  city: 'Alexandria',
  phoneNumber: '+201000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990, 1, 1),
  organizationUID: org,
  companyUID: 'comp1',
  organizationName: 'منظمة',
  companyName: 'شركة',
  status: DelegateStatus.active,
  delegatePublicId: 'pub1',
  allReceiptCodes: const [],
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'system',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.delegate,
);

Widget _arApp({Widget? home, RouterConfig<Object>? router}) {
  if (router != null) {
    return MaterialApp.router(
      locale: const Locale('ar'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }
  return MaterialApp(
    locale: const Locale('ar'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
}

void main() {
  testWidgets('unknown route: Arabic page, «back to home» goes to /', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/old/deep/link',
      errorBuilder: (context, state) => const RouteNotFoundScreen(),
      routes: [GoRoute(path: '/', builder: (_, _) => const Text('splash'))],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_arApp(router: router));
    await tester.pumpAndSettle();

    expect(find.text('الصفحة مش موجودة'), findsOneWidget);
    expect(find.textContaining('Page Not Found'), findsNothing);

    await tester.tap(find.byKey(const Key('route_not_found_home')));
    await tester.pumpAndSettle();
    expect(find.text('splash'), findsOneWidget);
  });

  test('appRouter wires the Arabic errorBuilder after the update redirect', () {
    final src = File('lib/config/routes/app_router.dart').readAsStringSync();
    final redirect = src.indexOf('redirect: (context, state)');
    final error = src.indexOf(
      'errorBuilder: (context, state) => const RouteNotFoundScreen()',
    );
    expect(redirect, greaterThan(0));
    expect(error, greaterThan(0));
    // GoRouter runs the top-level redirect before resolving the error page,
    // so the forced-update gate (TAS-66) still wins over the error page.
  });

  testWidgets('deleted task: «not found», no retry button', (tester) async {
    final db = FakeFirebaseFirestore();
    await tester.pumpWidget(
      _arApp(
        home: TaskDetailsLoaderScreen(
          taskId: 'gone',
          delegate: _delegate(),
          firestore: db,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('task_loader_missing')), findsOneWidget);
    expect(find.text('المهمة دي مش موجودة أو اتمسحت.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('no session yet (cold start): error with retry, not «missing»', (
    tester,
  ) async {
    await tester.pumpWidget(
      _arApp(
        home: TaskDetailsLoaderScreen(
          taskId: 't1',
          delegate: _delegate(org: ''),
          firestore: FakeFirebaseFirestore(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('task_loader_error')), findsOneWidget);
    expect(find.byKey(const Key('task_loader_missing')), findsNothing);
    expect(find.byType(FilledButton), findsOneWidget);
  });
}
