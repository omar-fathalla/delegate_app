import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-619 / TAS-628: «تمت المزامنة» once per sync, and only when the request
// that started it asked (pull to refresh, network back).
void main() {
  AttendanceSyncNotice n(
    int lastSeenId,
    SyncStatus status, {
    int id = 1,
    bool announce = false,
    bool offline = false,
  }) => attendanceSyncNotice(
    lastSeenId: lastSeenId,
    sync: AttendanceSyncResult(
      id: id,
      status: status,
      announce: announce,
      offline: offline,
    ),
  );

  test('no sync yet says nothing', () {
    expect(
      attendanceSyncNotice(lastSeenId: 0, sync: null),
      AttendanceSyncNotice.none,
    );
  });

  test('the quiet sync when the tab opens says nothing', () {
    expect(n(0, SyncStatus.success), AttendanceSyncNotice.none);
  });

  test('pull to refresh or network back: «تمت المزامنة» once', () {
    expect(n(0, SyncStatus.success, announce: true), AttendanceSyncNotice.done);
    // A later emit with the same result (load more, history reload) says
    // nothing again.
    expect(n(1, SyncStatus.success, announce: true), AttendanceSyncNotice.none);
  });

  test('a failure is always said, once', () {
    expect(n(0, SyncStatus.failure), AttendanceSyncNotice.failed);
    expect(n(1, SyncStatus.failure), AttendanceSyncNotice.none);
  });

  group('TAS-841: offline with nothing queued', () {
    test('pull to refresh says nothing: no «تمت المزامنة» under the '
        '«أنت غير متصل» banner', () {
      expect(
        n(0, SyncStatus.success, announce: true, offline: true),
        AttendanceSyncNotice.none,
      );
    });

    test('online with nothing queued still says «تمت المزامنة»', () {
      expect(
        n(0, SyncStatus.success, announce: true),
        AttendanceSyncNotice.done,
      );
    });

    test('offline with something queued is still a failure, once', () {
      expect(
        n(0, SyncStatus.failure, announce: true),
        AttendanceSyncNotice.failed,
      );
      expect(
        n(1, SyncStatus.failure, announce: true),
        AttendanceSyncNotice.none,
      );
    });
  });

  test('TAS-790: a refusal says nothing here (the shell says why)', () {
    expect(
      n(0, SyncStatus.rejected, announce: true),
      AttendanceSyncNotice.none,
    );
  });

  test('TAS-628: a quiet sync that ends first does not take the pull '
      'result: each result is judged by its own request', () {
    // Quiet sync (id 1) ends first: nothing.
    expect(n(0, SyncStatus.success, id: 1), AttendanceSyncNotice.none);
    // Then the pull (id 2): «تمت المزامنة».
    expect(
      n(1, SyncStatus.success, id: 2, announce: true),
      AttendanceSyncNotice.done,
    );
  });

  group('TAS-628: pull to refresh', () {
    test('own tab: one sync that announces and reloads the history', () {
      expect(
        attendanceRefreshEvent(
          userId: 'd1',
          viewOnly: false,
          nationalityID: '29001010000000',
          phoneNumber: '01000000000',
        ),
        const SyncRequested(
          userId: 'd1',
          reloadHistory: true,
          announce: true,
          nationalityID: '29001010000000',
          phoneNumber: '01000000000',
        ),
      );
    });

    test('viewOnly (supervisor viewing a delegate): history only, no sync '
        'and so no «تمت المزامنة»', () {
      final event = attendanceRefreshEvent(userId: 'd1', viewOnly: true);
      expect(event, isA<HistoryRequested>());
      expect((event as HistoryRequested).userId, 'd1');
    });
  });
}
