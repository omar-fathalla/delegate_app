// TAS-528: DI of the deferred role shells (registered after loadLibrary()
// on web, inside di.init on mobile).
import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';
import 'package:delegate_app/config/routes/role_shells/role_dependencies_hook.dart';
import 'package:delegate_app/features/admin/presentation/bloc/create_admin_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/manage_admins_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/manage_marketing_bloc.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing_search/data/datasources/marketing_search_remote_datasource.dart';
import 'package:delegate_app/features/marketing_search/presentation/bloc/marketing_search_bloc.dart';
import 'package:delegate_app/features/private_label/presentation/bloc/private_label_bloc.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => sl.reset());
  tearDown(() => sl.reset());

  test('registers the role-only types, and twice is safe', () {
    initRoleDependencies();
    initRoleDependencies();
    expect(sl.isRegistered<CreateAdminBloc>(), isTrue);
    expect(sl.isRegistered<ManageAdminsBloc>(), isTrue);
    expect(sl.isRegistered<ManageMarketingBloc>(), isTrue);
    expect(sl.isRegistered<MarketingSearchBloc>(), isTrue);
    expect(sl.isRegistered<FloorVerificationService>(), isTrue);
    expect(sl.isRegistered<PrivateLabelBloc>(), isTrue);
  });

  test('a reset GetIt gets the set again', () {
    initRoleDependencies();
    sl.reset();
    initRoleDependencies();
    expect(sl.isRegistered<MarketingSearchBloc>(), isTrue);
  });

  test('outside the browser the hook registers them eagerly (mobile)', () {
    registerRoleDependenciesEagerly();
    expect(sl.isRegistered<ManageAdminsBloc>(), isTrue);
  });

  test('a half-finished run is not taken as done', () {
    initRoleDependencies();
    sl.unregister<MarketingSearchRemoteDataSource>();
    // The sentinel is the last registration, so a run that stopped before
    // it is retried (and fails loudly on the duplicate) instead of
    // returning early with types missing.
    expect(initRoleDependencies, throwsA(anything));
  });
}
