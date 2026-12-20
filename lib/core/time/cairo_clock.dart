import 'package:timezone/timezone.dart' as tz;

import 'tz_subset_data.g.dart';

/// Africa/Cairo helpers for civil calendar days (Live Tracking, etc.).
///
/// Uses [package:timezone] with an explicit cached [tz.Location] for
/// `Africa/Cairo`. Never sets a device or company zone as [tz.local] (it stays
/// UTC) and never uses device local / [DateTime.toLocal] for day math.
///
/// Pinned dependency: `timezone: 0.11.2` (embedded IANA tzdb **2026e**, TAS-375).
///
/// TAS-1027: only the zones the app uses (`Africa/Cairo`, `Asia/Dubai`, see
/// [tzSubsetZoneNames]) are loaded, from `tz_subset_data.g.dart`
/// (`dart run tool/gen_tz_subset.dart`), instead of the whole IANA database
/// (`package:timezone/data/latest.dart`, ~836 KB of the web main.dart.js).
class CairoClock {
  CairoClock._();

  static bool _initialized = false;
  static tz.Location? _cairo;

  /// Eager init — call from every app entrypoint and from test `setUpAll`.
  /// Safe to call more than once.
  static void ensureInitialized() {
    if (_initialized && _cairo != null) return;
    for (final location in buildTzSubsetLocations()) {
      tz.timeZoneDatabase.add(location);
    }
    // Same state `initializeTimeZones()` left behind: tz.local is UTC (it is a
    // `late` variable in package:timezone and would throw if never set).
    tz.timeZoneDatabase.add(tz.UTC);
    tz.setLocalLocation(tz.UTC);
    _cairo = tz.getLocation('Africa/Cairo');
    _initialized = true;
  }

  static tz.Location get cairo {
    final loc = _cairo;
    if (!_initialized || loc == null) {
      throw StateError(
        'CairoClock.ensureInitialized() must run before Africa/Cairo helpers '
        '(main.dart / main_real_test.dart / test setUpAll).',
      );
    }
    return loc;
  }

  /// Wall-clock components in Africa/Cairo for an absolute instant.
  /// [value] is converted with `.toUtc()` first — never via device local.
  static tz.TZDateTime toCairo(DateTime value) {
    return tz.TZDateTime.from(value.toUtc(), cairo);
  }

  static bool isSameCairoCalendarDay(DateTime a, DateTime b) {
    final ca = toCairo(a);
    final cb = toCairo(b);
    return ca.year == cb.year && ca.month == cb.month && ca.day == cb.day;
  }
}
