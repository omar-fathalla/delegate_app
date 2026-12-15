import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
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
  final tDelegate = Delegate(
    uid: '1',
    firstName: 'Test',
    middleName: 'User',
    lastName: 'Name',
    fullName: 'Test User Name',
    nationalityID: 'testPass',
    motherName: 'Mother',
    city: 'Cairo',
    phoneNumber: '01234567890',
    gender: DelegateGender.male,
    position: DelegatePosition.promoter,
    birthDate: DateTime(1990, 1, 1),
    organizationUID: 'org1',
    organizationName: 'Org',
    companyUID: 'comp1',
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
  );
  final tStaff = Delegate(
    uid: '1',
    firstName: 'Test',
    middleName: 'User',
    lastName: 'Name',
    fullName: 'Test User Name',
    nationalityID: 'testPass',
    motherName: 'Mother',
    city: 'Cairo',
    phoneNumber: '01234567890',
    gender: DelegateGender.male,
    position: DelegatePosition.promoter,
    birthDate: DateTime(1990, 1, 1),
    organizationUID: 'org1',
    organizationName: 'Org',
    companyUID: 'comp1',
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
    role: UserRole.hr,
  );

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
    when(() => checkAutoLogin(any())).thenAnswer((_) async => Right(tDelegate));
    AuthBloc.missingDocRechecks = const [Duration.zero, Duration.zero];
  });

  const removed = SessionVerificationResult.invalid(
    reason: SessionManagementService.removedMessage,
    messageKind: DelegateMessage.removed,
  );

  AuthBloc build({
    required Future<SessionVerificationResult> Function() session,
    Future<bool> Function()? authTokenRevoked,
    Future<void> Function()? signOutAuth,
  }) => AuthBloc(
    loginUseCase: MockLogin(),
    checkAutoLoginUseCase: checkAutoLogin,
    logoutUseCase: logout,
    cacheDelegateUseCase: MockCacheDelegate(),
    cacheAllDelegatesUseCase: MockCacheAllDelegates(),
    hasAuthUser: () async => true,
    authTokenRevoked: authTokenRevoked,
    signOutAuth: signOutAuth,
    sessionCheck: (_) => session(),
    deviceCheck: (_) async => _ok,
  );

  Future<List<AuthState>> signInThen(
    AuthBloc bloc,
    void Function() then,
  ) async {
    final states = <AuthState>[];
    final sub = bloc.stream.listen(states.add);
    bloc.add(CheckAutoLoginRequested());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    then();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await sub.cancel();
    await bloc.close();
    return states;
  }

  group('delegate doc deleted while signed in (TAS-1037)', () {
    test(
      'the re-check says removed: signed out with the removed message',
      () async {
        var checks = 0;
        var signedOut = 0;
        late AuthBloc bloc;
        bloc = build(
          session: () async =>
              ++checks == 1 ? const SessionVerificationResult.valid() : removed,
          signOutAuth: () async => signedOut++,
        );
        final states = await signInThen(
          bloc,
          () => bloc.add(DelegateDocMissingDetected(tDelegate)),
        );
        expect(states.whereType<AuthAuthenticated>(), isNotEmpty);
        expect(
          states.last,
          const AuthUnauthenticated(
            message: SessionManagementService.removedMessage,
            fromLogout: true,
            messageKind: DelegateMessage.removed,
          ),
        );
        expect(checks, 2);
        expect(signedOut, 1);
        verify(() => logout(any())).called(1);
      },
    );

    test(
      'the re-check is valid (another chain copy, or recreated): stays',
      () async {
        var checks = 0;
        late AuthBloc bloc;
        bloc = build(
          session: () async {
            checks++;
            return const SessionVerificationResult.valid();
          },
        );
        final states = await signInThen(
          bloc,
          () => bloc.add(DelegateDocMissingDetected(tDelegate)),
        );
        expect(states.last, AuthAuthenticated(delegate: tDelegate));
        expect(checks, 3); // sign-in + every re-check
        verifyNever(() => logout(any()));
      },
    );

    test('a move found by the re-check shows the move text', () async {
      const moved = SessionVerificationResult.invalid(
        reason: 'moved',
        companyChanged: true,
        newCompanyUID: 'c2',
      );
      var checks = 0;
      late AuthBloc bloc;
      bloc = build(
        session: () async =>
            ++checks == 1 ? const SessionVerificationResult.valid() : moved,
      );
      final states = await signInThen(
        bloc,
        () => bloc.add(DelegateDocMissingDetected(tDelegate)),
      );
      expect(
        states.last,
        const AuthUnauthenticated(message: 'moved', fromLogout: true),
      );
    });

    test('before sign-in the event does nothing', () async {
      var checks = 0;
      late AuthBloc bloc;
      bloc = build(
        session: () async {
          checks++;
          return removed;
        },
      );
      final states = <AuthState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(DelegateDocMissingDetected(tDelegate));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      await bloc.close();
      expect(checks, 0);
      expect(states, isEmpty);
    });
  });

  group('cold start with a revoked refresh token (TAS-1037)', () {
    test('refused refresh: back to login with the session-lost text', () async {
      final bloc = build(
        session: () async => const SessionVerificationResult.valid(),
        authTokenRevoked: () async => true,
      );
      final states = await signInThen(bloc, () {});
      expect(
        states.last,
        const AuthUnauthenticated(message: AuthBloc.sessionLostMessage),
      );
      verify(() => logout(any())).called(1);
    });

    test('token refreshes (or the network failed): stays signed in', () async {
      final bloc = build(
        session: () async => const SessionVerificationResult.valid(),
        authTokenRevoked: () async => false,
      );
      final states = await signInThen(bloc, () {});
      expect(states.last, AuthAuthenticated(delegate: tDelegate));
      verifyNever(() => logout(any()));
    });

    test('staff sessions are not refreshed here (delegates only)', () async {
      final staff = tStaff;
      when(() => checkAutoLogin(any())).thenAnswer((_) async => Right(staff));
      var asked = 0;
      final bloc = build(
        session: () async => const SessionVerificationResult.valid(),
        authTokenRevoked: () async {
          asked++;
          return true;
        },
      );
      final states = await signInThen(bloc, () {});
      expect(states.last, AuthAuthenticated(delegate: staff));
      expect(asked, 0);
    });
  });
}
