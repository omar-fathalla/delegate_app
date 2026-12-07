import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/services/push_navigation.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-610: the admin opens the capture screen from the supervisor list with
/// a pageless `Navigator.push`, so the router's top page is still
/// `/photo-permissions/supervisor`. A push tap must open the request on top
/// (never replace the router page, which would drop the capture screen and
/// its photos), and back must return to the capture screen. Fake data only.
class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

Delegate _admin() => Delegate(
  uid: 'seed-fake-tas610-admin',
  firstName: 'مشرف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مشرف تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'seed-fake-org',
  organizationName: 'منظمة تجريبية',
  companyUID: 'seed-fake-co',
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.admin,
);

void main() {
  setUpAll(() => registerFallbackValue(_FakePhotoEvent()));

  testWidgets('pageless capture over the supervisor list survives a push tap', (
    t,
  ) async {
    final bloc = _MockPhotoBloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: const OngoingPermissionsLoaded(permissions: []),
    );
    t.view.physicalSize = const Size(420, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final router = GoRouter(
      initialLocation: '/photo-permissions/supervisor',
      routes: [
        GoRoute(
          path: '/photo-permissions/supervisor',
          builder: (context, _) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const Key('open_capture'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BlocProvider<PhotoPermissionBloc>.value(
                      value: bloc,
                      child: DelegateCameraCaptureScreen(delegate: _admin()),
                    ),
                  ),
                ),
                child: const Text('list'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/photo-permissions/supervisor/request',
          builder: (_, _) =>
              const Scaffold(body: Text('request', key: Key('pushed'))),
        ),
      ],
    );
    addTearDown(router.dispose);

    await t.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        routerConfig: router,
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('open_capture')));
    await t.pumpAndSettle();

    // The capture screen is on top, but the router still reports the list.
    final topPath = topPagePath(router);
    expect(topPath, '/photo-permissions/supervisor');
    final top = DelegateCameraCaptureScreen.topSnapshot();
    expect(top, isNotNull);
    expect(top!.hasUnsentWork, isFalse);

    // main.dart: a capture screen that is not the router's capture page is
    // pageless, so the target is pushed, never replacing the list page.
    final pageless = topPath != '/photo-permissions/delegate';
    final open = pushOpenFor(
      topPath,
      const PushTarget('/photo-permissions/supervisor/request', push: true),
      topPermissionId: top.permissionId,
      topHasUnsentWork: top.hasUnsentWork,
      topIsPagelessCapture: pageless,
    );
    expect(open, PushOpen.push);

    router.push('/photo-permissions/supervisor/request');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pushed')), findsOneWidget);
    // Another page is on top: no capture screen is "current".
    expect(DelegateCameraCaptureScreen.topSnapshot(), isNull);

    // Back returns to the capture screen, which was kept.
    router.pop();
    await t.pumpAndSettle();
    expect(find.byType(DelegateCameraCaptureScreen), findsOneWidget);
    expect(DelegateCameraCaptureScreen.topSnapshot(), isNotNull);
  });

  /// The delegate's capture page on the router (`/photo-permissions/delegate`)
  /// with a plain page to push on top.
  Future<GoRouter> pumpDelegatePage(WidgetTester t) async {
    final bloc = _MockPhotoBloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: const OngoingPermissionsLoaded(permissions: []),
    );
    t.view.physicalSize = const Size(420, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router = GoRouter(
      initialLocation: '/photo-permissions/delegate',
      routes: [
        GoRoute(
          path: '/photo-permissions/delegate',
          builder: (_, _) => BlocProvider<PhotoPermissionBloc>.value(
            value: bloc,
            child: DelegateCameraCaptureScreen(delegate: _admin()),
          ),
        ),
        GoRoute(
          path: '/other',
          builder: (_, _) =>
              const Scaffold(body: Text('other', key: Key('pushed'))),
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        routerConfig: router,
      ),
    );
    await t.pumpAndSettle();
    return router;
  }

  Route<void> viewerLike() => MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => const Scaffold(body: Text('viewer', key: Key('viewer'))),
  );

  testWidgets(
    'a route the capture screen opened (photo viewer) keeps it the top one',
    (t) async {
      final router = await pumpDelegatePage(t);
      DelegateCameraCaptureScreen.debugSetUnsentWork(note: 'ملاحظة');
      DelegateCameraCaptureScreen.debugPushOwnRoute(viewerLike()).ignore();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('viewer')), findsOneWidget);

      final top = DelegateCameraCaptureScreen.topSnapshot();
      expect(top, isNotNull);
      expect(top!.hasUnsentWork, isTrue);
      final topPath = topPagePath(router);
      expect(topPath, '/photo-permissions/delegate');
      expect(
        pushOpenFor(
          topPath,
          const PushTarget('/photo-permissions/delegate', push: true),
          topPermissionId: top.permissionId,
          topHasUnsentWork: top.hasUnsentWork,
        ),
        PushOpen.push,
      );

      // Pushed on top: the viewer and the capture screen stay under it.
      router.push('/other');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('pushed')), findsOneWidget);
      router.pop();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('viewer')), findsOneWidget);
      Navigator.of(t.element(find.byKey(const Key('viewer')))).pop();
      await t.pumpAndSettle();
      expect(find.byType(DelegateCameraCaptureScreen), findsOneWidget);
      expect(DelegateCameraCaptureScreen.topSnapshot(), isNotNull);
    },
  );

  testWidgets('a route someone else opened on top hides the capture screen', (
    t,
  ) async {
    final router = await pumpDelegatePage(t);
    router.push('/other');
    await t.pumpAndSettle();
    expect(DelegateCameraCaptureScreen.topSnapshot(), isNull);
  });

  testWidgets('a typed note alone, or a photo being stamped, is unsent work', (
    t,
  ) async {
    await pumpDelegatePage(t);
    expect(DelegateCameraCaptureScreen.topSnapshot()!.hasUnsentWork, isFalse);
    DelegateCameraCaptureScreen.debugSetUnsentWork(note: '  ملاحظة ');
    expect(DelegateCameraCaptureScreen.topSnapshot()!.hasUnsentWork, isTrue);
    DelegateCameraCaptureScreen.debugSetUnsentWork(note: '   ');
    expect(DelegateCameraCaptureScreen.topSnapshot()!.hasUnsentWork, isFalse);
    DelegateCameraCaptureScreen.debugSetUnsentWork(stamping: true);
    expect(DelegateCameraCaptureScreen.topSnapshot()!.hasUnsentWork, isTrue);
  });
}
