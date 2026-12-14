import 'package:bloc/bloc.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:delegate_app/core/services/analytics_events.dart';
import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:delegate_app/core/services/app_version_gate.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/repositories/attendance_repository_impl.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_sync_outcome.dart';
import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-683: turns bloc transitions, router changes and the update gate into
/// Analytics calls. Read-only: nothing here changes login, attendance,
/// sync, photos or notifications; it only looks at the states they emit.

/// One event to send: name + fixed-value parameters.
@immutable
class AnalyticsCall {
  const AnalyticsCall(this.name, [this.params = const {}]);

  final String name;
  final Map<String, String> params;

  @override
  bool operator ==(Object other) =>
      other is AnalyticsCall &&
      other.name == name &&
      mapEquals(other.params, params);

  @override
  int get hashCode => Object.hash(name, Object.hashAllUnordered(params.keys));

  @override
  String toString() => 'AnalyticsCall($name, $params)';
}

/// The events one bloc [transition] means (often none). Pure, for tests.
///
/// `offline_sync_done` is not here: it is sent once per offline-queue run
/// by [trackOfflineSyncRun], whoever started the run (TAS-683 review).
List<AnalyticsCall> analyticsCallsForTransition(Transition transition) {
  final event = transition.event;
  final current = transition.currentState;
  final next = transition.nextState;
  return [
    ..._auth(event, current, next),
    ..._attendance(event, next),
    ..._photo(next),
  ];
}

/// Sign-in method for the login event that led to [AuthAuthenticated].
String? _loginMethod(Object? event) => switch (event) {
  LoginRequested() => AnalyticsValues.manual,
  CheckAutoLoginRequested() => AnalyticsValues.auto,
  PhoneOtpVerified() => AnalyticsValues.phoneOtp,
  MfaVerified() => AnalyticsValues.mfa,
  OrganizationSelected() => AnalyticsValues.organizationSelect,
  _ => null,
};

List<AnalyticsCall> _auth(Object? event, Object? current, Object? next) {
  final method = _loginMethod(event);
  if (method == null) return const [];
  if (next is AuthAuthenticated && current is! AuthAuthenticated) {
    return [
      AnalyticsCall(AnalyticsEvents.loginSuccess, {
        AnalyticsParams.method: method,
      }),
    ];
  }
  if (event is CheckAutoLoginRequested) return const [];
  if (next is AuthError) {
    return [
      AnalyticsCall(AnalyticsEvents.loginFailure, {
        AnalyticsParams.reason: next.code ?? AnalyticsValues.other,
      }),
    ];
  }
  if (next is AuthDeviceMismatchState) {
    return const [
      AnalyticsCall(AnalyticsEvents.loginFailure, {
        AnalyticsParams.reason: AnalyticsValues.deviceMismatch,
      }),
    ];
  }
  if (next is AuthPhoneOtpRequired) {
    return const [AnalyticsCall(AnalyticsEvents.loginOtpRequired)];
  }
  if (next is AuthMfaRequired) {
    return const [AnalyticsCall(AnalyticsEvents.loginMfaRequired)];
  }
  return const [];
}

String _attendanceReason(AttendanceError error) {
  if (error.outsideGeofence) return AnalyticsValues.outsideGeofence;
  final problem = error.problem;
  if (problem != null) return AnalyticsParams.snakeCase(problem.problem.name);
  return AnalyticsValues.other;
}

List<AnalyticsCall> _attendance(Object? event, Object? next) {
  final calls = <AnalyticsCall>[];
  final flow = switch (event) {
    CheckInRequested() => AnalyticsValues.normal,
    CheckOutAndCheckInRequested() => AnalyticsValues.switchBranch,
    _ => null,
  };
  if (flow != null) {
    if (next is AttendanceCheckedIn) {
      calls.add(
        AnalyticsCall(AnalyticsEvents.checkInSuccess, {
          AnalyticsParams.flow: flow,
        }),
      );
    } else if (next is AttendanceError) {
      calls.add(
        AnalyticsCall(AnalyticsEvents.checkInFailure, {
          AnalyticsParams.flow: flow,
          AnalyticsParams.reason: _attendanceReason(next),
        }),
      );
    }
  }
  if (event is CheckOutRequested) {
    if (next is AttendanceCheckedOut) {
      calls.add(const AnalyticsCall(AnalyticsEvents.checkOutSuccess));
    } else if (next is AttendanceError) {
      calls.add(
        AnalyticsCall(AnalyticsEvents.checkOutFailure, {
          AnalyticsParams.reason: _attendanceReason(next),
        }),
      );
    }
  }
  return calls;
}

List<AnalyticsCall> _photo(Object? next) {
  if (next is PhotoUploadSuccess) {
    return [
      AnalyticsCall(AnalyticsEvents.photoSubmitted, {
        AnalyticsParams.mode: next.isOffline
            ? AnalyticsValues.offline
            : AnalyticsValues.online,
      }),
    ];
  }
  if (next is PhotoBatchUploadSuccess && next.uploadedCount > 0) {
    return [
      AnalyticsCall(AnalyticsEvents.photoSubmitted, {
        AnalyticsParams.mode: next.isOffline
            ? AnalyticsValues.offline
            : AnalyticsValues.online,
      }),
    ];
  }
  return const [];
}

