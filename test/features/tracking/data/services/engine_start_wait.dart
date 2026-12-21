import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

/// TAS-1071 / TAS-1094: [DelegateTrackingEngine.startTrackingSession] is a
/// chain of awaits (the supervisor switch read, the permission check, since
/// TAS-1049 the app language for the notification, then the stream and the
/// first ping). One [pumpEventQueue] gives it a fixed 20 event-loop turns and
/// the chain does not always fit on a loaded runner (Expected 1, Actual 0).
///
/// A check that something DID happen waits for it here instead: queue pumps
/// until [done] holds, up to [max] of wall time. A check that nothing
/// happened still pumps once, so it does not slow the suite.
Future<void> pumpUntil(
  bool Function() done, {
  Duration max = const Duration(seconds: 10),
}) async {
  final clock = Stopwatch()..start();
  while (!done() && clock.elapsed < max) {
    await pumpEventQueue();
  }
}

/// Waits for a start or restart the test does not await (the fakes never
/// answer the first ping's position, so the future may never end): until
/// [start] completes (paused, refused or denied paths) or the chain reached
/// the first ping ([reachedPing]).
Future<void> pumpStart(
  Future<void> start, {
  required bool Function() reachedPing,
}) async {
  var finished = false;
  unawaited(start.whenComplete(() => finished = true));
  await pumpUntil(() => finished || reachedPing());
}
