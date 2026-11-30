import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/services/push_navigation.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

Delegate _viewer(UserRole role) => Delegate(
  uid: 'u1',
  firstName: 'Fake',
  middleName: '',
  lastName: 'User',
  fullName: 'Fake User',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Org',
  companyUID: 'co',
  companyName: 'Co',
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
  version: 1,
  documents: const [],
  role: role,
);

PhotoPermission _approved([String uid = 'pp1']) => PhotoPermission(
  uid: uid,
  organizationUID: 'org',
  companyUID: 'co',
  companyName: 'Co',
  branchIds: const [],
  branchNames: const [],
  startDate: DateTime(2026, 11, 29),
  endDate: DateTime(2026, 11, 30),
  status: 'approved',
  requestedBy: 'u1',
  createdAt: DateTime(2026, 11, 28),
  updatedAt: DateTime(2026, 11, 28),
  isSupervisorEnabled: true,
);

const _photo = {
  'type': 'photo_permission',
  'permissionId': 'pp1',
  'organizationId': 'org',
  'companyId': 'co',
};

void main() {
  group('payload', () {
    test('JSON round trip keeps permissionId and drops nulls', () {
      final text = encodePushPayload({..._photo, 'taskId': null, 'extra': 3});
      expect(decodePushPayload(text), {..._photo, 'extra': '3'});
    });

    test('the old type|taskId|organizationId text still opens a task', () {
      expect(decodePushPayload('task|t1|org'), {
        'type': 'task',
        'taskId': 't1',
        'organizationId': 'org',
      });
      // The old text wrote "null" for a missing taskId: not a task.
      final old = decodePushPayload('photo_permission|null|org')!;
      expect(pushTargetFor(old, viewer: _viewer(UserRole.admin)), isNull);
    });

    test('empty, short or broken payloads are ignored', () {
      expect(decodePushPayload(null), isNull);
      expect(decodePushPayload(''), isNull);
      expect(decodePushPayload('a|b'), isNull);
      expect(decodePushPayload('{not json'), isNull);
    });
  });

  group('resolvePushTarget', () {
    test('reads the permission only for a delegate photo push', () async {
      var reads = 0;
      Future<PhotoPermission?> load(Map<String, dynamic> _) async {
        reads++;
        return _approved();
      }

      final now = () => DateTime(2026, 11, 29, 12);
      final admin = await resolvePushTarget(
        _photo,
        viewer: () => _viewer(UserRole.admin),
        loadPermission: load,
        now: now,
      );
      expect(admin!.location, startsWith('/photo-permissions/supervisor'));
      expect(reads, 0);

      final delegate = await resolvePushTarget(
        _photo,
        viewer: () => _viewer(UserRole.delegate),
        loadPermission: load,
        now: now,
      );
      expect(delegate!.location, '/photo-permissions/delegate');
      expect(
        (delegate.extra as DelegateCameraArgs).initialPermission!.uid,
        'pp1',
      );
      expect(reads, 1);
    });
  });

  group('TAS-597: slow permission read', () {
    test('a read over the timeout still opens the capture screen', () async {
      final slow = Completer<PhotoPermission?>();
      final t = await resolvePushTarget(
        _photo,
        viewer: () => _viewer(UserRole.delegate),
        loadPermission: (_) => slow.future,
        now: () => DateTime(2026, 11, 29, 12),
        readTimeout: const Duration(milliseconds: 20),
      );
      expect(t!.location, '/photo-permissions/delegate');
      expect((t.extra as DelegateCameraArgs).initialPermission, isNull);
    });
  });

  group('PushTapGuard (TAS-597)', () {
    test('a newer tap drops the older one still resolving', () {
      final guard = PushTapGuard();
      final older = guard.begin();
      final newer = guard.begin();
      expect(guard.shouldOpen(older), isFalse);
      expect(guard.shouldOpen(newer), isTrue);
    });

    test('a tap resolved after maxAge is dropped', () {
      var now = DateTime(2026, 11, 30, 1);
      final guard = PushTapGuard(clock: () => now);
      final ticket = guard.begin();
      now = now.add(const Duration(seconds: 11));
      expect(guard.shouldOpen(ticket), isFalse);
    });

    test('an old alert opens: time counts from the tap, not sent time', () {
      var now = DateTime(2026, 11, 30, 1);
      final guard = PushTapGuard(clock: () => now);
      // The alert was sent an hour ago; the tap starts now.
      final ticket = guard.begin();
      now = now.add(const Duration(milliseconds: 600));
      expect(guard.shouldOpen(ticket), isTrue);
    });

    test('the same request after 6 s still opens (no time window)', () {
      var now = DateTime(2026, 11, 30, 1);
      final guard = PushTapGuard(clock: () => now);
      expect(guard.shouldOpen(guard.begin()), isTrue);
      now = now.add(const Duration(seconds: 6));
      expect(guard.shouldOpen(guard.begin()), isTrue);
    });
  });

  group('pushOpenFor (TAS-597)', () {
    PushTarget camera(String id) => PushTarget(
      '/photo-permissions/delegate',
      extra: DelegateCameraArgs(
        _viewer(UserRole.delegate),
        initialPermission: _approved(id),
      ),
      push: true,
    );
    const cameraPath = '/photo-permissions/delegate';

    test('from home or another page it is pushed', () {
      expect(pushOpenFor('/home', camera('a')), PushOpen.push);
      expect(
        pushOpenFor(
          '/photo-permissions/delegate',
          const PushTarget('/photo-permissions/marketing?permissionId=b'),
        ),
        PushOpen.push,
      );
    });

    test('the same request already open: nothing', () {
      expect(
        pushOpenFor(cameraPath, camera('a'), topPermissionId: 'a'),
        PushOpen.none,
      );
    });

    test('another request on the open page replaces it', () {
      expect(
        pushOpenFor(cameraPath, camera('b'), topPermissionId: 'a'),
        PushOpen.replace,
      );
      expect(
        pushOpenFor(
          '/photo-permissions/marketing',
          const PushTarget('/photo-permissions/marketing?permissionId=b'),
        ),
        PushOpen.replace,
      );
    });

    test('photos not sent yet are kept: pushed on top, not replaced', () {
      expect(
        pushOpenFor(
          cameraPath,
          camera('b'),
          topPermissionId: 'a',
          topHasUnsentWork: true,
        ),
        PushOpen.push,
      );
    });
  });

  group('pushOpenFor: pageless capture on top (TAS-610)', () {
    const adminA = PushTarget(
      '/photo-permissions/supervisor?permissionId=a',
      push: true,
    );
    const adminB = PushTarget(
      '/photo-permissions/supervisor?permissionId=b',
      push: true,
    );
    const supervisor = '/photo-permissions/supervisor';

    test('always pushed: same or other request, with or without work', () {
      for (final target in [adminA, adminB]) {
        for (final work in [false, true]) {
          expect(
            pushOpenFor(
              supervisor,
              target,
              topPermissionId: 'a',
              topHasUnsentWork: work,
              topIsPagelessCapture: true,
            ),
            PushOpen.push,
            reason: '${target.location} work=$work',
          );
        }
      }
    });

    test('from the admin home capture screen (other path) it is pushed', () {
      expect(
        pushOpenFor('/admin', adminB, topIsPagelessCapture: true),
        PushOpen.push,
      );
    });

    test('the delegate capture page keeps its rules', () {
      final cam = PushTarget(
        '/photo-permissions/delegate',
        extra: DelegateCameraArgs(
          _viewer(UserRole.delegate),
          initialPermission: _approved('b'),
        ),
        push: true,
      );
      const path = '/photo-permissions/delegate';
      expect(pushOpenFor(path, cam, topPermissionId: 'b'), PushOpen.none);
      expect(pushOpenFor(path, cam, topPermissionId: 'a'), PushOpen.replace);
      expect(
        pushOpenFor(path, cam, topPermissionId: 'a', topHasUnsentWork: true),
        PushOpen.push,
      );
    });
  });

  testWidgets('topPagePath reads the pushed page, not the base route', (
    t,
  ) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/home', builder: (_, _) => const Text('home')),
        GoRoute(
          path: '/photo-permissions/delegate',
          builder: (_, _) => const Text('camera'),
        ),
      ],
    );
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(topPagePath(router), '/home');
    router.push('/photo-permissions/delegate');
    await t.pumpAndSettle();
    expect(topPagePath(router), '/photo-permissions/delegate');
    // A second alert on the open page replaces it: one page, one back.
    const second = PushTarget('/photo-permissions/delegate', push: true);
    expect(pushOpenFor(topPagePath(router), second), PushOpen.replace);
    router.pushReplacement(second.location);
    await t.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.matches.length, 2);
    router.pop();
    await t.pumpAndSettle();
    expect(topPagePath(router), '/home');
  });

  group('TAS-597: read timeout flag', () {
    test('a timed-out read is flagged for the snackbar', () async {
      final t = await resolvePushTarget(
        _photo,
        viewer: () => _viewer(UserRole.delegate),
        loadPermission: (_) => Completer<PhotoPermission?>().future,
        readTimeout: const Duration(milliseconds: 10),
      );
      expect(t!.permissionNotLoaded, isTrue);
      final ok = await resolvePushTarget(
        _photo,
        viewer: () => _viewer(UserRole.delegate),
        loadPermission: (_) async => _approved(),
        now: () => DateTime(2026, 11, 29, 12),
      );
      expect(ok!.permissionNotLoaded, isFalse);
    });
  });

  group('viewerFromContext', () {
    testWidgets('reads the signed-in user from the AuthBloc in the tree', (
      t,
    ) async {
      final bloc = _MockAuthBloc();
      final user = _viewer(UserRole.admin);
      when(() => bloc.state).thenReturn(AuthAuthenticated(delegate: user));
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: bloc,
          child: MaterialApp(navigatorKey: key, home: const SizedBox()),
        ),
      );
      expect(viewerFromContext(key.currentContext), same(user));
    });

    testWidgets('no AuthBloc above, signed out, or no context: null', (
      t,
    ) async {
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(navigatorKey: key, home: const SizedBox()),
      );
      expect(viewerFromContext(key.currentContext), isNull);
      expect(viewerFromContext(null), isNull);

      final bloc = _MockAuthBloc();
      when(() => bloc.state).thenReturn(AuthInitial());
      await t.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: bloc,
          child: MaterialApp(navigatorKey: key, home: const SizedBox()),
        ),
      );
      expect(viewerFromContext(key.currentContext), isNull);
    });
  });
}
