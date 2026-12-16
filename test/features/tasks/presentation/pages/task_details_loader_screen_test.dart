// TAS-527: on real Firestore a deleted task is permission-denied (the read
// rule reads `resource.data`), so «missing» must come from that error, but
// only with a Firebase user. A push-opened page (no back stack) offers «back
// to home» and sends system back to `/`.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/routes/app_router.dart';
import 'package:delegate_app/config/routes/route_not_found_screen.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/services/app_version_gate.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_loader_screen.dart';
import 'package:delegate_app/features/update/presentation/pages/update_required_screen.dart';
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

Future<DocumentSnapshot<Map<String, dynamic>>> Function(
  DocumentReference<Map<String, dynamic>>,
)
_throws(String code) =>
    (_) async => throw FirebaseException(plugin: 'cloud_firestore', code: code);

Widget _loader(String code) => TaskDetailsLoaderScreen(
  taskId: 't1',
  delegate: _delegate(),
  firestore: FakeFirebaseFirestore(),
  fetchTask: _throws(code),
);

void main() {
  late bool Function() savedHasUser;
  setUp(() => savedHasUser = firestoreHasAuthUser);
  tearDown(() => firestoreHasAuthUser = savedHasUser);

  group('taskLoadErrorMeansMissing', () {
    test('permission-denied with a Firebase user = gone', () {
      firestoreHasAuthUser = () => true;
      expect(
        taskLoadErrorMeansMissing(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        ),
        isTrue,
      );
    });
    test('no Firebase user, unauthenticated, network: retryable', () {
      firestoreHasAuthUser = () => false;
      expect(
        taskLoadErrorMeansMissing(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        ),
        isFalse,
      );
      firestoreHasAuthUser = () => true;
      for (final code in [
        'unauthenticated',
        'unavailable',
        'deadline-exceeded',
      ]) {
        expect(
          taskLoadErrorMeansMissing(
            FirebaseException(plugin: 'cloud_firestore', code: code),
          ),
          isFalse,
          reason: code,
        );
      }
      expect(taskLoadErrorMeansMissing(StateError('x')), isFalse);
    });
  });

  // TAS-1028: network errors are read again by themselves, answers are not.
  test('taskLoadErrorIsTransient: network yes, refusals and others no', () {
    FirebaseException fe(String c) =>
        FirebaseException(plugin: 'cloud_firestore', code: c);
    for (final c in [
      'unavailable',
      'deadline-exceeded',
      'unauthenticated',
      'aborted',
    ]) {
      expect(taskLoadErrorIsTransient(fe(c)), isTrue, reason: c);
    }
    expect(taskLoadErrorIsTransient(TimeoutException('t')), isTrue);
    for (final c in ['permission-denied', 'not-found', 'invalid-argument']) {
      expect(taskLoadErrorIsTransient(fe(c)), isFalse, reason: c);
    }
    expect(taskLoadErrorIsTransient(StateError('x')), isFalse);
  });

  testWidgets('permission-denied is read once, not retried', (tester) async {
    firestoreHasAuthUser = () => true;
    var calls = 0;
    await tester.pumpWidget(
      _arApp(
        home: TaskDetailsLoaderScreen(
          taskId: 't1',
          delegate: _delegate(),
          firestore: FakeFirebaseFirestore(),
          fetchTask: (_) async {
            calls++;
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byKey(const Key('task_loader_missing')), findsOneWidget);
  });

  testWidgets('permission-denied + Firebase user: «missing», no retry', (
    tester,
  ) async {
    firestoreHasAuthUser = () => true;
    await tester.pumpWidget(_arApp(home: _loader('permission-denied')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('task_loader_missing')), findsOneWidget);
    expect(
      find.text('المهمة دي مش موجودة أو مابقتش متاحة ليك.'),
      findsOneWidget,
    );
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('permission-denied, no Firebase user: session message + retry', (
    tester,
  ) async {
    firestoreHasAuthUser = () => false;
    final savedRole = firestoreSessionRole;
    addTearDown(() => firestoreSessionRole = savedRole);
    firestoreSessionRole = () => UserRole.delegate;
    await tester.pumpWidget(_arApp(home: _loader('permission-denied')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('task_loader_error')), findsOneWidget);
    expect(find.text(kSessionLostPermissionMessage), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  // TAS-581: a staff account gets the password wording.
  testWidgets('permission-denied, no Firebase user, staff: staff text', (
    tester,
  ) async {
    firestoreHasAuthUser = () => false;
    final savedRole = firestoreSessionRole;
    addTearDown(() => firestoreSessionRole = savedRole);
    firestoreSessionRole = () => UserRole.admin;
    await tester.pumpWidget(_arApp(home: _loader('permission-denied')));
    await tester.pumpAndSettle();

    expect(find.text(kStaffSessionLostPermissionMessage), findsOneWidget);
    expect(find.text(kSessionLostPermissionMessage), findsNothing);
  });

  for (final code in ['unauthenticated', 'unavailable']) {
    testWidgets('$code: error with retry, not «missing»', (tester) async {
      firestoreHasAuthUser = () => true;
      await tester.pumpWidget(_arApp(home: _loader(code)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('task_loader_error')), findsOneWidget);
      expect(find.byKey(const Key('task_loader_missing')), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);
    });
  }

  GoRouter pushRouter() => GoRouter(
    initialLocation: '/tasks/t1',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('splash')),
      GoRoute(
        path: '/tasks/:taskId',
        builder: (_, _) => _loader('permission-denied'),
      ),
    ],
  );

  testWidgets(
    'push, no AuthBloc session: «back to home» goes to / (TAS-564: signed-in case in go_role_home_test)',
    (tester) async {
      firestoreHasAuthUser = () => true;
      final router = pushRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(_arApp(router: router));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('task_loader_missing')), findsOneWidget);
      await tester.tap(find.byKey(const Key('task_loader_home')));
      await tester.pumpAndSettle();
      expect(find.text('splash'), findsOneWidget);
    },
  );

  testWidgets(
    'push, no AuthBloc session: system back goes to /, app stays open',
    (tester) async {
      firestoreHasAuthUser = () => true;
      final router = pushRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(_arApp(router: router));
      await tester.pumpAndSettle();

      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(find.text('splash'), findsOneWidget);
    },
  );

  testWidgets('opened from the list (can pop): no home button', (tester) async {
    firestoreHasAuthUser = () => true;
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('list')),
        GoRoute(
          path: '/tasks/:taskId',
          builder: (_, _) => _loader('permission-denied'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_arApp(router: router));
    await tester.pumpAndSettle();
    router.push('/tasks/t1');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('task_loader_missing')), findsOneWidget);
    expect(find.byKey(const Key('task_loader_home')), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
  });

  // TAS-359 + TAS-527: the real `appRouter`. While the forced-update gate
  // blocks, an unknown location lands on the update page (the redirect runs
  // before the errorBuilder). Once the gate is open, the same location shows
  // the Arabic RouteNotFoundScreen from `errorBuilder`, not GoRouter's
  // English default.
  // Keep this the LAST test in the file: `appRouter` is a global and stays on
  // the unknown location afterwards (each test file runs in its own isolate).
  testWidgets(
    'appRouter: the update redirect wins; with the gate open the Arabic errorBuilder page shows',
    (tester) async {
      final saved = AppVersionGate.decision.value;
      addTearDown(() => AppVersionGate.decision.value = saved);
      AppVersionGate.decision.value = const AppVersionGateDecision(
        updateRequired: true,
        currentVersion: '1.0.0',
        minVersion: '9.0.0',
        storeUrl: 'https://example.com',
      );
      await tester.pumpWidget(_arApp(router: appRouter));
      appRouter.go('/no/such/page');
      await tester.pumpAndSettle();

      expect(find.byType(UpdateRequiredScreen), findsOneWidget);
      expect(find.byType(RouteNotFoundScreen), findsNothing);

      AppVersionGate.decision.value = AppVersionGateDecision.allowed;
      appRouter.go('/no/such/page');
      await tester.pumpAndSettle();

      expect(find.byType(RouteNotFoundScreen), findsOneWidget);
      expect(find.byType(UpdateRequiredScreen), findsNothing);
      expect(find.text('الصفحة مش موجودة'), findsOneWidget);
      expect(find.byKey(const Key('route_not_found_home')), findsOneWidget);
      expect(find.textContaining('Page Not Found'), findsNothing);
    },
  );
}
