// TAS-564: «back to home» from a push-opened page (task loader, route not
// found) must land on the role home with the delegate, not on `/`. `/` re-runs
// auto-login and, without «remember me», sends the person to the login screen.
import 'package:delegate_app/config/routes/route_not_found_screen.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/presentation/go_role_home.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_loader_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthBloc extends Mock implements AuthBloc {}

Delegate _delegate(UserRole role, {String uid = 'd1', String org = 'org1'}) =>
    Delegate(
      uid: uid,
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
      role: role,
    );

/// Records where «home» went and what `extra` it carried.
class _Landing extends StatelessWidget {
  const _Landing(this.state);
  final GoRouterState state;
  @override
  Widget build(BuildContext context) {
    final extra = state.extra;
    return Text(
      'at ${state.uri.path} extra=${extra is Delegate ? extra.uid : 'none'}',
    );
  }
}

GoRouter _router(Widget page) => GoRouter(
  initialLocation: '/page',
  routes: [
    GoRoute(path: '/page', builder: (_, _) => page),
    for (final p in ['/', '/home', '/admin/home', '/hr/home'])
      GoRoute(path: p, builder: (_, s) => _Landing(s)),
  ],
);

Widget _app(GoRouter router, AuthBloc? bloc) {
  final app = MaterialApp.router(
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
  return bloc == null
      ? app
      : BlocProvider<AuthBloc>.value(value: bloc, child: app);
}

_MockAuthBloc _bloc(AuthState state) {
  final bloc = _MockAuthBloc();
  when(() => bloc.state).thenReturn(state);
  when(() => bloc.stream).thenAnswer((_) => const Stream.empty());
  when(() => bloc.close()).thenAnswer((_) async {});
  return bloc;
}

Widget _taskLoader() => TaskDetailsLoaderScreen(
  taskId: 't1',
  delegate: _delegate(UserRole.delegate),
  firestore: FakeFirebaseFirestore(),
  fetchTask: (_) async => throw FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
  ),
);

void main() {
  group('roleHomeTarget', () {
    test('signed-in delegate: /home with the delegate', () {
      final d = _delegate(UserRole.delegate);
      final t = roleHomeTarget(AuthAuthenticated(delegate: d), isWeb: false);
      expect(t.location, '/home');
      expect(t.extra, same(d));
    });

    test('company supervisor: /admin/home on mobile, /hr/home on web', () {
      final s = AuthAuthenticated(delegate: _delegate(UserRole.admin));
      expect(roleHomeTarget(s, isWeb: false).location, '/admin/home');
      expect(roleHomeTarget(s, isWeb: true).location, '/hr/home');
    });

    // TAS-532: a chain switch moves CurrentSession, not the bloc.
    group('after a chain switch (CurrentSession)', () {
      tearDown(CurrentSession.reset);

      test('bloc on o1, session on o2: extra is the o2 copy', () {
        final o1 = _delegate(UserRole.delegate, uid: 'd-o1', org: 'o1');
        final o2 = _delegate(UserRole.delegate, uid: 'd-o2', org: 'o2');
        CurrentSession.set(o2);
        final t = roleHomeTarget(AuthAuthenticated(delegate: o1), isWeb: false);
        expect(t.location, '/home');
        expect(t.extra, same(o2));
      });

      test(
        'bloc admin copy, session delegate copy: /home with the delegate',
        () {
          final admin = _delegate(UserRole.admin, uid: 'a-o1', org: 'o1');
          final field = _delegate(UserRole.delegate, uid: 'd-o2', org: 'o2');
          CurrentSession.set(field);
          final t = roleHomeTarget(
            AuthAuthenticated(delegate: admin),
            isWeb: false,
          );
          expect(t.location, '/home');
          expect(t.extra, same(field));
        },
      );

      test(
        'bloc delegate copy, session admin copy: /admin/home with admin',
        () {
          final field = _delegate(UserRole.delegate, uid: 'd-o1', org: 'o1');
          final admin = _delegate(UserRole.admin, uid: 'a-o2', org: 'o2');
          CurrentSession.set(admin);
          final t = roleHomeTarget(
            AuthAuthenticated(delegate: field),
            isWeb: false,
          );
          expect(t.location, '/admin/home');
          expect(t.extra, same(admin));
        },
      );

      test('signed out: / even with a session copy left', () {
        CurrentSession.set(_delegate(UserRole.delegate));
        expect(roleHomeTarget(const AuthUnauthenticated()).location, '/');
      });
    });

    test('not signed in, device mismatch, no bloc: / (splash decides)', () {
      expect(roleHomeTarget(const AuthUnauthenticated()).location, '/');
      expect(roleHomeTarget(null).location, '/');
      final mismatch = AuthDeviceMismatchState(
        delegate: _delegate(UserRole.delegate),
        message: 'other device',
      );
      final t = roleHomeTarget(mismatch);
      expect(t.location, '/');
      expect(t.extra, isNull);
    });
  });

  group('task loader opened from a push', () {
    late bool Function() savedHasUser;
    setUp(() {
      savedHasUser = firestoreHasAuthUser;
      firestoreHasAuthUser = () => true;
    });
    tearDown(() => firestoreHasAuthUser = savedHasUser);

    testWidgets('signed in: «back to home» goes to /home with the delegate', (
      tester,
    ) async {
      final router = _router(_taskLoader());
      addTearDown(router.dispose);
      final bloc = _bloc(
        AuthAuthenticated(delegate: _delegate(UserRole.delegate)),
      );
      await tester.pumpWidget(_app(router, bloc));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_loader_home')));
      await tester.pumpAndSettle();
      expect(find.text('at /home extra=d1'), findsOneWidget);
    });

    testWidgets('signed in: system back goes to /home, app stays open', (
      tester,
    ) async {
      final router = _router(_taskLoader());
      addTearDown(router.dispose);
      final bloc = _bloc(
        AuthAuthenticated(delegate: _delegate(UserRole.delegate)),
      );
      await tester.pumpWidget(_app(router, bloc));
      await tester.pumpAndSettle();

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('at /home extra=d1'), findsOneWidget);
    });

    testWidgets('signed out: «back to home» still goes to /', (tester) async {
      final router = _router(_taskLoader());
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router, _bloc(const AuthUnauthenticated())));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('task_loader_home')));
      await tester.pumpAndSettle();
      expect(find.text('at / extra=none'), findsOneWidget);
    });
  });

  group('route not found', () {
    testWidgets('signed-in supervisor: home goes to /admin/home', (
      tester,
    ) async {
      final router = _router(const RouteNotFoundScreen());
      addTearDown(router.dispose);
      final bloc = _bloc(
        AuthAuthenticated(delegate: _delegate(UserRole.admin)),
      );
      await tester.pumpWidget(_app(router, bloc));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('route_not_found_home')));
      await tester.pumpAndSettle();
      expect(find.text('at /admin/home extra=d1'), findsOneWidget);
    });

    testWidgets('no AuthBloc above: home goes to /', (tester) async {
      final router = _router(const RouteNotFoundScreen());
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router, null));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('route_not_found_home')));
      await tester.pumpAndSettle();
      expect(find.text('at / extra=none'), findsOneWidget);
    });
  });
}
