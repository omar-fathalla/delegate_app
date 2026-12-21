import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/attendance/domain/attendance_auto_close.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';

/// Key the callers put the Firestore document id under in each
/// `attendance_logs` map (`{...doc.data(), kAttendanceDocIdKey: doc.id}`), so a
/// check-out can be matched to its own check-in (TAS-574).
const String kAttendanceDocIdKey = '_id';

/// One attendance session: a check-in and the check-out paired with it.
class AttendanceSession {
  const AttendanceSession({
    required this.checkIn,
    required this.checkInTime,
    this.checkOut,
    this.checkOutTime,
  });

  /// The `check_in` record.
  final Map<String, dynamic> checkIn;
  final DateTime checkInTime;

  /// The paired `check_out` record, when there is one.
  final Map<String, dynamic>? checkOut;

  /// From the check-out record, else the `checkOutTime` stamped on the
  /// check-in (HR fix / fix2). Null = no check-out yet.
  final DateTime? checkOutTime;

  String? get id => checkIn[kAttendanceDocIdKey]?.toString();

  /// `missingCheckOut` / `isAutoCheckOut` on this session's records only.
  bool get flagged => MissingCheckOutRule.flaggedIn([checkIn, checkOut]);

  /// HR set this session's times by hand.
  bool get manuallyAdjusted =>
      MissingCheckOutRule.adjustedIn([checkIn, checkOut]);

  /// TAS-362: a forgotten session that HR has not fixed yet (counts zero).
  bool isUnpaid(DateTime now, {DateTime? ruleFrom}) =>
      MissingCheckOutRule.isUnpaid(
        checkIn: checkInTime,
        checkOut: checkOutTime,
        flagged: flagged,
        manuallyAdjusted: manuallyAdjusted,
        now: now,
        ruleFrom: ruleFrom,
      );
}

/// Pairs every `check_in` in [logs] with its `check_out`, in the order the HR
/// attendance detail screen uses (TAS-574):
/// 1. a check-out whose `relatedCheckInId` is the check-in's id;
/// 2. the check-out named by the check-in's `checkOutDocId`;
/// 3. else the earliest unpaired check-out of the same calendar day after the
///    check-in (old data with no link);
/// 4. TAS-944: else, once step 3 has run for every check-in, the earliest
///    unpaired check-out with no `relatedCheckInId` after the check-in and
///    within [kAttendanceAutoCloseAfter] (an overnight session with no link,
///    e.g. 8 PM → 1 AM). Step 3 goes first so a check-out of 1 AM stays with
///    an unlinked check-in of 00:30 the same day.
/// The check-out time falls back to `checkOutTime` stamped on the check-in.
/// Each check-out is used once. Sessions come back sorted by check-in time.
List<AttendanceSession> pairAttendanceSessions(
  Iterable<Map<String, dynamic>> logs,
) {
  final checkIns = <(Map<String, dynamic>, DateTime)>[];
  final checkOuts = <(Map<String, dynamic>, DateTime)>[];
  for (final log in logs) {
    final ts = log['timestamp'];
    if (ts is! Timestamp) continue;
    final type = log['type']?.toString();
    if (type == 'check_in') {
      checkIns.add((log, ts.toDate()));
    } else if (type == 'check_out') {
      checkOuts.add((log, ts.toDate()));
    }
  }
  checkIns.sort((a, b) => a.$2.compareTo(b.$2));
  checkOuts.sort((a, b) => a.$2.compareTo(b.$2));

  final used = <int>{};
  int? findLinked(String? inId, String? outId) {
    for (var i = 0; i < checkOuts.length; i++) {
      if (used.contains(i)) continue;
      final out = checkOuts[i].$1;
      if (inId != null &&
          inId.isNotEmpty &&
          out['relatedCheckInId']?.toString() == inId)
        return i;
    }
    if (outId != null && outId.isNotEmpty) {
      for (var i = 0; i < checkOuts.length; i++) {
        if (used.contains(i)) continue;
        if (checkOuts[i].$1[kAttendanceDocIdKey]?.toString() == outId) return i;
      }
    }
    return null;
  }

  // Linked pairs first, so the chronological fallback never takes a
  // check-out that belongs to another session.
  final matched = <int, int>{};
  for (var j = 0; j < checkIns.length; j++) {
    final data = checkIns[j].$1;
    final i = findLinked(
      data[kAttendanceDocIdKey]?.toString(),
      data['checkOutDocId']?.toString(),
    );
    if (i != null) {
      used.add(i);
      matched[j] = i;
    }
  }
  final linkedOutIds = {
    for (final o in checkOuts)
      if ((o.$1['relatedCheckInId']?.toString() ?? '').isNotEmpty)
        o.$1['relatedCheckInId'].toString(),
  };

  bool unlinked(int i) =>
      (checkOuts[i].$1['relatedCheckInId']?.toString() ?? '').isEmpty;

  // A check-in that has a stamped time or a known link never steals an
  // unlinked check-out.
  bool canFallBack(int j) {
    final data = checkIns[j].$1;
    final inId = data[kAttendanceDocIdKey]?.toString();
    return data['checkOutTime'] is! Timestamp &&
        !(inId != null && linkedOutIds.contains(inId));
  }

  // Step 3: the same calendar day, for every check-in first.
  for (var j = 0; j < checkIns.length; j++) {
    if (matched.containsKey(j) || !canFallBack(j)) continue;
    final inTime = checkIns[j].$2;
    for (var i = 0; i < checkOuts.length; i++) {
      if (used.contains(i) || !unlinked(i)) continue;
      final t = checkOuts[i].$2;
      if (t.year == inTime.year &&
          t.month == inTime.month &&
          t.day == inTime.day &&
          t.isAfter(inTime)) {
        matched[j] = i;
        used.add(i);
        break;
      }
    }
  }

  // Step 4 (TAS-944): across midnight, inside the auto-close window.
  for (var j = 0; j < checkIns.length; j++) {
    if (matched.containsKey(j) || !canFallBack(j)) continue;
    final inTime = checkIns[j].$2;
    final limit = inTime.add(kAttendanceAutoCloseAfter);
    for (var i = 0; i < checkOuts.length; i++) {
      if (used.contains(i) || !unlinked(i)) continue;
      final t = checkOuts[i].$2;
      if (!t.isAfter(inTime)) continue;
      if (t.isAfter(limit)) break;
      // A later check-in sits between them: that check-out is not this one's.
      final nextIn = j + 1 < checkIns.length ? checkIns[j + 1].$2 : null;
      if (nextIn != null && nextIn.isBefore(t)) break;
      matched[j] = i;
      used.add(i);
      break;
    }
  }

  final sessions = <AttendanceSession>[];
  for (var j = 0; j < checkIns.length; j++) {
    final (data, inTime) = checkIns[j];
    final stamped = data['checkOutTime'];
    final outIndex = matched[j];
    final out = outIndex == null ? null : checkOuts[outIndex];
    sessions.add(
      AttendanceSession(
        checkIn: data,
        checkInTime: inTime,
        checkOut: out?.$1,
        checkOutTime:
            out?.$2 ?? (stamped is Timestamp ? stamped.toDate() : null),
      ),
    );
  }
  return sessions;
}
