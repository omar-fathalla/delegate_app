// Mobile and tests: normal imports, built synchronously (unchanged).
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/accountant_shell_entry.dart'
    as accountant;
import 'package:delegate_app/config/routes/role_shells/admin_shell_entry.dart'
    as admin;
import 'package:delegate_app/config/routes/role_shells/delegate_shell_entry.dart'
    as delegate_home;
import 'package:delegate_app/config/routes/role_shells/marketing_search_entry.dart'
    as marketing_search;
import 'package:delegate_app/config/routes/role_shells/marketing_shell_entry.dart'
    as marketing;
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// True when the role shells are deferred libraries (web build).
const bool roleShellsDeferred = false;

Widget delegateHomeShell({Key? key, required Delegate delegate}) =>
    delegate_home.buildDelegateHome(key: key, delegate: delegate);

Widget adminHomeShell({
  required Delegate delegate,
  required bool useShell,
  required String? initialPage,
}) => admin.buildAdminHome(
  delegate: delegate,
  useShell: useShell,
  initialPage: initialPage,
);

Widget marketingHomeShell({required Delegate delegate}) =>
    marketing.buildMarketingHome(delegate: delegate);

Widget accountantHomeShell({required Delegate delegate}) =>
    accountant.buildAccountantHome(delegate: delegate);

Widget marketingSearchShell({required String? organizationUID}) =>
    marketing_search.buildMarketingSearch(organizationUID: organizationUID);
