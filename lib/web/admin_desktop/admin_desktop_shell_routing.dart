// Router-side state of the supervisor desktop shell (TAS-528).
//
// The router decides which admin layout to build and keeps the `?p=` page
// across the splash before the shell itself exists. On web the shell is a
// deferred library, so these small pieces live here and the router never
// imports the shell.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// M3 window-size breakpoint (dp) where the desktop shell starts.
const double kAdminDesktopMinWidth = 840;

abstract final class AdminDesktopShellRouting {
  /// Tab keys used in the `p` query parameter.
  static const tabKeys = ['home', 'delegates', 'attendance', 'requests'];

  /// Extra pages shown inside the shell's content area.
  static const extraKeys = [
    'tasks',
    'supervisor_photo_permissions',
    'penalties_management',
    'device_unbind_requests',
    'profile',
    'settings',
  ];

  /// `p` captured by the router while the splash restores the session after
  /// a reload (the splash navigates to `/admin/home` without the query).
  static String? pendingPage;

  /// Drops a page remembered for a session that has ended or that does not
  /// get this shell.
  static void clearPendingPage() => pendingPage = null;

  /// Signed-out: remember a known `?p=` for after the splash.
  /// Signed-in: the page to open. When [useShell] is false the remembered
  /// page is dropped so the next supervisor does not inherit it.
  static String? takeInitialPage({
    required bool signedIn,
    required bool useShell,
    required String? queryPage,
  }) {
    if (!signedIn) {
      if (isKnownPage(queryPage)) pendingPage = queryPage;
      return null;
    }
    if (!useShell) {
      pendingPage = null;
      return null;
    }
    final initial = isKnownPage(queryPage) ? queryPage : pendingPage;
    pendingPage = null;
    return initial;
  }

  static bool isKnownPage(String? p) =>
      p != null && (tabKeys.contains(p) || extraKeys.contains(p));

  /// Only company supervisors (admin role with a company) get the desktop
  /// shell. Every other role reaching /admin/home, and accounts without a
  /// companyUID, keep their existing layout on web.
  static bool shouldUse(BuildContext context, Delegate delegate) =>
      shouldUseFor(
        isWeb: WebRuntimePolicy.isWeb,
        delegate: delegate,
        width: MediaQuery.sizeOf(context).width,
      );

  static bool shouldUseFor({
    required bool isWeb,
    required Delegate delegate,
    required double width,
  }) {
    if (!isWeb) return false;
    if (homePathForRole(delegate.role) != '/admin/home') return false;
    if (adminShellKindFor(delegate.role) != AdminShellKind.companySupervisor) {
      return false;
    }
    if (delegate.companyUID.trim().isEmpty) return false;
    return width >= kAdminDesktopMinWidth;
  }
}
