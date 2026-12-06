import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-710: on prod a check-out from the attendance tab stopped tracking,
// then the next build read the stale history (shift still open) and started
// it again, so the supervisor kept getting zone alerts after the check-out.
void main() {
  final open = Attendance(
    id: 'att-1',
    userId: 'u1',
    organizationId: 'org1',
    checkInTime: DateTime(2026, 12, 6, 15, 50),
  );
  final closed = Attendance(
    id: 'att-1',
    userId: 'u1',
    organizationId: 'org1',
    checkInTime: DateTime(2026, 12, 6, 15, 50),
    checkOutTime: DateTime(2026, 12, 6, 17, 51),
  );

  AttendanceTrackingAction action(
    AttendanceState state, {
    bool viewOnly = false,
    bool live = true,
    required bool tracking,
  }) => attendanceTrackingAction(
    state: state,
    viewOnly: viewOnly,
    liveTrackingEnabled: live,
    engineIsTracking: () => tracking,
  );

  test('after a check-out the stale states never start tracking', () {
    expect(
      action(AttendanceCheckedOut(attendance: closed), tracking: false),
      AttendanceTrackingAction.none,
    );
    expect(
      action(AttendanceLoading(), tracking: false),
      AttendanceTrackingAction.none,
    );
    expect(
      action(const AttendanceError(message: 'x'), tracking: false),
      AttendanceTrackingAction.none,
    );
  });

  test('a loaded history with an open shift starts an idle engine', () {
    final state = AttendanceHistoryLoaded(
      history: [open],
      activeAttendance: open,
    );
    expect(action(state, tracking: false), AttendanceTrackingAction.start);
    expect(action(state, tracking: true), AttendanceTrackingAction.none);
  });

  test('a loaded history with no open shift stops a running engine', () {
    final state = AttendanceHistoryLoaded(history: [closed]);
    expect(action(state, tracking: true), AttendanceTrackingAction.stop);
    expect(action(state, tracking: false), AttendanceTrackingAction.none);
  });

  test('view-only and web never touch the engine', () {
    final none = AttendanceHistoryLoaded(history: [closed]);
    final active = AttendanceHistoryLoaded(
      history: [open],
      activeAttendance: open,
    );
    expect(
      action(none, viewOnly: true, tracking: true),
      AttendanceTrackingAction.none,
    );
    expect(
      action(active, viewOnly: true, tracking: false),
      AttendanceTrackingAction.none,
    );
    expect(
      action(none, live: false, tracking: true),
      AttendanceTrackingAction.none,
    );
    expect(
      action(active, live: false, tracking: false),
      AttendanceTrackingAction.none,
    );
  });
}
