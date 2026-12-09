import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/time/company_clock.dart';

import '../entities/delegate_tracking_session.dart';

/// Filters [delegate_tracking] sessions down to delegates who are currently
/// checked in for live tracking.
///
/// "Today" is the civil calendar day of the session's company (TAS-740):
/// [zoneOf] maps `session.companyId` to an IANA zone ([CompanyClock]), and
/// Africa/Cairo (IANA, including DST) when it is not given — never a fixed
/// UTC offset and never the device local zone.
class LiveTrackingActiveFilter {
  LiveTrackingActiveFilter._();

  /// Converts any [DateTime] to an Africa/Cairo wall-clock instant.
  /// Requires [CairoClock.ensureInitialized].
  static DateTime toCairo(DateTime value) => CairoClock.toCairo(value);

  static bool isSameCairoCalendarDay(DateTime a, DateTime b) =>
      CairoClock.isSameCairoCalendarDay(a, b);

  /// Whether [session] should appear on the Live Tracking screen right now.
  ///
  /// Excludes:
  /// - `currentStatus == checkedOut`
  /// - sessions with a [DelegateTrackingSession.checkOutTime] at/after check-in
  /// - sessions whose check-in is not today in the company's zone
  /// - sessions with no check-in time (cannot prove they are today's attendance)
  static bool isCurrentlyCheckedIn(
    DelegateTrackingSession session, {
    required DateTime now,
    String Function(String companyId)? zoneOf,
  }) {
    if (session.currentStatus == TrackingStatus.checkedOut ||
        session.currentStatus == TrackingStatus.suspended) {
      return false;
    }

    final checkIn = session.checkInTime;
    final checkOut = session.checkOutTime;
    if (checkOut != null) {
      if (checkIn == null || !checkOut.isBefore(checkIn)) {
        return false;
      }
    }

    if (checkIn == null) {
      return false;
    }

    if (zoneOf == null) return isSameCairoCalendarDay(checkIn, now);
    return CompanyClock.isSameCalendarDay(
      checkIn,
      now,
      zoneOf(session.companyId),
    );
  }

  static List<T> filterActive<T extends DelegateTrackingSession>(
    List<T> sessions, {
    required DateTime now,
    String Function(String companyId)? zoneOf,
  }) {
    return sessions
        .where((s) => isCurrentlyCheckedIn(s, now: now, zoneOf: zoneOf))
        .toList(growable: false);
  }
}
