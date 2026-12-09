import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/offline_rejections.dart';
import 'package:delegate_app/features/attendance/presentation/offline_queue_sender.dart';
import 'package:fake_async/fake_async.dart';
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

  OfflineQueueSender make({List<Duration> retry = const []}) =>
      sender = OfflineQueueSender(
        delegateId: 'u1',
        send: () async {
          sends++;
          return answer();
        },
        pendingCount: () => pending,
        offline: offline,
        onRejected: told.add,
        retryDelays: retry,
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

  test('resume and network back together: still at most 2 retries', () {
    fakeAsync((async) {
      answer = () => const Left(NetworkFailure('retry'));
      offline.value = true;
      final s = make(
        retry: const [Duration(seconds: 15), Duration(seconds: 60)],
      )..attach();
      offline.value = false;
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.flushMicrotasks();
      final first = sends;
      async.elapse(const Duration(minutes: 10));
      expect(sends - first, lessThanOrEqualTo(2));
    });
  });

  test('network failure: retried after the delays, then stops', () {
    fakeAsync((async) {
      answer = () => const Left(NetworkFailure('retry'));
      make(
        retry: const [Duration(seconds: 15), Duration(seconds: 60)],
      ).attach();
      async.flushMicrotasks();
      expect(sends, 1);
      async.elapse(const Duration(seconds: 15));
      expect(sends, 2);
      async.elapse(const Duration(seconds: 60));
      expect(sends, 3);
      async.elapse(const Duration(minutes: 5));
      expect(sends, 3);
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
