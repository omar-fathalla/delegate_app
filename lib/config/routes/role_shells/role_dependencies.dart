// DI registrations used only by the role shells that are deferred on web
// (TAS-528). On web they run after the shell's loadLibrary(); on mobile and
// in tests [registerRoleDependenciesEagerly] runs them inside di.init, as
// before. Main code (router, HR web, login) must never resolve these types.
import 'package:delegate_app/features/admin/domain/usecases/create_admin.dart';
import 'package:delegate_app/features/admin/domain/usecases/delete_admin_user.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_admins.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_companies.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_companies_for_org.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_marketing_employees.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_organizations.dart';
import 'package:delegate_app/features/admin/domain/usecases/suspend_admin_user.dart';
import 'package:delegate_app/features/admin/domain/usecases/update_admin_user.dart';
import 'package:delegate_app/features/admin/presentation/bloc/create_admin_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/manage_admins_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/manage_marketing_bloc.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/domain/marketing_company_scope.dart';
import 'package:delegate_app/features/marketing_search/data/datasources/marketing_search_remote_datasource.dart';
import 'package:delegate_app/features/marketing_search/data/repositories/marketing_search_repository_impl.dart';
import 'package:delegate_app/features/marketing_search/domain/repositories/marketing_search_repository.dart';
import 'package:delegate_app/features/marketing_search/domain/usecases/search_company_by_code.dart';
import 'package:delegate_app/features/marketing_search/domain/usecases/search_delegate_by_name.dart';
import 'package:delegate_app/features/marketing_search/domain/usecases/search_delegate_by_phone.dart';
import 'package:delegate_app/features/marketing_search/presentation/bloc/marketing_search_bloc.dart';
import 'package:delegate_app/features/private_label/private_label_injection.dart';
import 'package:delegate_app/injection_container.dart';

/// Idempotent: every deferred shell calls it after its loadLibrary(). Keyed
/// on GetIt itself (the LAST type registered below), so a test that resets
/// [sl] gets the set again and a half-finished run is not taken as done.
void initRoleDependencies() {
  if (sl.isRegistered<MarketingSearchRemoteDataSource>()) return;

  // ! Features - Admin (super admin / organization admin tools)
  sl.registerFactory(
    () => CreateAdminBloc(
      createAdmin: sl(),
      getOrganizations: sl(),
      getCompaniesForOrg: sl(),
    ),
  );
  sl.registerFactory(
    () => ManageAdminsBloc(
      getAdmins: sl(),
      deleteAdminUser: sl(),
      suspendAdminUser: sl(),
      updateAdminUser: sl(),
    ),
  );
  sl.registerFactory(
    () =>
        ManageMarketingBloc(getMarketingEmployees: sl(), adminRepository: sl()),
  );
  sl.registerLazySingleton(() => CreateAdmin(sl()));
  sl.registerLazySingleton(() => GetAdmins(sl()));
  sl.registerLazySingleton(() => GetOrganizations(sl()));
  sl.registerLazySingleton(() => GetCompaniesForOrg(sl()));
  sl.registerLazySingleton(() => DeleteAdminUser(sl()));
  sl.registerLazySingleton(() => SuspendAdminUser(sl()));
  sl.registerLazySingleton(() => UpdateAdminUser(sl()));
  sl.registerLazySingleton(() => GetMarketingEmployees(sl()));
  sl.registerLazySingleton(() => GetCompanies(sl()));

  // ! Features - Private Label (توثيق يومي + KPI شهري)
  initPrivateLabelDependencies();

  // ! Features - Marketing
  sl.registerLazySingleton(
    () => FloorVerificationService(prefs: sl(), firestore: sl()),
  );

  // ! Features - Marketing Search
  // Bloc
  sl.registerFactory(
    () => MarketingSearchBloc(
      searchCompanyByCode: sl(),
      searchDelegateByPhone: sl(),
      searchDelegateByName: sl(),
    ),
  );

  // Use cases
  sl.registerLazySingleton(() => SearchCompanyByCode(sl()));
  sl.registerLazySingleton(() => SearchDelegateByPhone(sl()));
  sl.registerLazySingleton(() => SearchDelegateByName(sl()));

  // Repository
  sl.registerLazySingleton<MarketingSearchRepository>(
    () => MarketingSearchRepositoryImpl(remoteDataSource: sl()),
  );

  // Data source
  sl.registerLazySingleton<MarketingSearchRemoteDataSource>(
    () => MarketingSearchRemoteDataSourceImpl(
      firestore: sl(),
      // TAS-484: company-bound marketing stays on its company.
      // TAS-548: the current session first; the saved copy only exists
      // with «تذكرني».
      companyScope: () => marketingCompanyScope(
        CurrentSession.orFallback(
          () => sl<AuthLocalDataSource>().getCachedDelegateData(),
        ),
      ),
    ),
  );
}
