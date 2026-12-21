import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:delegate_app/config/routes/route_not_found_screen.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/presentation/pages/splash_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-1000: roles that may open a go_router route which has no role check
/// of its own. On the web anyone signed in can type the address, so each set
/// is the roles of the screens that open the route today, nothing more.
///
/// `/admin/company-search`: the super admin dashboard and the quick access of
/// the super admin, marketing and the chain admin (`admin_home_screen.dart`).
const Set<UserRole> companySearchRouteRoles = {
  UserRole.superAdmin,
  UserRole.marketing,
  UserRole.organizationAdmin,
};

/// `/admin/feedbacks`: «إدارة الملاحظات» in settings, super admin only
/// (`settings_screen.dart`). Everyone else opens `/my-feedbacks`.
const Set<UserRole> adminFeedbacksRouteRoles = {UserRole.superAdmin};

/// What a guarded route shows.
enum RoleRouteDecision {
  /// The screen itself.
  allow,

  /// No session yet (a web reload): the splash restores it first and sends
  /// the person to their home, so the screen never opens unchecked.
  restoreSession,

  /// A signed-in role the route is not for: the «page not found» screen.
  deny,
}

/// Pure decision for [RoleGuardedRoute], tested per role.
RoleRouteDecision roleRouteDecision(UserRole? role, Set<UserRole> allowed) {
  if (role == null) return RoleRouteDecision.restoreSession;
  return allowed.contains(role)
      ? RoleRouteDecision.allow
      : RoleRouteDecision.deny;
}

/// The signed-in person: [AuthBloc] when it has one, else [CurrentSession].
Delegate? roleRouteSessionUser(BuildContext context) {
  try {
    final state = context.read<AuthBloc>().state;
    if (state is AuthAuthenticated) return state.delegate;
  } catch (_) {
    // No AuthBloc above this route (tests, isolated routes).
  }
  return CurrentSession.delegate;
}

/// Builds [child] only for a signed-in role in [allowed].
class RoleGuardedRoute extends StatelessWidget {
  final Set<UserRole> allowed;
  final WidgetBuilder child;

  const RoleGuardedRoute({
    super.key,
    required this.allowed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final role = roleRouteSessionUser(context)?.role;
    switch (roleRouteDecision(role, allowed)) {
      case RoleRouteDecision.allow:
        return child(context);
      case RoleRouteDecision.restoreSession:
        return const SplashScreen();
      case RoleRouteDecision.deny:
        return const RouteNotFoundScreen();
    }
  }
}
