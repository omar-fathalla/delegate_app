// TAS-946: the list of the user's chain copies (`cachedAllDelegates`: phone,
// national ID, mother's name, birth date per chain) stays on the device only
// when «تذكرني» saved the user. Without it the list lives in memory for this
// run (the camera, attendance, home, profile and chain switcher still read
// it), a list left by an older build is removed, and a late refresh after
// logout writes nothing.
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/core/usecases/usecase.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/domain/delegate_otp_config.dart';
import 'package:delegate_app/features/auth/domain/mfa_required_failure.dart';
import 'package:delegate_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_all_delegates.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_delegate.dart';
import 'package:delegate_app/features/auth/domain/usecases/check_auto_login.dart';
import 'package:delegate_app/features/auth/domain/usecases/login.dart';
import 'package:delegate_app/features/auth/domain/usecases/logout.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockLogin extends Mock implements Login {}

class _MockCheckAutoLogin extends Mock implements CheckAutoLogin {}

class _MockLogout extends Mock implements Logout {}

class _MockRepo extends Mock implements AuthRepository {}

class _FakeNoParams extends Fake implements NoParams {}

const _phone = '01000000046';

DelegateModel _copy(
  String org, {
  String uid = '',
  String phone = _phone,
  String nid = '29501010000046',
  String role = 'delegate',
}) => DelegateModel.fromJson({
  'uid': uid.isEmpty ? 'fake-tas946-$org' : uid,
  'fullName': 'مندوب تجريبي',
  'phoneNumber': phone,
  'nationalityID': nid,
  'motherName': 'أم تجريبية',
  'organizationUID': org,
  'organizationName': 'سلسلة $org',
  'companyUID': 'seed-fake-co',
  'role': role,
  'status': 'active',
}, uid.isEmpty ? 'fake-tas946-$org' : uid);

final _chainA = _copy('o-a');
final _chainB = _copy('o-b');
final _otherPerson = _copy(
  'o-c',
  uid: 'fake-tas946-other',
  phone: '01000000047',
  nid: '29501010000047',
);

