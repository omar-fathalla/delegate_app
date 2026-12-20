import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';

/// TAS-720: the attendance screen's view of the live tracking engine, so
/// widget tests can count its starts and stops. The app always uses
/// [SharedAttendanceTracking], which drives the one shared engine (the data
/// source stops that same instance on check-out).
abstract interface class AttendanceTracking {
  /// Whether the shared engine runs, without creating it (creating it needs
  /// Firebase). An engine never created is not tracking.
  bool get isTracking;

  void start({required String delegateId, DateTime? shiftCheckInTime});

  void stop();
}

/// The app's [AttendanceTracking]: the shared [DelegateTrackingEngine].
class SharedAttendanceTracking implements AttendanceTracking {
  const SharedAttendanceTracking();

  @override
  bool get isTracking => DelegateTrackingEngine.sharedIsTracking;

  @override
  void start({required String delegateId, DateTime? shiftCheckInTime}) {
    DelegateTrackingEngine().startTrackingSession(
      delegateId: delegateId,
      shiftCheckInTime: shiftCheckInTime,
    );
  }

  @override
  void stop() => DelegateTrackingEngine().stopTrackingSession();
}

/// TAS-672: whether the attendance screen should start live tracking again
/// (an open shift after an app restart, or a check-in the engine missed).
///
/// Only a freshly loaded history counts. Every other state (loading, checked
/// out, error) used to fall back to the screen's cached history, which still
/// held the open attendance right after check-out, so the screen restarted
/// tracking the moment the check-out stopped it: the shift notification and
/// the location updates stayed on until the app was closed.
///
/// [isTracking] is a callback so the engine is only read when it matters.
bool shouldResumeTracking(
  AttendanceState state, {
  required bool Function() isTracking,
  required bool liveTrackingEnabled,
  bool viewOnly = false,
}) {
  if (viewOnly || !liveTrackingEnabled) return false;
  if (state is! AttendanceHistoryLoaded || state.activeAttendance == null) {
    return false;
  }
  // Read last: the engine singleton touches Firebase when first created.
  return !isTracking();
}

/// TAS-710: whether the attendance screen should stop live tracking: a
/// freshly loaded history has no open shift while the engine still runs (a
/// stale cached history started it). Every other state changes nothing,
/// because the screen's last history is stale then.
///
/// The history includes check-ins still in the offline queue, so an offline
/// shift keeps its tracking. `activeAttendance` ends 11.5 hours after the
/// check-in, so a longer shift stops tracking on purpose.
bool shouldStopTracking(
  AttendanceState state, {
  required bool Function() isTracking,
  required bool liveTrackingEnabled,
  bool viewOnly = false,
}) {
  if (viewOnly || !liveTrackingEnabled) return false;
  if (state is! AttendanceHistoryLoaded || state.activeAttendance != null) {
    return false;
  }
  return isTracking();
}
