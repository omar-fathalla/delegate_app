import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-619: «تمت المزامنة» once per sync, and only when the delegate asked.
void main() {
  AttendanceSyncNotice n(
    SyncStatus previous,
    SyncStatus current, {
    bool announce = false,
  }) => attendanceSyncNotice(
    previous: previous,
    current: current,
    announceSuccess: announce,
  );

  test('the quiet sync when the tab opens says nothing', () {
    expect(
      n(SyncStatus.inProgress, SyncStatus.success),
      AttendanceSyncNotice.none,
    );
  });

  test('pull to refresh or network back: «تمت المزامنة» once', () {
    expect(
      n(SyncStatus.inProgress, SyncStatus.success, announce: true),
      AttendanceSyncNotice.done,
    );
    // A later emit that keeps success (load more history) says nothing again.
    expect(
      n(SyncStatus.success, SyncStatus.success, announce: true),
      AttendanceSyncNotice.none,
    );
  });

  test('a failure is always said, once', () {
    expect(
      n(SyncStatus.inProgress, SyncStatus.failure),
      AttendanceSyncNotice.failed,
    );
    expect(
      n(SyncStatus.failure, SyncStatus.failure),
      AttendanceSyncNotice.none,
    );
  });

  test('in progress and back to initial say nothing', () {
    expect(
      n(SyncStatus.initial, SyncStatus.inProgress, announce: true),
      AttendanceSyncNotice.none,
    );
    expect(
      n(SyncStatus.success, SyncStatus.initial, announce: true),
      AttendanceSyncNotice.none,
    );
  });

  test('TAS-790: a refusal says nothing here (the shell says why)', () {
    expect(
      n(SyncStatus.inProgress, SyncStatus.rejected, announce: true),
      AttendanceSyncNotice.none,
    );
  });

  test('TAS-790: pull to refresh still says «تمت المزامنة» after the history '
      'reload puts initial in between', () {
    // inProgress -> initial (history reloaded meanwhile) -> success.
    expect(
      n(SyncStatus.inProgress, SyncStatus.initial, announce: true),
      AttendanceSyncNotice.none,
    );
    expect(
      n(SyncStatus.initial, SyncStatus.success, announce: true),
      AttendanceSyncNotice.done,
    );
  });
}
