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
class OfflineQueueSender with WidgetsBindingObserver {
  OfflineQueueSender({
    required this.delegateId,
    required this.send,
    required this.pendingCount,
    required this.offline,
    required this.onRejected,
    this.retryDelays = const [Duration(seconds: 15), Duration(seconds: 60)],
  });

  final String delegateId;
  final Future<Either<Failure, void>> Function() send;
  final int Function() pendingCount;

  /// App-wide "no network" flag (`ConnectivityStatus.instance.isOffline`).
  final ValueListenable<bool> offline;
  final void Function(String message) onRejected;

  /// The network event can come before the internet really works: try again
  /// after these delays while something is still queued.
  final List<Duration> retryDelays;

  bool _attached = false;
  bool _disposed = false;
  bool _wasOffline = false;
  int _retryIndex = 0;
  Timer? _retry;

  void attach() {
    if (_attached || _disposed) return;
    _attached = true;
    WidgetsBinding.instance.addObserver(this);
    _wasOffline = offline.value;
    offline.addListener(_onConnectivity);
    OfflineRejections.latest.addListener(_showRejection);
    _showRejection();
    unawaited(trigger());
  }

  void _showRejection() {
    if (_disposed) return;
    final message = OfflineRejections.take(delegateId);
    if (message != null) onRejected(message);
  }

  void _onConnectivity() {
    final now = offline.value;
    final back = _wasOffline && !now;
    _wasOffline = now;
    if (back) _fresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _fresh();
  }

  void _fresh() {
    _retryIndex = 0;
    unawaited(trigger());
  }

  /// One send if something is queued and the phone is online.
  @visibleForTesting
  Future<void> trigger() async {
    if (_disposed || offline.value || pendingCount() == 0) return;
    _retry?.cancel();
    _retry = null;
    final Either<Failure, void> result;
    try {
      result = await send();
    } catch (_) {
      return;
    }
    if (_disposed) return;
    // Two triggers can overlap (resume and network back): one timer only.
    _retry?.cancel();
    _retry = null;
    if (result.isLeft() &&
        pendingCount() > 0 &&
        _retryIndex < retryDelays.length) {
      _retry = Timer(retryDelays[_retryIndex++], () => unawaited(trigger()));
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _retry?.cancel();
    if (_attached) {
      WidgetsBinding.instance.removeObserver(this);
      offline.removeListener(_onConnectivity);
      OfflineRejections.latest.removeListener(_showRejection);
    }
  }
}
