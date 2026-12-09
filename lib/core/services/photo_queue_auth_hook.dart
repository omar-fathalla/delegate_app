import 'dart:async';

import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:flutter/foundation.dart';

/// TAS-594: tells the photo queue when the app's sign-in state changes.
///
/// Called by the app's `BlocListener<AuthBloc, AuthState>` (main.dart), so
/// every path that emits [AuthAuthenticated] (login, organization choice,
/// auto-login, its timeout path) is covered. States where Firebase already
/// has a user but the app does not count the delegate as signed in (device
/// mismatch, organization choice pending, OTP/MFA, loading) do nothing.
///
/// Not on the web: the queue is SQLite on the phone, and admins / HR sign in
/// through the same bloc there. [syncManagerExists] keeps a signed-out start
/// from creating the [SyncManager] just to clear an empty count.
void photoQueueOnAuthState(
  AuthState state, {
  required SyncManager Function() syncManager,
  required bool Function() syncManagerExists,
  bool isWeb = kIsWeb,
}) {
  if (isWeb) return;
  try {
    if (state is AuthAuthenticated) {
      unawaited(syncManager().onSignedIn());
    } else if (!syncManagerExists()) {
      return;
    } else if (state is AuthUnauthenticated) {
      syncManager().onSignedOut();
    } else {
      // TAS-594 review: a path that left the session without
      // AuthUnauthenticated; the same delegate signing in again syncs again.
      syncManager().forgetSignedIn();
    }
  } catch (e) {
    debugPrint('photoQueueOnAuthState: $e');
  }
}
