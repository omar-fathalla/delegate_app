
import 'dart:async';

import 'package:dartz/dartz.dart';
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
  });

  AuthBloc build({
    Future<bool> Function()? hasAuthUser,
    Stream<bool>? authUserPresent,
  }) => AuthBloc(
        loginUseCase: MockLogin(),
        checkAutoLoginUseCase: checkAutoLogin,
        logoutUseCase: logout,
        cacheDelegateUseCase: MockCacheDelegate(),
        cacheAllDelegatesUseCase: MockCacheAllDelegates(),
        hasAuthUser: hasAuthUser,
        authUserPresent: authUserPresent,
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

  group('auto-login without a Firebase user (TAS-287)', () {
    test('cached delegate with no Firebase user goes back to login', () async {
      when(() => checkAutoLogin(any()))
          .thenAnswer((_) async => Right(tDelegate));
      final states = await run(build(hasAuthUser: () async => false));
      expect(
        states.last,
        const AuthUnauthenticated(message: AuthBloc.sessionLostMessage),
      );
      verify(() => logout(any())).called(1);
    });

    test('cached delegate with a Firebase user stays signed in', () async {
      when(() => checkAutoLogin(any()))
          .thenAnswer((_) async => Right(tDelegate));
      final states = await run(build(hasAuthUser: () async => true));
      expect(states.last, AuthAuthenticated(delegate: tDelegate));
      verifyNever(() => logout(any()));
    });

    // TAS-300: a cached staff session with no Firebase user is lost too.
    test('cached staff with no Firebase user goes back to login', () async {
      final staff = tStaff;
      when(() => checkAutoLogin(any())).thenAnswer((_) async => Right(staff));
      final states = await run(build(hasAuthUser: () async => false));
      // TAS-581: staff text says password, not the national ID.
      expect(
        states.last,
        const AuthUnauthenticated(message: AuthBloc.staffSessionLostMessage),
      );
      expect(
        AuthBloc.staffSessionLostMessage,
        isNot(contains('الرقم القومي')),
      );
      expect(AuthBloc.staffSessionLostMessage, contains('كلمة المرور'));
      verify(() => logout(any())).called(1);
    });

    test('cached staff with a Firebase user stays signed in', () async {
      final staff = tStaff;
      when(() => checkAutoLogin(any())).thenAnswer((_) async => Right(staff));
      final states = await run(build(hasAuthUser: () async => true));
      expect(states.last, AuthAuthenticated(delegate: staff));
      verifyNever(() => logout(any()));
    });

    test('no check wired keeps the old behaviour', () async {
      when(() => checkAutoLogin(any()))
          .thenAnswer((_) async => Right(tDelegate));
      final states = await run(build());
      expect(states.last, AuthAuthenticated(delegate: tDelegate));
    });
  });

  // TAS-583: the Firebase user goes away while the app is signed in.
  group('user lost while signed in (TAS-583)', () {
    late StreamController<bool> present;
    late bool hasUser;

    setUp(() {
      present = StreamController<bool>.broadcast();
      hasUser = true;
      AuthBloc.sessionLostGrace = Duration.zero;
    });
    tearDown(() async {
      AuthBloc.sessionLostGrace = const Duration(seconds: 2);
      await present.close();
    });

    Future<(AuthBloc, List<AuthState>)> signedIn(Delegate who) async {
      when(() => checkAutoLogin(any())).thenAnswer((_) async => Right(who));
      final bloc = build(
        hasAuthUser: () async => hasUser,
        authUserPresent: present.stream,
      );
      final states = <AuthState>[];
      bloc.stream.listen(states.add);
      bloc.add(CheckAutoLoginRequested());
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(states.last, AuthAuthenticated(delegate: who));
      return (bloc, states);
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 50));

    test('staff: back to login once, with the staff text', () async {
      final (bloc, states) = await signedIn(tStaff);
      hasUser = false;
      present.add(false);
      present.add(false); // a repeat must not emit twice
      await settle();
      final lost = states.whereType<AuthUnauthenticated>().toList();
      expect(lost, [
        const AuthUnauthenticated(
          message: AuthBloc.staffSessionLostMessage,
          fromLogout: true,
        ),
      ]);
      verify(() => logout(any())).called(1);
      await bloc.close();
    });

    test('delegate: back to login with the delegate text', () async {
      final (bloc, states) = await signedIn(tDelegate);
      hasUser = false;
      present.add(false);
      await settle();
      expect(
        states.last,
        const AuthUnauthenticated(
          message: AuthBloc.sessionLostMessage,
          fromLogout: true,
        ),
      );
      await bloc.close();
    });

    test('a user that comes back before the check keeps the session',
        () async {
      final (bloc, states) = await signedIn(tStaff);
      present.add(false); // hasUser stays true: e.g. a re-sign-in
      await settle();
      expect(states.last, AuthAuthenticated(delegate: tStaff));
      verifyNever(() => logout(any()));
      await bloc.close();
    });

    test('explicit logout passing through null shows no session-lost text',
        () async {
      final (bloc, states) = await signedIn(tStaff);
      bloc.add(const LogoutRequested());
      await Future<void>.delayed(const Duration(milliseconds: 500));
      hasUser = false;
      present.add(false);
      await settle();
      final lost = states.whereType<AuthUnauthenticated>().toList();
      expect(lost, [const AuthUnauthenticated(fromLogout: true)]);
      await bloc.close();
    });

    test('null before sign-in (startup, login, OTP) is ignored', () async {
      final bloc = build(
        hasAuthUser: () async => false,
        authUserPresent: present.stream,
      );
      final states = <AuthState>[];
      bloc.stream.listen(states.add);
      present.add(false);
      await settle();
      expect(states, isEmpty);
      verifyNever(() => logout(any()));
      await bloc.close();
    });
  });
}
