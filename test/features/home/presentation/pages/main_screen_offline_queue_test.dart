import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_sync_outcome.dart';
import 'package:delegate_app/features/attendance/domain/repositories/attendance_repository.dart';
import 'package:delegate_app/features/home/presentation/pages/main_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements AttendanceRepository {}

/// Counts listeners so the test sees what the shell adds and removes.
class _CountingChanges extends ValueNotifier<int> {
  _CountingChanges() : super(0);
  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}

class _FakeQueue implements AttendanceOfflineQueue {
  final Map<String, int> counts = {};
  final _CountingChanges _changes = _CountingChanges();

  @override
  ValueListenable<int> get changes => _changes;
  _CountingChanges get counting => _changes;

  void put(String delegateId) {
    counts[delegateId] = (counts[delegateId] ?? 0) + 1;
    _changes.value++;
  }

  @override
  int pendingCount(String delegateId) => counts[delegateId] ?? 0;

  @override
  Future<void> add(OfflineAttendanceAction action) async {}

  @override
  List<OfflineAttendanceAction> pending(String delegateId) => const [];

  @override
  Future<void> remove(String delegateId, String id) async {}
}

void main() {
  late _MockRepository repo;
  late _FakeQueue queue;

  setUp(() {
    repo = _MockRepository();
    queue = _FakeQueue();
  });

  testWidgets(
    'TAS-1009: the shell sender listens to the queue changes, retries a '
    'weak-network save, and drops the listener on dispose',
    (tester) async {
      when(() => repo.syncPendingAttendance(userId: 'd1')).thenAnswer((
        _,
      ) async {
        queue.counts['d1'] = 0;
        return const Right<Failure, AttendanceSyncOutcome>(
          AttendanceSyncOutcome(sent: 1),
        );
      });
      final sender = offlineQueueSenderFor(
        delegateId: 'd1',
        repository: repo,
        queue: queue,
        offline: ValueNotifier(false),
        onRejected: (_) {},
      );
      expect(sender.queueChanges, same(queue.changes));

      sender.attach();
      expect(queue.counting.listeners, 1);
      await tester.pump();
      verifyNever(() => repo.syncPendingAttendance(userId: 'd1'));

      // Saved offline while the phone says "online": no network event.
      queue.put('d1');
      await tester.pump(const Duration(seconds: 14));
      verifyNever(() => repo.syncPendingAttendance(userId: 'd1'));
      await tester.pump(const Duration(seconds: 1));
      verify(() => repo.syncPendingAttendance(userId: 'd1')).called(1);

      sender.dispose();
      expect(queue.counting.listeners, 0);
      queue.put('d1');
      await tester.pump(const Duration(minutes: 10));
      verifyNever(() => repo.syncPendingAttendance(userId: 'd1'));
    },
  );
}
