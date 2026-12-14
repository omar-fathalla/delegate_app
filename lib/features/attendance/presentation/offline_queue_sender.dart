import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/offline_rejections.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// TAS-787: sends the check-ins/check-outs saved offline as soon as the app
/// can, on any tab: when the shell opens, when the app comes back to the
/// front, and when the network comes back. Before this only the attendance
/// tab (built lazily) sent them, so a delegate who stayed on the home tab
/// was invisible to the supervisor and HR.
///
/// [send] is `AttendanceRepository.syncPendingAttendance`, which runs one
/// pass at a time per delegate, so this and the attendance tab never send
/// the same item twice. A refusal from any run (this one, the tab's, or an
/// online check-in's) waits in [OfflineRejections]; this is the only place
/// that shows it ([onRejected]) and clears it.
///
/// TAS-1009: on a weak network nothing above fires, so it also keeps trying
/// while something is queued (see [retryDelays] and [queueChanges]).
class OfflineQueueSender with WidgetsBindingObserver {
  OfflineQueueSender({
    required this.delegateId,
    required this.send,
    required this.pendingCount,
    required this.offline,
    required this.onRejected,
    this.queueChanges,
    this.retryDelays = defaultRetryDelays,
    this.maxRetries = defaultMaxRetries,
  });

  /// TAS-1009: 15 s, 60 s, then every 3 minutes (the last delay repeats).
  static const List<Duration> defaultRetryDelays = [
    Duration(seconds: 15),
    Duration(seconds: 60),
    Duration(minutes: 3),
  ];

  /// About an hour of tries (15 s + 60 s + 18 x 3 min). An item the server
  /// keeps failing for another reason must not call it all shift long.
  static const int defaultMaxRetries = 20;

  final String delegateId;
  final Future<Either<Failure, void>> Function() send;
  final int Function() pendingCount;

  /// App-wide "no network" flag (`ConnectivityStatus.instance.isOffline`).
  final ValueListenable<bool> offline;
  final void Function(String message) onRejected;

  /// TAS-1009: `AttendanceOfflineQueue.changes`. It bumps on every add and
  /// remove of any delegate, so only a rise in [pendingCount] counts as
  /// "something was just saved offline".
  final ValueListenable<int>? queueChanges;

  /// TAS-1009: on a weak network the phone stays "online" (no network
  /// event) while the server does not answer. Try again after these delays
  /// while something is still queued, the app is online and in the
  /// foreground; the last delay repeats until the queue is empty.
  final List<Duration> retryDelays;

  /// Timed tries in a row before they stop; resume, network back or a new
  /// saved item start them again.
  final int maxRetries;

  bool _attached = false;
  bool _disposed = false;
  bool _wasOffline = false;
  bool _foreground = true;
  int _lastPending = 0;
  int _retryIndex = 0;
  int _retries = 0;
  Timer? _retry;

  void attach() {
    if (_attached || _disposed) return;
    _attached = true;
    WidgetsBinding.instance.addObserver(this);
    _foreground = !_isBackground(WidgetsBinding.instance.lifecycleState);
    _wasOffline = offline.value;
    offline.addListener(_onConnectivity);
    _lastPending = pendingCount();
    queueChanges?.addListener(_onQueueChanged);
    OfflineRejections.latest.addListener(_showRejection);
    _showRejection();
    unawaited(trigger());
  }

  static bool _isBackground(AppLifecycleState? state) =>
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.detached;

  void _showRejection() {
    if (_disposed) return;
    final message = OfflineRejections.take(delegateId);
    if (message != null) onRejected(message);
  }

  void _onConnectivity() {
    final now = offline.value;
    final back = _wasOffline && !now;
    _wasOffline = now;
    // Offline: no timer; the network-back event starts again.
    if (now) _cancelRetry();
    if (back) _fresh();
  }

  /// Something new was saved on the phone (the server just failed, so not
  /// right away): start the retries again from the first delay. A removal
  /// only lowers the count and changes nothing.
  void _onQueueChanged() {
    if (_disposed) return;
    final now = pendingCount();
    final grew = now > _lastPending;
    _lastPending = now;
    if (!grew || offline.value || !_foreground) return;
    _resetBackoff();
    _scheduleRetry();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _fresh();
    } else if (_isBackground(state)) {
      // No timed retries from the background; resume sends again
      // (`_fresh`). A network-back event still sends once, as before.
      _foreground = false;
      _cancelRetry();
    }
  }

  void _fresh() {
    _resetBackoff();
    unawaited(trigger());
  }

  void _resetBackoff() {
    _retryIndex = 0;
    _retries = 0;
  }

  void _cancelRetry() {
    _retry?.cancel();
    _retry = null;
  }

  /// One timer only (two triggers can overlap: resume and network back).
  void _scheduleRetry() {
    _cancelRetry();
    if (_disposed || !_foreground || retryDelays.isEmpty) return;
    if (_retries >= maxRetries) return;
    _retries++;
    final last = retryDelays.length - 1;
    final delay = retryDelays[_retryIndex < last ? _retryIndex : last];
    if (_retryIndex < last) _retryIndex++;
    _retry = Timer(delay, () {
      _retry = null;
      unawaited(trigger());
    });
  }

  /// One send if something is queued and the phone is online; then, while
  /// something is still queued, the next try (whatever the result, a thrown
  /// error included).
  @visibleForTesting
  Future<void> trigger() async {
    if (_disposed || offline.value || pendingCount() == 0) return;
    _cancelRetry();
    try {
      await send();
    } catch (_) {
      // Retried below like a failure.
    }
    if (_disposed) return;
    // Offline: the network-back event starts again (`_fresh`).
    if (offline.value || pendingCount() == 0) {
      _cancelRetry();
      return;
    }
    // Already set while this send ran (a new item, or an overlapping
    // trigger that finished first): keep that one timer.
    if (_retry != null) return;
    _scheduleRetry();
  }

  @visibleForTesting
  bool get hasRetryScheduled => _retry != null;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelRetry();
    if (_attached) {
      WidgetsBinding.instance.removeObserver(this);
      offline.removeListener(_onConnectivity);
      queueChanges?.removeListener(_onQueueChanged);
      OfflineRejections.latest.removeListener(_showRejection);
    }
  }
}
