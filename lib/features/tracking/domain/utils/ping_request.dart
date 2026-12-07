import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-716: the supervisor's «request location» button writes only
/// `pingRequestedAt` (+ `pingRequestedBy`) on `delegate_tracking/{uid}`.
/// The delegate's phone already listens to that doc for the whole shift, so
/// it answers by sending one real location point.
///
/// Every point the phone writes changes the same doc, so the phone must
/// answer each request once: only a value newer than the last one it saw,
/// never a pending (null) server timestamp, never a request from before this
/// shift's check-in, and not more than once per [pingRequestThrottle].
const pingRequestThrottle = Duration(seconds: 30);

/// The request time on a tracking doc, or null when there is none yet
/// (a pending `serverTimestamp` reads as null on the writer's own snapshot).
DateTime? pingRequestedAtOf(Map<String, dynamic> data) {
  final value = data['pingRequestedAt'];
  return value is Timestamp ? value.toDate() : null;
}

/// Whether the phone should send a location point for [requestedAt].
///
/// [lastSeen] is the newest request the phone already handled (answered or
/// skipped), [shiftCheckInTime] the check-in of the shift it tracks, and
/// [lastAnsweredAt] the device time of its last answer.
bool shouldAnswerPingRequest({
  required DateTime? requestedAt,
  required DateTime? lastSeen,
  required DateTime? shiftCheckInTime,
  required DateTime? lastAnsweredAt,
  required DateTime now,
}) {
  if (requestedAt == null) return false;
  if (lastSeen != null && !requestedAt.isAfter(lastSeen)) return false;
  if (shiftCheckInTime != null && requestedAt.isBefore(shiftCheckInTime)) {
    return false;
  }
  if (lastAnsweredAt != null &&
      now.difference(lastAnsweredAt) < pingRequestThrottle) {
    return false;
  }
  return true;
}
