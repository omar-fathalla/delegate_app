import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/offline_rejections.dart';
import 'package:delegate_app/features/attendance/presentation/offline_queue_sender.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int pending;
  late int sends;
  late ValueNotifier<bool> offline;
  late List<String> told;
  late Either<Failure, void> Function() answer;
  OfflineQueueSender? sender;

  OfflineQueueSender make({
    List<Duration> retry = const [],
    ValueListenable<int>? changes,
    int maxRetries = OfflineQueueSender.defaultMaxRetries,
  }) => sender = OfflineQueueSender(
    delegateId: 'u1',
    send: () async {
      sends++;
      return answer();
    },
    pendingCount: () => pending,
    offline: offline,
    onRejected: told.add,
    retryDelays: retry,
    queueChanges: changes,
    maxRetries: maxRetries,
  );

  setUp(() {
    OfflineRejections.latest.value = null;
    pending = 1;
    sends = 0;
    offline = ValueNotifier(false);
    told = [];
    answer = () {
      pending = 0;
      return const Right(null);
    };
  });

  tearDown(() => sender?.dispose());

  test('queue has items: sent once when the shell opens', () async {
    make().attach();
    await pumpEventQueue();
    expect(sends, 1);
    expect(pending, 0);
  });

  test('empty queue: nothing sent on open, resume or network back', () async {
    pending = 0;
    final s = make()..attach();
    s.didChangeAppLifecycleState(AppLifecycleState.resumed);
    offline.value = true;
    offline.value = false;
    await pumpEventQueue();
    expect(sends, 0);
  });

  test('offline on open: sent when the network comes back', () async {
    offline.value = true;
    make().attach();
    await pumpEventQueue();
    expect(sends, 0);
    offline.value = false;
    await pumpEventQueue();
    expect(sends, 1);
  });

  test('queued while in background: sent on resume', () async {
    pending = 0;
    final s = make()..attach();
    await pumpEventQueue();
    pending = 2;
    s.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(sends, 1);
  });

  test('refusal from any run: told once, then cleared', () async {
    make().attach();
    await pumpEventQueue();
    OfflineRejections.report('u1', 'سبب الرفض');
    await pumpEventQueue();
    expect(told, ['سبب الرفض']);
    expect(OfflineRejections.latest.value, isNull);
  });

  test('refusal waiting from before the shell opened: told on open', () async {
    OfflineRejections.report('u1', 'قديم');
    pending = 0;
    make().attach();
    expect(told, ['قديم']);
  });

  test("another delegate's refusal is not shown", () async {
    make().attach();
    OfflineRejections.report('u2', 'غيره');
    await pumpEventQueue();
    expect(told, isEmpty);
    expect(OfflineRejections.latest.value?.userId, 'u2');
  });

  test('resume and network back together: one retry timer only', () {
    fakeAsync((async) {
      answer = () => const Left(NetworkFailure('retry'));
      offline.value = true;
      final s = make(
        retry: const [Duration(seconds: 15), Duration(seconds: 60)],
      )..attach();
      offline.value = false;
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.flushMicrotasks();
      expect(async.pendingTimers.length, 1);
      final first = sends;
      // A single chain: 15 s, then every 60 s (not two chains side by side).
      async.elapse(const Duration(seconds: 15 + 60 * 4));
      expect(sends - first, 5);
      expect(async.pendingTimers.length, 1);
    });
  });

  group('TAS-1009: weak network (no network event)', () {
    const delays = [
      Duration(seconds: 15),
      Duration(seconds: 60),
      Duration(minutes: 3),
    ];
    late ValueNotifier<int> changes;

    setUp(() => changes = ValueNotifier(0));

    /// An item saved offline while the phone says "online" (queue.add).
    void queueOne() {
      pending++;
      changes.value++;
    }

    test('default delays: 15 s, 60 s, then every 3 minutes', () {
      expect(OfflineQueueSender.defaultRetryDelays, delays);
    });

    test('saved while online: one try after the first delay, not before', () {
      fakeAsync((async) {
        pending = 0;
        make(retry: delays, changes: changes).attach();
        async.flushMicrotasks();
        expect(sends, 0);
        queueOne();
        async.flushMicrotasks();
        expect(sends, 0, reason: 'the server just failed: not right away');
        async.elapse(const Duration(seconds: 14));
        expect(sends, 0);
        async.elapse(const Duration(seconds: 1));
        expect(sends, 1);
        expect(pending, 0);
        expect(async.pendingTimers, isEmpty, reason: 'queue empty: stop');
      });
    });

    test('server keeps failing past 75 s: keeps trying until it works', () {
      fakeAsync((async) {
        pending = 0;
        answer = () => const Left(NetworkFailure('retry'));
        make(retry: delays, changes: changes).attach();
        queueOne();
        async.elapse(const Duration(seconds: 15));
        expect(sends, 1);
        async.elapse(const Duration(seconds: 60));
        expect(sends, 2);
        async.elapse(const Duration(minutes: 3));
        expect(sends, 3);
        async.elapse(const Duration(minutes: 3));
        expect(sends, 4, reason: 'the last delay repeats');
        answer = () {
          pending = 0;
          return const Right(null);
        };
        async.elapse(const Duration(minutes: 3));
        expect(sends, 5);
        expect(pending, 0);
        async.elapse(const Duration(minutes: 30));
        expect(sends, 5, reason: 'queue empty: timer stopped');
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('queue emptied elsewhere (attendance tab): the timer stops', () {
      fakeAsync((async) {
        answer = () => const Left(NetworkFailure('retry'));
        make(retry: delays, changes: changes).attach();
        async.flushMicrotasks();
        expect(sends, 1);
        // The attendance tab's run sent it (queue.remove).
        pending = 0;
        changes.value++;
        async.elapse(const Duration(minutes: 30));
        expect(sends, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('in the background: no tries, and resume sends right away', () {
      fakeAsync((async) {
        pending = 0;
        answer = () => const Left(NetworkFailure('retry'));
        final s = make(retry: delays, changes: changes)..attach();
        queueOne();
        expect(async.pendingTimers.length, 1);
        s.didChangeAppLifecycleState(AppLifecycleState.inactive);
        s.didChangeAppLifecycleState(AppLifecycleState.hidden);
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        expect(async.pendingTimers, isEmpty);
        queueOne(); // saved from the background: still no timer
        async.elapse(const Duration(minutes: 30));
        expect(sends, 0);
        s.didChangeAppLifecycleState(AppLifecycleState.resumed);
        async.flushMicrotasks();
        expect(sends, 1);
        expect(async.pendingTimers.length, 1);
      });
    });

    test('goes offline: stops; network back starts again', () {
      fakeAsync((async) {
        answer = () => const Left(NetworkFailure('retry'));
        make(retry: delays, changes: changes).attach();
        async.flushMicrotasks();
        expect(sends, 1);
        expect(async.pendingTimers.length, 1);
        offline.value = true;
        expect(async.pendingTimers, isEmpty, reason: 'cancelled at once');
        async.elapse(const Duration(minutes: 30));
        expect(sends, 1);
        offline.value = false;
        async.flushMicrotasks();
        expect(sends, 2);
      });
    });

    test('disposed: no tries and no listener left', () {
      fakeAsync((async) {
        pending = 0;
        answer = () => const Left(NetworkFailure('retry'));
        final s = make(retry: delays, changes: changes)..attach();
        queueOne();
        expect(s.hasRetryScheduled, isTrue);
        s.dispose();
        expect(async.pendingTimers, isEmpty);
        queueOne();
        async.elapse(const Duration(minutes: 30));
        expect(sends, 0);
        // ignore: invalid_use_of_protected_member
        expect(changes.hasListeners, isFalse);
      });
    });

    test('a removal alone does not reset the backoff', () {
      fakeAsync((async) {
        pending = 2;
        answer = () => const Left(NetworkFailure('retry'));
        make(retry: delays, changes: changes).attach();
        async.flushMicrotasks();
        expect(sends, 1); // on open
        async.elapse(const Duration(seconds: 15));
        expect(sends, 2); // the next delay is 60 s
        // One item answered (written or refused) by another run.
        pending = 1;
        changes.value++;
        async.elapse(const Duration(seconds: 15));
        expect(sends, 2, reason: 'not reset to the 15 s delay');
        async.elapse(const Duration(seconds: 45));
        expect(sends, 3, reason: 'the 60 s timer was kept');
      });
    });

    test('a new item resets the backoff to the first delay', () {
      fakeAsync((async) {
        answer = () => const Left(NetworkFailure('retry'));
        make(retry: delays, changes: changes).attach();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 15 + 60));
        expect(sends, 3); // the next one is in 3 minutes
        queueOne();
        async.elapse(const Duration(seconds: 15));
        expect(sends, 4);
      });
    });

    test('send throws: retried like a failure', () {
      fakeAsync((async) {
        pending = 0;
        var throws = true;
        final s = sender = OfflineQueueSender(
          delegateId: 'u1',
          send: () async {
            sends++;
            if (throws) throw StateError('boom');
            pending = 0;
            return const Right(null);
          },
          pendingCount: () => pending,
          offline: offline,
          onRejected: told.add,
          retryDelays: delays,
          queueChanges: changes,
        )..attach();
        queueOne();
        async.elapse(const Duration(seconds: 15));
        expect(sends, 1);
        expect(s.hasRetryScheduled, isTrue);
        throws = false;
        async.elapse(const Duration(seconds: 60));
        expect(sends, 2);
        expect(pending, 0);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('server fails for another reason: stops after the max tries; '
        'resume and a new item start again', () {
      fakeAsync((async) {
        answer = () => const Left(ServerFailure('internal'));
        final s = make(retry: delays, changes: changes, maxRetries: 3)
          ..attach();
        async.flushMicrotasks();
        expect(sends, 1); // on open
        async.elapse(const Duration(hours: 2));
        expect(sends, 4, reason: '3 timed tries, then stop');
        expect(async.pendingTimers, isEmpty);
        s.didChangeAppLifecycleState(AppLifecycleState.resumed);
        async.flushMicrotasks();
        expect(sends, 5);
        async.elapse(const Duration(hours: 2));
        expect(sends, 8);
        queueOne();
        async.elapse(const Duration(seconds: 15));
        expect(sends, 9, reason: 'a new item starts the tries again');
      });
    });

    test('default max tries cover about an hour of weak network', () {
      fakeAsync((async) {
        answer = () => const Left(NetworkFailure('retry'));
        make(retry: delays, changes: changes).attach();
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 50));
        expect(async.pendingTimers.length, 1, reason: 'still trying at 50 min');
        async.elapse(const Duration(hours: 2));
        expect(sends, 1 + OfflineQueueSender.defaultMaxRetries);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test("another delegate's queue going up does not start a try", () {
      fakeAsync((async) {
        pending = 0;
        make(retry: delays, changes: changes).attach();
        changes.value++; // pendingCount('u1') is still 0
        async.elapse(const Duration(minutes: 30));
        expect(sends, 0);
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  test('disposed: no send after', () async {
    final s = make()..attach();
    s.dispose();
    offline.value = true;
    offline.value = false;
    await pumpEventQueue();
    expect(sends, lessThanOrEqualTo(1));
  });
}