void main() {
  late SharedPreferences prefs;
  late AuthLocalDataSourceImpl local;
  late _MockRepo repo;
  late _MockLogin login;
  late _MockLogout logout;
  late _MockCheckAutoLogin check;
  late bool otpWas;

  setUpAll(() {
    registerFallbackValue(_FakeNoParams());
    registerFallbackValue(const LogoutParams());
    registerFallbackValue(const LoginParams(phoneNumber: '', password: ''));
    registerFallbackValue(_chainA as Delegate);
    registerFallbackValue(<Delegate>[]);
  });

  setUp(() async {
    otpWas = DelegateOtpConfig.enabled;
    DelegateOtpConfig.enabled = false;
    CurrentSession.reset();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    local = AuthLocalDataSourceImpl(sharedPreferences: prefs);
    // The real use cases over a repository that writes to the real local
    // data source, so the test sees what lands in SharedPreferences.
    repo = _MockRepo();
    when(() => repo.cacheAllDelegates(any())).thenAnswer((inv) async {
      final list = inv.positionalArguments[0] as List<Delegate>;
      await local.cacheAllDelegatesData(list.cast<DelegateModel>());
      return const Right(null);
    });
    when(() => repo.cacheDelegate(any())).thenAnswer((inv) async {
      await local.cacheDelegateData(
        inv.positionalArguments[0] as DelegateModel,
      );
      return const Right(null);
    });
    login = _MockLogin();
    logout = _MockLogout();
    check = _MockCheckAutoLogin();
    when(() => logout(any())).thenAnswer((_) async {
      await local.clearCachedData();
      return const Right(null);
    });
  });

  tearDown(() {
    DelegateOtpConfig.enabled = otpWas;
    CurrentSession.reset();
  });

  AuthBloc bloc() => AuthBloc(
    loginUseCase: login,
    checkAutoLoginUseCase: check,
    logoutUseCase: logout,
    cacheDelegateUseCase: CacheDelegate(repo),
    cacheAllDelegatesUseCase: CacheAllDelegates(repo),
    // Same wiring as injection_container.dart.
    forgetUnsavedAllDelegates: local.forgetUnsavedAllDelegates,
    hasAuthUser: () async => true,
    sessionCheck: (_) async => const SessionVerificationResult.valid(),
    deviceCheck: (_) async => const DeviceVerificationResult(
      status: DeviceVerificationStatus.bypassed,
    ),
  );

  List<String> savedOrgs() {
    final raw = prefs.getString(cachedAllDelegatesKey);
    if (raw == null) return const [];
    return (json.decode(raw) as List)
        .map((e) => (e as Map)['organizationUID'] as String)
        .toList();
  }

  List<String> heldOrgs() =>
      local.getCachedAllDelegatesData().map((d) => d.organizationUID).toList();

  LoginRequested request({required bool remember}) => LoginRequested(
    phoneNumber: _phone,
    password: 'fake-not-a-secret',
    rememberMe: remember,
  );

  group('login', () {
    test(
      'without «تذكرني»: nothing on the device, the list is in memory',
      () async {
        when(() => login(any())).thenAnswer((_) async => Right([_chainA]));
        final b = bloc();
        b.add(request(remember: false));
        await b.stream.firstWhere((s) => s is AuthAuthenticated);

        expect(prefs.getString(cachedAllDelegatesKey), isNull);
        expect(prefs.getString(cachedDelegateKey), isNull);
        expect(heldOrgs(), ['o-a']);
        await b.close();
      },
    );

    test('with «تذكرني»: the list is saved with the user', () async {
      when(() => login(any())).thenAnswer((_) async => Right([_chainA]));
      final b = bloc();
      b.add(request(remember: true));
      await b.stream.firstWhere((s) => s is AuthAuthenticated);

      expect(prefs.getString(cachedDelegateKey), isNotNull);
      expect(savedOrgs(), ['o-a']);
      await b.close();
    });

    test('several chains, picked without «تذكرني»: nothing saved', () async {
      when(
        () => login(any()),
      ).thenAnswer((_) async => Right([_chainA, _chainB]));
      final b = bloc();
      b.add(request(remember: false));
      final pick =
          await b.stream.firstWhere(
                (s) => s is AuthOrganizationSelectionRequired,
              )
              as AuthOrganizationSelectionRequired;
      expect(prefs.getString(cachedAllDelegatesKey), isNull);

      b.add(
        OrganizationSelected(delegate: pick.delegates.last, rememberMe: false),
      );
      await b.stream.firstWhere((s) => s is AuthAuthenticated);

      expect(prefs.getString(cachedAllDelegatesKey), isNull);
      expect(heldOrgs(), ['o-a', 'o-b']);
      await b.close();
    });

    test('several chains, picked with «تذكرني»: both chains saved', () async {
      when(
        () => login(any()),
      ).thenAnswer((_) async => Right([_chainA, _chainB]));
      final b = bloc();
      b.add(request(remember: true));
      final pick =
          await b.stream.firstWhere(
                (s) => s is AuthOrganizationSelectionRequired,
              )
              as AuthOrganizationSelectionRequired;
      // Not saved before the chain is picked (that is where the user is).
      expect(prefs.getString(cachedAllDelegatesKey), isNull);

      b.add(
        OrganizationSelected(delegate: pick.delegates.last, rememberMe: true),
      );
      await b.stream.firstWhere((s) => s is AuthAuthenticated);

      expect(savedOrgs(), ['o-a', 'o-b']);
      await b.close();
    });
  });

  group('MFA (staff TOTP)', () {
    final staff = _copy('o-a', role: 'hr');

    Future<void> mfaLogin(AuthBloc b, {required bool remember}) async {
      when(() => login(any())).thenAnswer(
        (_) async => Left(
          MfaRequiredFailure(resolve: (_) async {}, pendingDelegates: [staff]),
        ),
      );
      when(() => login.resolveSignedInStaff(any(), any())).thenAnswer(
        (inv) async => Right(inv.positionalArguments[1] as List<Delegate>),
      );
      b.add(request(remember: remember));
      await b.stream.firstWhere((s) => s is AuthMfaRequired);
      b.add(const MfaVerified());
      await b.stream.firstWhere((s) => s is AuthAuthenticated);
    }

    test('without «تذكرني»: nothing on the device', () async {
      final b = bloc();
      await mfaLogin(b, remember: false);
      expect(prefs.getString(cachedAllDelegatesKey), isNull);
      expect(heldOrgs(), ['o-a']);
      await b.close();
    });

    test('with «تذكرني»: saved', () async {
      final b = bloc();
      await mfaLogin(b, remember: true);
      expect(savedOrgs(), ['o-a']);
      await b.close();
    });
  });

  group('old data and logout', () {
    test(
      'auto-login with no saved user removes a list an older build left',
      () async {
        SharedPreferences.setMockInitialValues({
          cachedAllDelegatesKey: json.encode([_chainA.toLocalJson()]),
        });
        prefs = await SharedPreferences.getInstance();
        local = AuthLocalDataSourceImpl(sharedPreferences: prefs);
        when(
          () => check(any()),
        ).thenAnswer((_) async => const Left(CacheFailure('no user')));
        final b = bloc();
        b.add(CheckAutoLoginRequested());
        await b.stream.firstWhere((s) => s is AuthUnauthenticated);
        await pumpEventQueue();

        expect(prefs.getString(cachedAllDelegatesKey), isNull);
        verifyNever(() => logout(any()));
        await b.close();
      },
    );

    test('a remembered user keeps the saved list through auto-login', () async {
      SharedPreferences.setMockInitialValues({
        cachedDelegateKey: json.encode(_chainA.toLocalJson()),
        cachedAllDelegatesKey: json.encode([
          _chainA.toLocalJson(),
          _chainB.toLocalJson(),
        ]),
      });
      prefs = await SharedPreferences.getInstance();
      local = AuthLocalDataSourceImpl(sharedPreferences: prefs);
      when(() => check(any())).thenAnswer((_) async => Right(_chainA));
      final b = bloc();
      b.add(CheckAutoLoginRequested());
      await b.stream.firstWhere((s) => s is AuthAuthenticated);

      expect(savedOrgs(), ['o-a', 'o-b']);
      expect(heldOrgs(), ['o-a', 'o-b']);
      await b.close();
    });

    test('logout drops the in-memory list', () async {
      when(() => login(any())).thenAnswer((_) async => Right([_chainA]));
      final b = bloc();
      b.add(request(remember: false));
      await b.stream.firstWhere((s) => s is AuthAuthenticated);
      expect(heldOrgs(), ['o-a']);

      b.add(const LogoutRequested());
      await b.stream.firstWhere((s) => s is AuthUnauthenticated);

      expect(heldOrgs(), isEmpty);
      await b.close();
    });
  });

  group('refresh after sign-in (main screen `_adoptLatest`)', () {
    test('after logout: writes nothing, not even to memory', () async {
      // Remembered user, then logout, then the network read finishes.
      CurrentSession.set(_chainA);
      await local.cacheDelegateData(_chainA);
      await local.cacheAllDelegatesData([_chainA]);
      await local.clearCachedData();

      await local.refreshCachedAllDelegatesData([_chainA, _chainB]);

      expect(prefs.getString(cachedAllDelegatesKey), isNull);
      expect(heldOrgs(), isEmpty);
    });

    test('not remembered: memory only', () async {
      CurrentSession.set(_chainA);
      await local.refreshCachedAllDelegatesData([_chainA, _chainB]);

      expect(prefs.getString(cachedAllDelegatesKey), isNull);
      expect(heldOrgs(), ['o-a', 'o-b']);
    });

    test('remembered: the new chain is saved', () async {
      await local.cacheDelegateData(_chainA);
      await local.refreshCachedAllDelegatesData([_chainA, _chainB]);

      expect(savedOrgs(), ['o-a', 'o-b']);
    });

    test("another person's list is ignored", () async {
      await local.cacheDelegateData(_chainA);
      await local.cacheAllDelegatesData([_chainA]);

      await local.refreshCachedAllDelegatesData([_otherPerson]);

      expect(savedOrgs(), ['o-a']);
      expect(heldOrgs(), ['o-a']);
    });
  });

  test('a saved user of another person does not save this list', () async {
    // e.g. a device-mismatch login left another user's saved copy.
    await local.cacheDelegateData(_otherPerson);
    CurrentSession.reset();

    await local.cacheAllDelegatesData([_chainA]);

    expect(prefs.getString(cachedAllDelegatesKey), isNull);
    expect(heldOrgs(), ['o-a']);
  });
}
