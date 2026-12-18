import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Where «back to home» lands (TAS-564).
///
/// A signed-in person goes straight to the role home of the copy in use
/// ([CurrentSession], else the [AuthBloc] one) with that [Delegate] in
/// `extra` (the home routes fall back to the splash without it). Going to `/`
/// instead re-runs auto-login, which finds no cached delegate when the person
/// signed in without «remember me» and sends them to the login screen.
/// Any other state (signed out, device mismatch, loading) keeps `/` so the
/// splash decides.
({String location, Delegate? extra}) roleHomeTarget(
  AuthState? state, {
  bool? isWeb,
}) {
  if (state is AuthAuthenticated) {
    // TAS-532: a chain switch updates [CurrentSession], not the bloc, so the
    // copy in use is the session one. Location and extra come from the same
    // copy: copies of one phone can have different roles.
    final d = CurrentSession.delegate ?? state.delegate;
    return (location: landingPathForRole(d.role, isWeb: isWeb), extra: d);
  }
  return (location: '/', extra: null);
}

/// Goes to [roleHomeTarget] for the current [AuthBloc] state, or `/` when no
/// [AuthBloc] is above [context].
void goRoleHome(BuildContext context, {bool? isWeb}) {
  AuthState? state;
  try {
    state = context.read<AuthBloc>().state;
  } catch (_) {
    state = null;
  }
  final target = roleHomeTarget(state, isWeb: isWeb);
  context.go(target.location, extra: target.extra);
}
