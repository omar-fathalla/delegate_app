// Deferred on web (TAS-528): the accountant home.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';
import 'package:delegate_app/features/accountant/presentation/pages/accountant_main_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

void initDependencies() => initRoleDependencies();

Widget buildAccountantHome({required Delegate delegate}) =>
    AccountantMainScreen(delegate: delegate);