/// `offline_sync_done.result` for one finished offline-queue run.
/// Pure, for tests.
String offlineSyncResult(Either<Failure, AttendanceSyncOutcome> result) =>
    result.fold(
      (failure) => failure is OfflineAttendanceRejected
          ? (failure.stillQueued
                ? AnalyticsValues.failure
                : AnalyticsValues.rejected)
          : AnalyticsValues.failure,
      (_) => AnalyticsValues.success,
    );

/// TAS-683 review: set as `offlineSyncRunObserver`. The repository calls it
/// once per new offline-queue run that started with records waiting
/// (whoever started it: the delegate shell, the attendance tab, a check-in
/// or check-out), after the run ends. Read-only; no-op outside store
/// builds.
void trackOfflineSyncRun(Either<Failure, AttendanceSyncOutcome> result) {
  if (!AnalyticsService.isActiveForTracking) return;
  try {
    AnalyticsService.logEvent(AnalyticsEvents.offlineSyncDone, {
      AnalyticsParams.result: offlineSyncResult(result),
    });
  } catch (e) {
    debugPrint('Analytics sync skipped: $e');
  }
}

/// Called from [AppBlocObserver.onTransition]: events, plus the user
/// properties on sign-in and their reset on sign-out.
void trackBlocTransition(Object bloc, Transition transition) {
  if (!AnalyticsService.isActiveForTracking) return;
  try {
    final calls = analyticsCallsForTransition(transition);
    for (final call in calls) {
      AnalyticsService.logEvent(call.name, call.params);
    }
    final current = transition.currentState;
    final next = transition.nextState;
    if (next is AuthAuthenticated) {
      final d = next.delegate;
      AnalyticsService.setUserContext(
        role: d.role.name,
        companyId: d.companyUID,
        // Until the marketing screen sends the real value
        // (setPrivateLabel, kept until sign-out): only super admin always
        // has private-label access.
        privateLabel: d.role == UserRole.superAdmin,
      );
    } else if (next is AuthUnauthenticated &&
        (next.fromLogout || current is AuthAuthenticated)) {
      AnalyticsService.clearUser();
    }
  } catch (e) {
    debugPrint('Analytics transition skipped: $e');
  }
}

/// The route pattern of the page on top of [config] (e.g.
/// `/tasks/:taskId`), or null when there is none. Never the real location.
String? analyticsRoutePattern(RouteMatchList config) {
  if (config.isError) return 'not_found';
  if (config.matches.isEmpty) return null;
  final last = config.last;
  final pattern = last is ImperativeRouteMatch
      ? last.matches.fullPath
      : config.fullPath;
  return pattern.isEmpty ? null : pattern;
}

/// Sends a `screen_view` for every page the router shows (GoRoute pages,
/// including `push` and the HR shell pages that share one page key).
/// Pages opened with `Navigator.push(MaterialPageRoute)` are not router
/// pages and are covered by [AnalyticsNavigatorObserver] only when named.
void attachAnalyticsRouteTracking(GoRouter router) {
  if (!AnalyticsService.isActiveForTracking) return;
  void report() {
    try {
      final pattern = analyticsRoutePattern(
        router.routerDelegate.currentConfiguration,
      );
      if (pattern != null) AnalyticsService.logScreenView(pattern);
    } catch (e) {
      debugPrint('Analytics screen skipped: $e');
    }
  }

  router.routerDelegate.addListener(report);
  AnalyticsNavigatorObserver.onRouterPageVisible = report;
  report();
}

/// Root navigator observer: logs only pageless routes that carry a route
/// name (`RouteSettings(name: '/…')`). Unnamed routes (most
/// `MaterialPageRoute`s, dialogs, sheets) are ignored on purpose; router
/// pages are logged by [attachAnalyticsRouteTracking].
class AnalyticsNavigatorObserver extends NavigatorObserver {
  @visibleForTesting
  static String? screenNameFor(Route<dynamic>? route) {
    if (route == null || route is! PageRoute) return null;
    final settings = route.settings;
    if (settings is Page) return null;
    final name = settings.name;
    if (name == null || !name.startsWith('/')) return null;
    return name;
  }

  /// Re-reports the router page (set by [attachAnalyticsRouteTracking]).
  static void Function()? onRouterPageVisible;

  void _report(Route<dynamic>? route) {
    final name = screenNameFor(route);
    if (name != null) AnalyticsService.logScreenView(name);
  }

  /// A named route closed: report what is visible again (another named
  /// route, or the router page under it).
  void _back(Route<dynamic> closed, Route<dynamic>? visible) {
    if (screenNameFor(closed) == null) return;
    if (screenNameFor(visible) != null) {
      _report(visible);
    } else {
      onRouterPageVisible?.call();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _report(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _back(route, previousRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _back(route, previousRoute);
}

/// `app_update_prompt` once per run when the forced-update gate blocks.
void attachUpdatePromptTracking({
  required ValueListenable<AppVersionGateDecision> decision,
  required TargetPlatform platform,
}) {
  if (!AnalyticsService.isActiveForTracking) return;
  var sent = false;
  void check() {
    if (sent || !decision.value.updateRequired) return;
    sent = true;
    AnalyticsService.logEvent(AnalyticsEvents.appUpdatePrompt, {
      AnalyticsParams.platform: platform == TargetPlatform.iOS
          ? AnalyticsValues.ios
          : AnalyticsValues.android,
    });
  }

  decision.addListener(check);
  check();
}
