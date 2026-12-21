// TAS-548: a company-bound marketing account that signs in without «تذكرني»
// has no saved delegate, so the TAS-484 company scope read null and the
// search went chain-wide (denied by the rules). The scope now reads the
// signed-in user kept in memory first.
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/core/usecases/usecase.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_all_delegates.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_delegate.dart';
import 'package:delegate_app/features/auth/domain/usecases/check_auto_login.dart';
import 'package:delegate_app/features/auth/domain/usecases/login.dart';
import 'package:delegate_app/features/auth/domain/usecases/logout.dart';
import 'package:delegate_app/features/auth/domain/usecases/refresh_cached_delegate.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/features/marketing/domain/marketing_company_scope.dart';
import 'package:delegate_app/features/marketing_search/data/datasources/marketing_search_remote_datasource.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockLogin extends Mock implements Login {}

class _MockCheckAutoLogin extends Mock implements CheckAutoLogin {}

class _MockLogout extends Mock implements Logout {}

class _MockCacheDelegate extends Mock implements CacheDelegate {}

class _MockCacheAllDelegates extends Mock implements CacheAllDelegates {}

class _FakeNoParams extends Fake implements NoParams {}

const org = 'seed-fake-hr-org';
const coA = 'seed-fake-co-alpha';
const coB = 'seed-fake-co-beta';

DelegateModel user(String role, {String companyUID = '', String uid = ''}) =>
    DelegateModel.fromJson({
      'uid': uid.isEmpty ? 'u-$role' : uid,
      'fullName': 'fake $role',
      'phoneNumber': '01000000007',
      'organizationUID': org,
      'companyUID': companyUID,
      'role': role,
    }, uid.isEmpty ? 'u-$role' : uid);

Future<FakeFirebaseFirestore> seed() async {
  final db = FakeFirebaseFirestore();
  for (final (co, tag) in [(coA, 'alpha'), (coB, 'beta')]) {
    await db.doc('organizations/$org/companies/$co').set({'name': 'co-$tag'});
    for (final n in [1, 2]) {
      await db
          .doc('organizations/$org/companies/$co/delegates/del-$tag-$n')
          .set({
            'fullName': 'Fake Delegate $tag $n',
            'phoneNumber': '0100000${tag == 'alpha' ? 1 : 2}00$n',
            'organizationUID': org,
            'companyUID': co,
            'status': 'active',
          });
    }
  }
  return db;
}

