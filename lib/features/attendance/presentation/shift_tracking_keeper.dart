import 'dart:async';

import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history_paginated.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

/// TAS-708: what the keeper needs from the tracking engine.
abstract interface class KeptTracking {
  bool get isTracking;

  /// Changes with every start and stop of the engine.
  int get session;
  bool isStaleAt(DateTime now);
  Future<void> start({required String delegateId, DateTime? shiftCheckInTime});
  Future<void> restart({required String delegateId, DateTime? shiftCheckInTime});
  void stop();
}

/// The app's engine. Reading it never creates it (that needs Firebase).
class SharedKeptTracking implements KeptTracking {
  const SharedKeptTracking();

  @override
  bool get isTracking => DelegateTrackingEngine.sharedIsTracking;

  @override
  int get session => DelegateTrackingEngine.sharedSession;

  @override
  bool isStaleAt(DateTime now) => DelegateTrackingEngine.sharedIsStaleAt(now);

  @override
  Future<void> start({required String delegateId, DateTime? shiftCheckInTime}) =>
      DelegateTrackingEngine().startTrackingSession(
        delegateId: delegateId,
        shiftCheckInTime: shiftCheckInTime,
      );

  @override
  Future<void> restart({
    required String delegateId,
    DateTime? shiftCheckInTime,
  }) => DelegateTrackingEngine().restartTrackingSession(
    delegateId: delegateId,
    shiftCheckInTime: shiftCheckInTime,
  );

  @override
  void stop() => DelegateTrackingEngine().stopTrackingSession();
}

/// TAS-708: the open shift from the same history the attendance tab reads
/// (cross-org, the offline queue merged in), straight from the use case,
/// never from the bloc's cached state. A failure throws: unknown, so the
/// keeper changes nothing.
Future<Attendance?> Function() openShiftFrom(
  GetHistoryPaginated getHistory, {
  required String userId,
  String? nationalityID,
  String? phoneNumber,
}) => () async {
  final result = await getHistory(
    GetHistoryPaginatedParams(
      userId: userId,
      organizationId: '',
      nationalityID: nationalityID,
      phoneNumber: phoneNumber,
      limit: 20,
    ),
  );
  return result.fold(
    (failure) => throw StateError('history not loaded: $failure'),
    (page) {
      for (final item in page.items) {
        if (item.isActive) return item;
      }
      return null;
    },
  );
};

/// Location already allowed, asked for nothing: no dialog over the home
/// screen. The attendance tab and the check-in still ask.
Future<bool> locationAllowedNoPrompt() async {
  final p = await Geolocator.checkPermission();
  return p == LocationPermission.whileInUse || p == LocationPermission.always;
}

/// TAS-708: keeps live tracking on for an open shift from the delegate's
/// shell, so it comes back when the app opens on the home screen (after the
/// app was closed from recents, a reboot, or Android stopping the service),
/// not only when the attendance tab is opened.
///
/// On attach and on every return to the foreground: loads the open shift;
/// none ← stops a session still on; open and no session ← starts one with
/// the shift's check-in time; open and a silent session
/// ([KeptTracking.isStaleAt]) ← restarts it with that time. A failed load
/// changes nothing.
class ShiftTrackingKeeper with WidgetsBindingObserver {
  ShiftTrackingKeeper({
    required this.delegateId,
    required this.loadOpenShift,
    this.tracking = const SharedKeptTracking(),
    this.locationAllowed = locationAllowedNoPrompt,
    this.liveTrackingEnabled = true,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final String delegateId;
  final Future<Attendance?> Function() loadOpenShift;
  final KeptTracking tracking;
  final Future<bool> Function() locationAllowed;
  final bool liveTrackingEnabled;
  final DateTime Function() clock;

  bool _checking = false;
  bool _disposed = false;
  bool _observing = false;

  void attach() {
    if (!liveTrackingEnabled) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    } catch (_) {}
    unawaited(check());
  }

  void dispose() {
    _disposed = true;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _observing = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(check());
  }

  @visibleForTesting
  Future<void> check() async {
    if (!liveTrackingEnabled || _checking || _disposed) return;
    _checking = true;
    try {
      // TAS-708 review 1: a check-in or check-out while the history loads
      // starts or stops the engine; the loaded history is then stale, so
      // nothing changes and the next resume checks again.
      final session = tracking.session;
      final Attendance? open;
      try {
        open = await loadOpenShift();
      } catch (e) {
        debugPrint('⚠️ [ShiftTrackingKeeper] Open shift not loaded: $e');
        return;
      }
      if (_disposed || tracking.session != session) return;
      if (open == null) {
        if (tracking.isTracking) tracking.stop();
        return;
      }
      final checkIn = open.checkInTime;
      if (!tracking.isTracking) {
        if (!await locationAllowed() || _disposed) return;
        if (tracking.session != session) return;
        await tracking.start(delegateId: delegateId, shiftCheckInTime: checkIn);
      } else if (tracking.isStaleAt(clock())) {
        if (!await locationAllowed() || _disposed) return;
        if (tracking.session != session) return;
        await tracking.restart(
          delegateId: delegateId,
          shiftCheckInTime: checkIn,
        );
      }
    } finally {
      _checking = false;
    }
  }
}
