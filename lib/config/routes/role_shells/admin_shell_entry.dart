// Deferred on web (TAS-528): the company/organization/super admin home.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_main_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/web/admin_desktop/admin_desktop_shell_web.dart';

void initDependencies() => initRoleDependencies();

Widget buildAdminHome({
  required Delegate delegate,
  required bool useShell,
  required String? initialPage,
}) => useShell
    ? AdminDesktopShellWeb(delegate: delegate, initialPage: initialPage)
    : AdminMainScreen(delegate: delegate);