void main() {
  late AuthLocalDataSource local;

  // Same closure as injection_container.dart (TAS-548).
  String? scope() => marketingCompanyScope(
    CurrentSession.orFallback(local.getCachedDelegateData),
  );

  setUpAll(() {
    registerFallbackValue(_FakeNoParams());
    registerFallbackValue(const LogoutParams());
    registerFallbackValue(const LoginParams(phoneNumber: '', password: ''));
    registerFallbackValue(user('marketing'));
    registerFallbackValue(<DelegateModel>[]);
  });

  // CurrentSession is a static: never leak a session into the next test.
  tearDown(CurrentSession.reset);

  setUp(() async {
    CurrentSession.reset();
    SharedPreferences.setMockInitialValues({});
    local = AuthLocalDataSourceImpl(
      sharedPreferences: await SharedPreferences.getInstance(),
    );
  });

  AuthBloc bloc(
    CheckAutoLogin check,
    Logout logout, {
    Login? login,
    CacheDelegate? cache,
    CacheAllDelegates? cacheAll,
  }) => AuthBloc(
    loginUseCase: login ?? _MockLogin(),
    checkAutoLoginUseCase: check,
    logoutUseCase: logout,
    cacheDelegateUseCase: cache ?? _MockCacheDelegate(),
    cacheAllDelegatesUseCase: cacheAll ?? _MockCacheAllDelegates(),
    hasAuthUser: () async => true,
    sessionCheck: (_) async => const SessionVerificationResult.valid(),
    deviceCheck: (_) async => const DeviceVerificationResult(
      status: DeviceVerificationStatus.bypassed,
    ),
  );

  group('current session (TAS-548)', () {
    test(
      'signed in without «تذكرني»: nothing saved, scope is the company',
      () async {
        final mk = user('marketing', companyUID: coA);
        final check = _MockCheckAutoLogin();
        final logout = _MockLogout();
        when(() => check(any())).thenAnswer((_) async => Right(mk));
        when(() => logout(any())).thenAnswer((_) async => const Right(null));
        final b = bloc(check, logout);
        b.add(CheckAutoLoginRequested());
        await b.stream.firstWhere((s) => s is AuthAuthenticated);

        expect(local.getCachedDelegateData(), isNull);
        expect(scope(), coA);

        b.add(const LogoutRequested());
        await b.stream.firstWhere((s) => s is AuthUnauthenticated);
        expect(CurrentSession.delegate, isNull);
        expect(scope(), isNull);
        await b.close();
      },
    );

    // Grok note 1: the exact path that broke the Maestro journey
    // (`_continueAfterCredentials` with rememberMe false).
    test(
      'LoginRequested(rememberMe: false): no cache, scope is the company',
      () async {
        final mk = user('marketing', companyUID: coA);
        final login = _MockLogin();
        final cache = _MockCacheDelegate();
        final cacheAll = _MockCacheAllDelegates();
        when(() => login(any())).thenAnswer((_) async => Right([mk]));
        when(() => cacheAll(any())).thenAnswer((_) async => const Right(null));
        final b = bloc(
          _MockCheckAutoLogin(),
          _MockLogout(),
          login: login,
          cache: cache,
          cacheAll: cacheAll,
        );
        b.add(
          const LoginRequested(
            phoneNumber: '01000000007',
            password: 'fake-not-a-secret',
          ),
        );
        final state = await b.stream.firstWhere(
          (s) => s is AuthAuthenticated || s is AuthError,
        );

        expect(state, isA<AuthAuthenticated>());
        verify(
          () => login(
            any(
              that: isA<LoginParams>().having(
                (p) => p.rememberMe,
                'rememberMe',
                isFalse,
              ),
            ),
          ),
        ).called(1);
        verifyNever(() => cache(any()));
        expect(local.getCachedDelegateData(), isNull);
        expect(scope(), coA);
        await b.close();
      },
    );

    test(
      'OrganizationSelected(rememberMe: false): scope is that company',
      () async {
        final cache = _MockCacheDelegate();
        final b = bloc(_MockCheckAutoLogin(), _MockLogout(), cache: cache);
        b.add(
          OrganizationSelected(
            delegate: user('marketing', companyUID: coB),
            rememberMe: false,
          ),
        );
        await b.stream.firstWhere((s) => s is AuthAuthenticated);

        verifyNever(() => cache(any()));
        expect(local.getCachedDelegateData(), isNull);
        expect(scope(), coB);
        await b.close();
      },
    );

    test('a chain switch (cacheDelegateData) moves the session too', () async {
      CurrentSession.set(user('marketing', companyUID: coA));
      await local.cacheDelegateData(user('marketing', companyUID: coB));
      expect(scope(), coB);
      await local.clearCachedData();
      expect(CurrentSession.delegate, isNull);
    });

    test('no session falls back to the saved copy («تذكرني» on)', () async {
      await local.cacheDelegateData(user('marketing', companyUID: coA));
      CurrentSession.reset();
      expect(scope(), coA);
    });

    test('chain marketing stays chain-wide from the session', () {
      CurrentSession.set(user('marketing'));
      expect(scope(), isNull);
    });
  });

  // TAS-831: an update outside login (profile, photo, chain switch, fresh
  // names) must not remember a user who did not choose «تذكرني».
  group('refresh without «تذكرني» (TAS-831)', () {
    DelegateModel other() => DelegateModel.fromJson({
      'uid': 'u-someone-else',
      'fullName': 'fake other',
      'phoneNumber': '01000000099',
      'organizationUID': org,
      'role': 'marketing',
    }, 'u-someone-else');

    test(
      'no saved copy: refresh moves the session but saves nothing',
      () async {
        CurrentSession.set(user('marketing', companyUID: coA));
        await local.refreshCachedDelegateData(
          user('marketing', companyUID: coB),
        );
        expect(local.getCachedDelegateData(), isNull);
        expect(CurrentSession.delegate?.companyUID, coB);
      },
    );

    test('saved copy («تذكرني»): refresh writes it', () async {
      await local.cacheDelegateData(user('marketing', companyUID: coA));
      await local.refreshCachedDelegateData(user('marketing', companyUID: coB));
      expect(local.getCachedDelegateData()?.companyUID, coB);
      expect(CurrentSession.delegate?.companyUID, coB);
    });

    test('another chain copy of the same person (other uid, same phone) is '
        'the same session', () async {
      CurrentSession.set(user('marketing', companyUID: coA));
      await local.refreshCachedDelegateData(
        user('marketing', companyUID: coB, uid: 'u-chain-b'),
      );
      expect(CurrentSession.delegate?.uid, 'u-chain-b');
    });

    test('the same phone in another format is the same person', () {
      final a = user('marketing');
      final b = DelegateModel.fromJson({
        ...a.toLocalJson(),
        'uid': 'u-chain-b',
        'phoneNumber': '+201000000007',
      }, 'u-chain-b');
      expect(isSameSignedInPerson(a, b), isTrue);
      expect(
        isSameSignedInPerson(
          a,
          DelegateModel.fromJson({
            'uid': 'x',
            'phoneNumber': '01000000099',
          }, 'x'),
        ),
        isFalse,
      );
    });

    test('a chain switch the user picked moves a running session, and does '
        'nothing after logout', () async {
      final refresh = RefreshCachedDelegate(local);
      CurrentSession.set(user('marketing', companyUID: coA));
      await refresh(other());
      expect(CurrentSession.delegate?.uid, 'u-someone-else');
      expect(local.getCachedDelegateData(), isNull);
      CurrentSession.reset();
      await refresh(user('marketing', companyUID: coA));
      expect(CurrentSession.delegate, isNull);
    });

    test('no session (after logout) or another person: does nothing', () async {
      await local.refreshCachedDelegateData(user('marketing', companyUID: coA));
      expect(CurrentSession.delegate, isNull);
      expect(local.getCachedDelegateData(), isNull);

      await local.cacheDelegateData(user('marketing', companyUID: coA));
      await local.refreshCachedDelegateData(other());
      expect(CurrentSession.delegate?.uid, 'u-marketing');
      expect(local.getCachedDelegateData()?.uid, 'u-marketing');
    });

    test(
      'a late profile write after logout does not bring the user back',
      () async {
        await local.cacheDelegateData(user('marketing', companyUID: coA));
        await local.clearCachedData();
        await local.refreshCachedDelegateData(
          user('marketing', companyUID: coA),
        );
        expect(local.getCachedDelegateData(), isNull);
        expect(CurrentSession.delegate, isNull);
      },
    );

    test(
      'AuthDelegateUpdated keeps the user signed in without «تذكرني»',
      () async {
        final mk = user('marketing', companyUID: coA);
        final check = _MockCheckAutoLogin();
        when(() => check(any())).thenAnswer((_) async => Right(mk));
        final b = bloc(check, _MockLogout());
        b.add(CheckAutoLoginRequested());
        await b.stream.firstWhere((s) => s is AuthAuthenticated);

        final renamed = DelegateModel.fromJson({
          ...mk.toLocalJson(),
          'fullName': 'fake renamed',
        }, mk.uid);
        await local.refreshCachedDelegateData(renamed);
        b.add(const AuthDelegateUpdated());
        final next = await b.stream.firstWhere((s) => s is AuthAuthenticated);
        expect((next as AuthAuthenticated).delegate.fullName, 'fake renamed');
        expect(local.getCachedDelegateData(), isNull);
        verify(() => check(any())).called(1);

        b.add(AuthDelegateUpdated(other()));
        await Future<void>.delayed(Duration.zero);
        expect(
          (b.state as AuthAuthenticated).delegate.fullName,
          'fake renamed',
        );
        await b.close();
      },
    );

    test('LoginRequested(rememberMe: true) still saves the copy', () async {
      final mk = user('marketing', companyUID: coA);
      final login = _MockLogin();
      final cacheAll = _MockCacheAllDelegates();
      when(() => login(any())).thenAnswer((_) async => Right([mk]));
      when(() => cacheAll(any())).thenAnswer((_) async => const Right(null));
      final cache = CacheDelegate(AuthRepositoryForCache(local));
      final b = bloc(
        _MockCheckAutoLogin(),
        _MockLogout(),
        login: login,
        cache: cache,
        cacheAll: cacheAll,
      );
      b.add(
        const LoginRequested(
          phoneNumber: '01000000007',
          password: 'fake-not-a-secret',
          rememberMe: true,
        ),
      );
      await b.stream.firstWhere(
        (s) => s is AuthAuthenticated || s is AuthError,
      );
      expect(local.getCachedDelegateData()?.uid, mk.uid);
      await b.close();
    });

    test(
      'OrganizationSelected(rememberMe: true) still saves the copy',
      () async {
        final cache = CacheDelegate(AuthRepositoryForCache(local));
        final b = bloc(_MockCheckAutoLogin(), _MockLogout(), cache: cache);
        b.add(
          OrganizationSelected(
            delegate: user('marketing', companyUID: coB),
            rememberMe: true,
          ),
        );
        await b.stream.firstWhere((s) => s is AuthAuthenticated);
        expect(local.getCachedDelegateData()?.companyUID, coB);
        await b.close();
      },
    );
  });

  group('marketing screens without «تذكرني» (TAS-548)', () {
    setUp(() => CurrentSession.set(user('marketing', companyUID: coA)));

    test('search by name and phone stays on its company', () async {
      final db = await seed();
      final ds = MarketingSearchRemoteDataSourceImpl(
        firestore: db,
        companyScope: scope,
      );
      final byName = await ds.searchDelegateByName(
        organizationUID: org,
        name: 'Fake Delegate alpha 2',
      );
      expect(byName.items.map((d) => d.fullName), ['Fake Delegate alpha 2']);
      final own = await ds.searchDelegateByPhone(
        organizationUID: org,
        phoneNumber: '01000001002',
      );
      expect(own.items, hasLength(1));
      final sister = await ds.searchDelegateByPhone(
        organizationUID: org,
        phoneNumber: '01000002001',
      );
      expect(sister.items, isEmpty);
    });

    test('company lists and delegates show its own company only', () async {
      final db = await seed();
      final ds = MarketingRemoteDataSourceImpl(
        firestore: db,
        companyScope: scope,
      );
      expect((await ds.getCompanies(org)).map((c) => c['uid']), [coA]);
      final page = await ds.getCompaniesPaginated(org);
      expect((page['companies'] as List).map((c) => c['uid']), [coA]);
      final all = await ds.getDelegates(org, null);
      expect(all.map((d) => d.companyUID).toSet(), {coA});
      expect(await ds.getDelegates(org, coB), isEmpty);
    });
  });
}

/// The real cacheDelegate path (repository -> local data source) without the
/// rest of [AuthRepository].
class AuthRepositoryForCache extends Fake implements AuthRepository {
  AuthRepositoryForCache(this.local);
  final AuthLocalDataSource local;

  @override
  Future<Either<Failure, void>> cacheDelegate(Delegate delegate) async {
    await local.cacheDelegateData(delegate as DelegateModel);
    return const Right(null);
  }
}
