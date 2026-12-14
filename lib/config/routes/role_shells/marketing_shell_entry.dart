// Deferred on web (TAS-528): the marketing home.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_main_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

void initDependencies() => initRoleDependencies();

Widget buildMarketingHome({required Delegate delegate}) =>
    MarketingMainScreen(delegate: delegate);
