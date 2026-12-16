// TAS-1040: the signed-in state, the saved copy and the live status
// listener follow the chain copy in use: a chain switch (by hand, by
// location, or its undo, all through CurrentSession), and a rebind to a live
// copy in the same company when the copy in use was deleted. With no copy
// left, the TAS-1037 sign-out still happens.
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/core/usecases/usecase.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_all_delegates.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_delegate.dart';
import 'package:delegate_app/features/auth/domain/usecases/check_auto_login.dart';
import 'package:delegate_app/features/auth/domain/usecases/login.dart';
import 'package:delegate_app/features/auth/domain/usecases/logout.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockLogin extends Mock implements Login {}

class MockCheckAutoLogin extends Mock implements CheckAutoLogin {}

class MockLogout extends Mock implements Logout {}

class MockCacheDelegate extends Mock implements CacheDelegate {}

class MockCacheAllDelegates extends Mock implements CacheAllDelegates {}

class FakeNoParams extends Fake implements NoParams {}

const _ok = DeviceVerificationResult(status: DeviceVerificationStatus.bypassed);

Delegate _copy({
  required String org,
  String uid = 'd1',
  String phone = '01000000018',
  String nid = 'nid',
  String? orgName,
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: uid,
  firstName: 'Test',
  middleName: 'User',
  lastName: 'Name',
  fullName: 'Test User Name',
  nationalityID: nid,
  motherName: 'Mother',
  city: 'Cairo',
  phoneNumber: phone,
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990, 1, 1),
  organizationUID: org,
  organizationName: orgName ?? org.toUpperCase(),
  companyUID: 'c1',
  companyName: 'Comp',
  status: DelegateStatus.active,
  delegatePublicId: 'DEL-1',
  allReceiptCodes: const [],
  createdAt: DateTime(2024, 1, 1),
  createdBy: 'admin',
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
  final first = _copy(org: 'o1');
  final second = _copy(org: 'o2');
  final stranger = _copy(
    org: 'o3',
    uid: 'zz',
    phone: '01999999999',
    nid: 'other',
  );

  late MockCheckAutoLogin checkAutoLogin;
  late MockLogout logout;
  late List<String> watched;
  late List<Delegate> saved;
  late List<Delegate> deviceChecked;
  late StreamController<Delegate> copies;

  setUpAll(() {
    registerFallbackValue(FakeNoParams());
    registerFallbackValue(const LogoutParams());
  });

  setUp(() {
    checkAutoLogin = MockCheckAutoLogin();
    logout = MockLogout();
    watched = [];
    saved = [];
    deviceChecked = [];
    copies = StreamController<Delegate>.broadcast();
    when(() => logout(any())).thenAnswer((_) async => const Right(null));
    when(() => checkAutoLogin(any())).thenAnswer((_) async => Right(first));
    AuthBloc.missingDocRechecks = const [Duration.zero, Duration.zero];
  });

  tearDown(() async {
    FirestoreSessionSubscriptions.instance.debugReset();
    await copies.close();
    CurrentSession.reset();
  });

  AuthBloc build({
    required Future<SessionVerificationResult> Function(Delegate d) session,
    Stream<Delegate>? sessionCopyChanges,
    bool Function(Delegate d)? deviceMismatch,
  }) => AuthBloc(
    loginUseCase: MockLogin(),
    checkAutoLoginUseCase: checkAutoLogin,
    logoutUseCase: logout,
    cacheDelegateUseCase: MockCacheDelegate(),
    cacheAllDelegatesUseCase: MockCacheAllDelegates(),
    hasAuthUser: () async => true,
    authTokenRevoked: () async => false,
    signOutAuth: () async {},
    refreshCachedDelegate: (d) async => saved.add(d),
    sessionCheck: session,
    deviceCheck: (d) async {
      deviceChecked.add(d);
      if (deviceMismatch?.call(d) ?? false) {
        return const DeviceVerificationResult(
          status: DeviceVerificationStatus.mismatched,
        );
      }
      return _ok;
    },
    watchDelegate: ({required delegate, required onHeld, onMissing}) =>
        watched.add(SessionManagementService.delegateDocPath(delegate)),
    sessionCopyChanges: sessionCopyChanges ?? copies.stream,
  );

  String path(Delegate d) => SessionManagementService.delegateDocPath(d);

  Future<List<AuthState>> signInThen(
    AuthBloc bloc,
    FutureOr<void> Function() then,
  ) async {
    final states = <AuthState>[];
    final sub = bloc.stream.listen(states.add);
    bloc.add(CheckAutoLoginRequested());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await then();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await sub.cancel();
    await bloc.close();
    return states;
  }

  group('own copy deleted, live copy in the same company', () {
    test('the session moves to the live copy and watches it', () async {
      var checks = 0;
      final bloc = build(
        session: (_) async => ++checks == 1
            ? const SessionVerificationResult.valid()
            : SessionVerificationResult.rebound(second),
      );
      final states = await signInThen(
        bloc,
        () => bloc.add(DelegateDocMissingDetected(first)),
      );
      expect(states.last, AuthAuthenticated(delegate: second, rebound: true));
      expect(watched, [path(first), path(second)]);
      expect(saved, [second]);
      expect(checks, 2); // sign-in + the re-check that found the copy
      verifyNever(() => logout(any()));
    });

    test(
      'then the live copy is deleted too, with none left: signed out',
      () async {
        const removed = SessionVerificationResult.invalid(
          reason: SessionManagementService.removedMessage,
          messageKind: DelegateMessage.removed,
        );
        final checked = <String>[];
        final bloc = build(
          session: (d) async {
            checked.add(path(d));
            if (checked.length == 1) {
              return const SessionVerificationResult.valid();
            }
            return path(d) == path(first)
                ? SessionVerificationResult.rebound(second)
                : removed;
          },
        );
        final states = await signInThen(bloc, () async {
          bloc.add(DelegateDocMissingDetected(first));
          await Future<void>.delayed(const Duration(milliseconds: 50));
          bloc.add(DelegateDocMissingDetected(second));
        });
        expect(
          states.last,
          const AuthUnauthenticated(
            message: SessionManagementService.removedMessage,
            fromLogout: true,
            messageKind: DelegateMessage.removed,
          ),
        );
        // The second re-check ran on the live copy, not the deleted path.
        expect(checked.last, path(second));
        verify(() => logout(any())).called(1);
      },
    );

    test('a live copy bound to another device: stays, no rebind', () async {
      var checks = 0;
      final bloc = build(
        session: (_) async => ++checks == 1
            ? const SessionVerificationResult.valid()
            : SessionVerificationResult.rebound(second),
        deviceMismatch: (d) => path(d) == path(second),
      );
      final states = await signInThen(
        bloc,
        () => bloc.add(DelegateDocMissingDetected(first)),
      );
      expect(states.last, AuthAuthenticated(delegate: first));
      expect(watched, [path(first)]);
      expect(saved, isEmpty);
      verifyNever(() => logout(any()));
    });

    test(
      'a switch while re-checking ends the re-check (no rebind, no logout)',
      () async {
        const moved = SessionVerificationResult.invalid(
          reason: 'moved',
          companyChanged: true,
        );
        var checks = 0;
        final gate = Completer<void>();
        final bloc = build(
          session: (d) async {
            if (++checks == 1) return const SessionVerificationResult.valid();
            await gate.future;
            return moved;
          },
        );
        final states = await signInThen(bloc, () async {
          bloc.add(DelegateDocMissingDetected(first));
          await Future<void>.delayed(const Duration(milliseconds: 20));
          bloc.add(AuthDelegateUpdated(second));
          await Future<void>.delayed(const Duration(milliseconds: 20));
          gate.complete();
        });
        expect(states.last, AuthAuthenticated(delegate: second));
        verifyNever(() => logout(any()));
      },
    );

    test('a copy of another person is never taken', () async {
      var checks = 0;
      final bloc = build(
        session: (_) async => ++checks == 1
            ? const SessionVerificationResult.valid()
            : SessionVerificationResult.rebound(stranger),
      );
      final states = await signInThen(
        bloc,
        () => bloc.add(DelegateDocMissingDetected(first)),
      );
      expect(states.last, AuthAuthenticated(delegate: first));
      expect(watched, [path(first)]);
      expect(saved, isEmpty);
    });
  });

  group('cold start on a deleted saved copy', () {
    test('starts on the live copy, saves it and watches it', () async {
      final bloc = build(
        session: (_) async => SessionVerificationResult.rebound(second),
      );
      final states = await signInThen(bloc, () {});
      expect(states.last, AuthAuthenticated(delegate: second));
      expect(deviceChecked, [second]);
      expect(watched, [path(second)]);
      expect(saved, [second]);
      verifyNever(() => logout(any()));
    });

    test('a valid session with no copy keeps the saved one', () async {
      final bloc = build(
        session: (_) async => const SessionVerificationResult.valid(),
      );
      final states = await signInThen(bloc, () {});
      expect(states.last, AuthAuthenticated(delegate: first));
      expect(watched, [path(first)]);
      expect(saved, isEmpty);
    });
  });

  group('a chain switch moves the listener', () {
    test('CurrentSession moved to another chain copy', () async {
      final bloc = build(
        session: (_) async => const SessionVerificationResult.valid(),
      );
      final states = await signInThen(bloc, () => copies.add(second));
      expect(states.last, AuthAuthenticated(delegate: second));
      expect(watched, [path(first), path(second)]);
    });

    test('the same copy (fresh names) does not restart it', () async {
      final bloc = build(
        session: (_) async => const SessionVerificationResult.valid(),
      );
      await signInThen(
        bloc,
        () => copies.add(_copy(org: 'o1', orgName: 'Renamed')),
      );
      expect(watched, [path(first)]);
    });

    test('another person in CurrentSession is ignored', () async {
      final bloc = build(
        session: (_) async => const SessionVerificationResult.valid(),
      );
      final states = await signInThen(bloc, () => copies.add(stranger));
      expect(states.last, AuthAuthenticated(delegate: first));
      expect(watched, [path(first)]);
    });

    test('AuthDelegateUpdated with another copy restarts it', () async {
      final bloc = build(
        session: (_) async => const SessionVerificationResult.valid(),
      );
      final states = await signInThen(
        bloc,
        () => bloc.add(AuthDelegateUpdated(second)),
      );
      expect(states.last, AuthAuthenticated(delegate: second));
      expect(watched, [path(first), path(second)]);
    });

    test(
      'a switch to a copy with another role stops the old listener',
      () async {
        final bloc = build(
          session: (_) async => const SessionVerificationResult.valid(),
        );
        final dummy = StreamController<int>().stream.listen((_) {});
        await signInThen(bloc, () {
          FirestoreSessionSubscriptions.instance.register(
            SessionManagementService.delegateHoldWatchKey,
            dummy,
          );
          bloc.add(AuthDelegateUpdated(_copy(org: 'o4', role: UserRole.admin)));
        });
        expect(FirestoreSessionSubscriptions.instance.length, 0);
      },
    );

    test('the real CurrentSession.set reaches the bloc', () async {
      final bloc = build(
        session: (_) async => const SessionVerificationResult.valid(),
        sessionCopyChanges: CurrentSession.changes,
      );
      final states = await signInThen(bloc, () => CurrentSession.set(second));
      expect(states.last, AuthAuthenticated(delegate: second));
      expect(watched, [path(first), path(second)]);
    });
  });
}
