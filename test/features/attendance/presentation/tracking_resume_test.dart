import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/attendance/presentation/tracking_resume.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-672: after check-out the attendance screen restarted live tracking
/// from its cached history (still holding the open shift), so the shift
/// notification and the location updates stayed on until the app closed.
void main() {
  final checkIn = DateTime(2026, 12, 1, 9);
  final open = Attendance(
    id: 'att-1',
    userId: 'user-1',
    organizationId: 'org-1',
    checkInTime: checkIn,
    latitude: 30.0444,
    longitude: 31.2357,
  );
  final closed = Attendance(
    id: 'att-1',
    userId: 'user-1',
    organizationId: 'org-1',
    checkInTime: checkIn,
    checkOutTime: checkIn.add(const Duration(hours: 8)),
    latitude: 30.0444,
    longitude: 31.2357,
  );

  bool resume(
    AttendanceState state, {
    bool isTracking = false,
    bool live = true,
    bool viewOnly = false,
  }) => shouldResumeTracking(
    state,
    isTracking: () => isTracking,
    liveTrackingEnabled: live,
    viewOnly: viewOnly,
  );

  test('a loaded history with an open shift resumes tracking', () {
    expect(
      resume(AttendanceHistoryLoaded(history: [open], activeAttendance: open)),
      isTrue,
    );
  });

  test('check-out, loading and error never resume tracking', () {
    expect(resume(AttendanceCheckedOut(attendance: closed)), isFalse);
    expect(resume(AttendanceLoading()), isFalse);
    expect(resume(const AttendanceError(message: 'x')), isFalse);
    expect(resume(AttendanceInitial()), isFalse);
  });

  test('a loaded history without an open shift does not resume tracking', () {
    expect(resume(AttendanceHistoryLoaded(history: [closed])), isFalse);
  });

  test('already tracking, view-only, or live tracking off: no restart', () {
    final loaded = AttendanceHistoryLoaded(
      history: [open],
      activeAttendance: open,
    );
    expect(resume(loaded, isTracking: true), isFalse);
    expect(resume(loaded, viewOnly: true), isFalse);
    expect(resume(loaded, live: false), isFalse);
  });

  // TAS-710: a stale history started tracking; the fresh one stops it.
  bool stop(
    AttendanceState state, {
    bool isTracking = true,
    bool live = true,
    bool viewOnly = false,
  }) => shouldStopTracking(
    state,
    isTracking: () => isTracking,
    liveTrackingEnabled: live,
    viewOnly: viewOnly,
  );

  test('a loaded history without an open shift stops a running engine', () {
    expect(stop(AttendanceHistoryLoaded(history: [closed])), isTrue);
    expect(
      stop(AttendanceHistoryLoaded(history: [closed]), isTracking: false),
      isFalse,
    );
  });

  test('an open shift or a stale state never stops tracking', () {
    expect(
      stop(AttendanceHistoryLoaded(history: [open], activeAttendance: open)),
      isFalse,
    );
    expect(stop(AttendanceCheckedOut(attendance: closed)), isFalse);
    expect(stop(AttendanceLoading()), isFalse);
    expect(stop(const AttendanceError(message: 'x')), isFalse);
  });

  test('view-only or live tracking off never stops tracking', () {
    final none = AttendanceHistoryLoaded(history: [closed]);
    expect(stop(none, viewOnly: true), isFalse);
    expect(stop(none, live: false), isFalse);
  });
}
