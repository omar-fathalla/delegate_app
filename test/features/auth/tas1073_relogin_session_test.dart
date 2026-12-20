// TAS-1073: a delegate signed out by force, then signed in again soon after,
// was signed out a second time on the next start.
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/core/usecases/usecase.dart';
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

void main() {
  group('session start from auth_time (TAS-1073)', () {
    test('auth_time is whole seconds: the session starts at its end', () {
      final authTime = DateTime.utc(2026, 12, 20, 10, 39, 15);
      expect(
        SessionManagementService.sessionStartFromAuthTime(authTime),
        DateTime.utc(2026, 12, 20, 10, 39, 15, 999),
      );
      expect(SessionManagementService.sessionStartFromAuthTime(null), isNull);
    });

    // The repro: forceLogoutAt 10:37:46, sign-in again 10:39:15, but
    // metadata.lastSignInTime still said 10:36:59 (Firebase throttles it).
    test('the old forced sign-out does not end the new session', () {
      final forceLogoutAt = DateTime.utc(2026, 12, 20, 10, 37, 46, 120);
      final staleMetadata = DateTime.utc(2026, 12, 20, 10, 36, 59);
      final fromToken = SessionManagementService.sessionStartFromAuthTime(
        DateTime.utc(2026, 12, 20, 10, 39, 15),
      );
      // Before the fix: the stale metadata time signed the delegate out.
      expect(
        SessionManagementService.delegateForceLogoutApplies(
          requireReLogin: false,
          forceLogoutAt: forceLogoutAt,
          authLastSignIn: staleMetadata,
        ),
        isTrue,
      );
      expect(
        SessionManagementService.delegateForceLogoutApplies(
          requireReLogin: false,
          forceLogoutAt: forceLogoutAt,
          authLastSignIn: fromToken,
        ),
        isFalse,
      );
    });

    test('a stamp in the same second, before the sign-in, does not count', () {
      final start = SessionManagementService.sessionStartFromAuthTime(
        DateTime.utc(2026, 12, 20, 10, 39, 15),
      )!;
      expect(
        SessionManagementService.forceLogoutApplies(
          DateTime.utc(2026, 12, 20, 10, 39, 15, 400),
          start,
        ),
        isFalse,
      );
    });

    test('a forced sign-out after the new sign-in still signs out', () {
      final start = SessionManagementService.sessionStartFromAuthTime(
        DateTime.utc(2026, 12, 20, 10, 39, 15),
      );
      final later = DateTime.utc(2026, 12, 20, 10, 41, 2);
      expect(
        SessionManagementService.delegateForceLogoutApplies(
          requireReLogin: true,
          forceLogoutAt: later,
          authLastSignIn: start,
        ),
        isTrue,
      );
      // Company-wide and global resets compare with the same start.
      expect(
        SessionManagementService.forceLogoutApplies(later, start!),
        isTrue,
      );
    });
  });

  group('start with nothing remembered (TAS-1073)', () {
    late MockCheckAutoLogin checkAutoLogin;
    late MockLogout logout;

    setUpAll(() {
      registerFallbackValue(FakeNoParams());
      registerFallbackValue(const LogoutParams());
    });

    setUp(() {
      checkAutoLogin = MockCheckAutoLogin();
      logout = MockLogout();
      when(() => logout(any())).thenAnswer((_) async => const Right(null));
    });

    AuthBloc build({Future<bool> Function()? hasAuthUser}) => AuthBloc(
      loginUseCase: MockLogin(),
      checkAutoLoginUseCase: checkAutoLogin,
      logoutUseCase: logout,
      cacheDelegateUseCase: MockCacheDelegate(),
      cacheAllDelegatesUseCase: MockCacheAllDelegates(),
      hasAuthUser: hasAuthUser,
      sessionCheck: (_) async => const SessionVerificationResult.valid(),
      deviceCheck: (_) async => _ok,
    );

    Future<List<AuthState>> run(AuthBloc bloc) async {
      final states = <AuthState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(CheckAutoLoginRequested());
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await sub.cancel();
      await bloc.close();
      return states;
    }

    test('a Firebase user left over is signed out, with no message', () async {
      when(
        () => checkAutoLogin(any()),
      ).thenAnswer((_) async => const Right<Failure, Delegate?>(null));
      final states = await run(build(hasAuthUser: () async => true));
      expect(states.last, const AuthUnauthenticated());
      verify(() => logout(any())).called(1);
    });

    test('no Firebase user: nothing more to sign out', () async {
      when(
        () => checkAutoLogin(any()),
      ).thenAnswer((_) async => const Right<Failure, Delegate?>(null));
      final states = await run(build(hasAuthUser: () async => false));
      expect(states.last, const AuthUnauthenticated());
      verifyNever(() => logout(any()));
    });

    test('a failed cache read signs nobody out', () async {
      when(() => checkAutoLogin(any())).thenAnswer(
        (_) async =>
            const Left<Failure, Delegate?>(CacheFailure('read failed')),
      );
      final states = await run(build(hasAuthUser: () async => true));
      expect(states.last, const AuthUnauthenticated());
      verifyNever(() => logout(any()));
    });

    test('a failing user check signs nobody out', () async {
      when(
        () => checkAutoLogin(any()),
      ).thenAnswer((_) async => const Right<Failure, Delegate?>(null));
      final states = await run(
        build(hasAuthUser: () async => throw StateError('x')),
      );
      expect(states.last, const AuthUnauthenticated());
      verifyNever(() => logout(any()));
    });
  });
}
