import 'dart:async';

import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-629: an upload task the SDK cancels (weak network) may never complete
/// its future; the try must still end so the queue can start a new one.
void main() {
  Matcher canceled() => throwsA(
    isA<FirebaseException>().having((e) => e.code, 'code', 'canceled'),
  );

  test('completes when the task completes', () async {
    final states = StreamController<TaskState>();
    await awaitUploadWithCap(
      completion: Future<void>.value(),
      states: states.stream,
      cancel: () async => true,
    );
    await states.close();
  });

  test(
    'a canceled state ends the wait with code canceled (not counted)',
    () async {
      final states = StreamController<TaskState>();
      final pending = Completer<void>();
      final wait = awaitUploadWithCap(
        completion: pending.future,
        states: states.stream,
        cancel: () async => true,
      );
      states.add(TaskState.running);
      states.add(TaskState.canceled);
      await expectLater(wait, canceled());
      await states.close();
    },
  );

  test('a task that never ends is cancelled at the cap', () async {
    var cancelled = 0;
    final wait = awaitUploadWithCap(
      completion: Completer<void>().future,
      states: const Stream<TaskState>.empty(),
      cancel: () async {
        cancelled++;
        return true;
      },
      cap: const Duration(milliseconds: 20),
    );
    await expectLater(wait, canceled());
    expect(cancelled, 1);
  });

  test('a task error is passed on as is', () async {
    final wait = awaitUploadWithCap(
      completion: Future<void>.error(
        FirebaseException(plugin: 'firebase_storage', code: 'unauthorized'),
      ),
      states: const Stream<TaskState>.empty(),
      cancel: () async => true,
    );
    await expectLater(
      wait,
      throwsA(
        isA<FirebaseException>().having((e) => e.code, 'code', 'unauthorized'),
      ),
    );
  });
}
