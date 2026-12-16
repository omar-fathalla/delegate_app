// Deferred on web (TAS-528): the marketing search page.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';
import 'package:delegate_app/features/marketing_search/presentation/pages/marketing_search_screen.dart';

void initDependencies() => initRoleDependencies();

Widget buildMarketingSearch({required String? organizationUID}) =>
    MarketingSearchScreen(organizationUID: organizationUID);
