import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';

/// TAS-778 review / TAS-783: the tracking engine takes no time from the
/// `delegate_tracking` doc, and does not stop on it, while the delegate has
/// an offline check-in not sent yet. [queue] is read on each call, so the
/// queue can be made after this runs.
void wireTrackingQueueHook(AttendanceOfflineQueue Function() queue) {
  DelegateTrackingEngine.pendingOfflineCheckIn = (delegateId) =>
      queue().pending(delegateId).any((a) => a.isCheckIn);
}
