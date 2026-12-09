import 'package:delegate_app/features/hr/domain/leave_overlap.dart';

/// TAS-739: who is on an approved leave on one day, for the supervisor's
/// «Absent Today» count and the attendance sheet behind it.
///
/// A delegate is on leave when an approved, full-day leave covers [day].
/// Hourly excuses (late arrival, early leave) do not count: the delegate is
/// still expected that day. Same day range as the HR attendance tab.
Set<String> delegatesOnFullDayLeave(
  Iterable<Map<String, dynamic>> leaveDocs,
  DateTime day,
) {
  final d = DateTime(day.year, day.month, day.day);
  final ids = <String>{};
  for (final data in leaveDocs) {
    final uid = (data['delegateUid'] ?? data['delegateUID'] ?? '').toString();
    if (uid.isEmpty) continue;
    final span = LeaveSpan.fromMap('', data);
    if (span == null || !span.isApproved || span.isHourly) continue;
    if (d.isBefore(span.start) || d.isAfter(span.end)) continue;
    ids.add(uid);
  }
  return ids;
}

/// TAS-739: today's absent count. A delegate who checked in is present even
/// when a leave covers the day; one on leave who did not check in is neither
/// present nor absent.
///
/// Before TAS-739 absent was `totalDelegates - checkedIn`; it still is, minus
/// the delegates of [delegateUids] (the ones the card counts) who are in
/// [onLeaveIds] and not in [checkedInIds]. The result never goes below zero.
({int absent, int onLeave}) absentExcludingLeave({
  required int totalDelegates,
  required Iterable<String> delegateUids,
  required Set<String> checkedInIds,
  required Set<String> onLeaveIds,
}) {
  final uids = delegateUids.where((u) => u.isNotEmpty).toSet();
  final total = totalDelegates < 0 ? 0 : totalDelegates;
  final onLeave = uids
      .where((u) => onLeaveIds.contains(u) && !checkedInIds.contains(u))
      .length;
  final absent = (total - checkedInIds.length - onLeave).clamp(0, total);
  return (absent: absent, onLeave: onLeave);
}
