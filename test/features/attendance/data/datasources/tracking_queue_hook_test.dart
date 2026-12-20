import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/attendance/data/datasources/tracking_queue_hook.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-783: the hook the app wires, on a real queue.
void main() {
  late AttendanceOfflineQueueImpl queue;

  OfflineAttendanceAction action(String kind, String id) =>
      OfflineAttendanceAction(
        id: id,
        kind: kind,
        delegateId: 'd1',
        attendanceId: 'a1',
        lat: 30.0,
        lng: 31.0,
        capturedAtMs: 0,
        timeTrusted: false,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    queue = AttendanceOfflineQueueImpl(
      sharedPreferences: await SharedPreferences.getInstance(),
    );
    wireTrackingQueueHook(() => queue);
  });

  tearDown(() => DelegateTrackingEngine.pendingOfflineCheckIn = null);

  bool pending(String id) => DelegateTrackingEngine.pendingOfflineCheckIn!(id);

  test('an empty queue: false', () {
    expect(pending('d1'), isFalse);
  });

  test('a queued check-in: true, for its delegate only', () async {
    await queue.add(action(OfflineAttendanceAction.checkInKind, 'a1'));
    expect(pending('d1'), isTrue);
    expect(pending('d2'), isFalse);
  });

  test('only a check-out queued: false', () async {
    await queue.add(action(OfflineAttendanceAction.checkOutKind, 'a1_out'));
    expect(pending('d1'), isFalse);
  });
}
