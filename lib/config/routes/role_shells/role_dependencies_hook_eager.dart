import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';

/// Mobile and tests: the role shells are normal imports, so their DI is
/// registered with the rest of di.init (unchanged behaviour).
void registerRoleDependenciesEagerly() => initRoleDependencies();
