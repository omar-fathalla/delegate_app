// Web: every role shell is a deferred library behind one memoized loader
// (TAS-528). The route guards (WebHrSystemRedirect, hrShellRedirect, the
// splash for a missing session) run in the router before these are built,
// so no part is requested before they decide.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/accountant_shell_entry.dart'
    deferred as accountant;
import 'package:delegate_app/config/routes/role_shells/admin_shell_entry.dart'
    deferred as admin;
import 'package:delegate_app/config/routes/role_shells/delegate_shell_entry.dart'
    deferred as delegate_home;
import 'package:delegate_app/config/routes/role_shells/marketing_search_entry.dart'
    deferred as marketing_search;
import 'package:delegate_app/config/routes/role_shells/marketing_shell_entry.dart'
    deferred as marketing;
import 'package:delegate_app/core/deferred/deferred_library_loader.dart';
import 'package:delegate_app/core/deferred/deferred_view.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// True when the role shells are deferred libraries (web build).
const bool roleShellsDeferred = true;

final _delegateLoader = DeferredLibraryLoader(() async {
  await delegate_home.loadLibrary();
  delegate_home.initDependencies();
});
final _adminLoader = DeferredLibraryLoader(() async {
  await admin.loadLibrary();
  admin.initDependencies();
});
final _marketingLoader = DeferredLibraryLoader(() async {
  await marketing.loadLibrary();
  marketing.initDependencies();
});
final _accountantLoader = DeferredLibraryLoader(() async {
  await accountant.loadLibrary();
  accountant.initDependencies();
});
final _marketingSearchLoader = DeferredLibraryLoader(() async {
  await marketing_search.loadLibrary();
  marketing_search.initDependencies();
});

Widget delegateHomeShell({Key? key, required Delegate delegate}) =>
    DeferredView(
      key: key,
      loader: _delegateLoader,
      builder: (_) => delegate_home.buildDelegateHome(delegate: delegate),
    );

/// `?p=` taken by the router while the admin library was still loading. The
/// router's Builder can rebuild during the load (window resize, version
/// gate) and `takeInitialPage` then returns null, but the shell reads its
/// start page only when it is created, after the load.
String? _adminPageWhileLoading;

Widget adminHomeShell({
  required Delegate delegate,
  required bool useShell,
  required String? initialPage,
}) {
  if (!useShell) {
    _adminPageWhileLoading = null;
  } else if (!_adminLoader.isLoaded && initialPage != null) {
    _adminPageWhileLoading = initialPage;
  }
  return DeferredView(
    loader: _adminLoader,
    builder: (_) {
      final page = initialPage ?? _adminPageWhileLoading;
      _adminPageWhileLoading = null;
      return admin.buildAdminHome(
        delegate: delegate,
        useShell: useShell,
        initialPage: page,
      );
    },
  );
}

Widget marketingHomeShell({required Delegate delegate}) => DeferredView(
  loader: _marketingLoader,
  builder: (_) => marketing.buildMarketingHome(delegate: delegate),
);

Widget accountantHomeShell({required Delegate delegate}) => DeferredView(
  loader: _accountantLoader,
  builder: (_) => accountant.buildAccountantHome(delegate: delegate),
);

Widget marketingSearchShell({required String? organizationUID}) => DeferredView(
  loader: _marketingSearchLoader,
  builder: (_) =>
      marketing_search.buildMarketingSearch(organizationUID: organizationUID),
);
