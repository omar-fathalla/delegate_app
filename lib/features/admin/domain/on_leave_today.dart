import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/hr/domain/leave_overlap.dart';

/// TAS-739: who is on an approved leave on one day, for the supervisor's
/// «Absent Today» count and the attendance sheet behind it.
///
/// A delegate is on leave when an approved, full-day leave covers [day].
/// Hourly excuses (late arrival, early leave) do not count: the delegate is
/// still expected that day. Same day range as the HR attendance tab.
///
/// With [zone] (TAS-739 follow-up), [day] and the leave's start and end are
/// read as calendar days in the company's zone, not the device's. A Dubai
/// leave saved at Dubai midnight is the 8th on a Cairo phone without it.
Set<String> delegatesOnFullDayLeave(
  Iterable<Map<String, dynamic>> leaveDocs,
  DateTime day, {
  String? zone,
}) {
  final d = zone == null
      ? DateTime(day.year, day.month, day.day)
      : CompanyClock.today(day, zone);
  final ids = <String>{};
  for (final data in leaveDocs) {
    final uid = (data['delegateUid'] ?? data['delegateUID'] ?? '').toString();
    if (uid.isEmpty) continue;
    final span = LeaveSpan.fromMap('', data);
    if (span == null || !span.isApproved || span.isHourly) continue;
    var start = span.start;
    var end = span.end;
    if (zone != null) {
      start = _zoneDay(data['startDate'], zone) ?? start;
      end = _zoneDay(data['endDate'], zone) ?? start;
      if (end.isBefore(start)) end = start;
    }
    if (d.isBefore(start) || d.isAfter(end)) continue;
    ids.add(uid);
  }
  return ids;
}

DateTime? _zoneDay(Object? v, String zone) {
  final DateTime? t = v is Timestamp ? v.toDate() : (v is DateTime ? v : null);
  return t == null ? null : CompanyClock.today(t, zone);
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
