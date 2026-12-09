import 'package:flutter/foundation.dart';

/// TAS-787: a check-in/check-out saved offline that the server refused.
@immutable
class OfflineRejectionNotice {
  const OfflineRejectionNotice({required this.userId, required this.message});

  final String userId;
  final String message;
}

/// TAS-787: the one place a refusal waits until the delegate is told.
///
/// `syncPendingAttendance` can be started by the shell, the attendance tab,
/// or a new online check-in/check-out (which drops the result). Whoever
/// started it, the refusal is put here, and only the delegate shell
/// (`OfflineQueueSender`) shows it and clears it, so it is shown once. It is
/// kept in memory only: if no shell is open it waits until one opens, and
/// it is lost if the app is closed first (TAS-790).
class OfflineRejections {
  OfflineRejections._();

  static final ValueNotifier<OfflineRejectionNotice?> latest =
      ValueNotifier<OfflineRejectionNotice?>(null);

  static void report(String userId, String message) =>
      latest.value = OfflineRejectionNotice(userId: userId, message: message);

  /// The waiting refusal of [userId], cleared; null if none.
  static String? take(String userId) {
    final n = latest.value;
    if (n == null || n.userId != userId) return null;
    latest.value = null;
    return n.message;
  }
}
