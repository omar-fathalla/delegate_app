// Deferred on web (TAS-528): the delegate / promoter home.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';
import 'package:delegate_app/features/home/presentation/pages/main_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

void initDependencies() => initRoleDependencies();

Widget buildDelegateHome({Key? key, required Delegate delegate}) =>
    MainScreen(key: key, delegate: delegate);
