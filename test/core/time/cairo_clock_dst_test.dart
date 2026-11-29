import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-375: `timezone` moved from 0.10.1 (tzdb 2025b) to 0.11.2 (tzdb 2026e)
/// with the flutter_local_notifications upgrade (22 in TAS-375, 23 in TAS-468),
/// which needs timezone 0.11. Egypt's rules must stay:
/// summer time (UTC+3) from the last Friday of April to the last Thursday of
/// October, UTC+2 the rest of the year.
void main() {
  setUpAll(CairoClock.ensureInitialized);

  test('Cairo is UTC+2 in winter', () {
    final c = CairoClock.toCairo(DateTime.utc(2026, 1, 15, 12));
    expect(c.timeZoneOffset, const Duration(hours: 2));
    expect(c.hour, 14);
  });

  test('Cairo is UTC+3 in summer', () {
    final c = CairoClock.toCairo(DateTime.utc(2026, 7, 15, 12));
    expect(c.timeZoneOffset, const Duration(hours: 3));
    expect(c.hour, 15);
  });

  test('summer time starts on the last Friday of April 2026', () {
    // 2026-04-24 is the last Friday; the switch is at 00:00 local (22:00 UTC
    // on the 23rd).
    expect(
      CairoClock.toCairo(DateTime.utc(2026, 4, 23, 21, 59)).timeZoneOffset,
      const Duration(hours: 2),
    );
    expect(
      CairoClock.toCairo(DateTime.utc(2026, 4, 23, 22, 1)).timeZoneOffset,
      const Duration(hours: 3),
    );
  });

  test('a late-night UTC time is already the next Cairo day', () {
    expect(
      CairoClock.isSameCairoCalendarDay(
        DateTime.utc(2026, 7, 15, 21, 30), // 00:30 on the 16th in Cairo
        DateTime.utc(2026, 7, 16, 8),
      ),
      isTrue,
    );
  });
}
