import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:delegate_app/core/services/analytics_events.dart';
import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:delegate_app/core/services/app_version_gate.dart';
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
/// [lastReportedSyncId]: the `lastSync.id` already reported for this bloc.
/// The attendance bloc puts its last sync back on every history state
/// (`_withSync`), so a sync counts only when its id is newer.
///
/// [syncHadPending]: offline records were waiting when a sync was asked for
/// (see [trackBlocEvent]). A sync with nothing to send (opening the tab,
/// pull to refresh, network back with an empty queue, a supervisor's
/// view-only screen) is not an offline sync and is not counted.
List<AnalyticsCall> analyticsCallsForTransition(
  Transition transition, {
  int? lastReportedSyncId,
  bool syncHadPending = false,
}) {
  final event = transition.event;
  final current = transition.currentState;
  final next = transition.nextState;
  return [
    ..._auth(event, current, next),
    ..._attendance(event, next, lastReportedSyncId, syncHadPending),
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

List<AnalyticsCall> _attendance(
  Object? event,
  Object? next,
  int? lastReportedSyncId,
  bool syncHadPending,
) {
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
  // TAS-628: each sync that ends carries a new, growing lastSync id.
  if (syncHadPending && next is AttendanceHistoryLoaded) {
    final sync = next.lastSync;
    if (sync != null &&
        (lastReportedSyncId == null || sync.id > lastReportedSyncId)) {
      final result = switch (sync.status) {
        SyncStatus.success => AnalyticsValues.success,
        SyncStatus.failure => AnalyticsValues.failure,
        SyncStatus.rejected => AnalyticsValues.rejected,
        _ => null,
      };
      if (result != null) {
        calls.add(
          AnalyticsCall(AnalyticsEvents.offlineSyncDone, {
            AnalyticsParams.result: result,
          }),
        );
      }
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

/// Last reported `lastSync.id` per attendance bloc.
final Expando<int> _reportedSyncIds = Expando<int>('analyticsSyncId');

/// Per attendance bloc: a sync was asked for while offline records were
/// waiting, and its `offline_sync_done` is not sent yet.
final Expando<bool> _syncHadPending = Expando<bool>('analyticsSyncPending');

/// How many attendance actions [userId] has waiting offline. Wired in
/// `injection_container.dart` to `AttendanceOfflineQueue.pendingCount`
/// (read-only). Not wired: nothing is counted.
int Function(String userId)? analyticsPendingOfflineCount;

/// Called from [AppBlocObserver.onEvent], before the bloc handles the
/// event: on a `SyncRequested` for a delegate (not the empty user id of a
/// view-only screen), notes whether that delegate has records waiting.
void trackBlocEvent(Object bloc, Object? event) {
  if (!AnalyticsService.isActiveForTracking) return;
  if (event is! SyncRequested) return;
  final userId = event.userId.trim();
  if (userId.isEmpty) return;
  try {
    final count = analyticsPendingOfflineCount?.call(userId) ?? 0;
    if (count > 0) _syncHadPending[bloc] = true;
  } catch (e) {
    debugPrint('Analytics sync check skipped: $e');
  }
}

/// Called from [AppBlocObserver.onTransition]: events, plus the user
/// properties on sign-in and their reset on sign-out.
void trackBlocTransition(Object bloc, Transition transition) {
  if (!AnalyticsService.isActiveForTracking) return;
  try {
    final calls = analyticsCallsForTransition(
      transition,
      lastReportedSyncId: _reportedSyncIds[bloc],
      syncHadPending: _syncHadPending[bloc] ?? false,
    );
    for (final call in calls) {
      AnalyticsService.logEvent(call.name, call.params);
    }
    final current = transition.currentState;
    final next = transition.nextState;
    if (next is AttendanceHistoryLoaded && next.lastSync != null) {
      final id = next.lastSync!.id;
      final seen = _reportedSyncIds[bloc];
      if (seen == null || id > seen) {
        _reportedSyncIds[bloc] = id;
        // That sync ended (sent or not): the next one is judged again.
        _syncHadPending[bloc] = null;
      }
    }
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
