import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:timezone/timezone.dart' as tz;

/// TAS-740: the civil calendar day of a company («today» in Live Tracking and
/// the attendance it pulls in), instead of always Africa/Cairo.
///
/// There is no time-zone field on companies yet. The zone is, in order:
/// 1. `company_payroll_configs/{companyId}.timeZone` when it holds a zone
///    this app supports (see [supportedZones]) — read first so the field can
///    be added later without a client change;
/// 2. `Asia/Dubai` when that config's `currency` is `AED` (TAS-733: the only
///    UAE companies are the AED ones);
/// 3. otherwise `Africa/Cairo`, so every Egyptian company is unchanged.
///
/// Like [CairoClock], never uses the device zone and never calls
/// [tz.setLocalLocation]. Requires [CairoClock.ensureInitialized] (it loads
/// the zones of `tz_subset_data.g.dart`, Asia/Dubai included, TAS-1027).
class CompanyClock {
  CompanyClock._();

  static const String cairoZone = 'Africa/Cairo';
  static const String dubaiZone = 'Asia/Dubai';

  /// Zones a company may use. An unknown `timeZone` value falls back to the
  /// currency rule, never to an arbitrary zone.
  static const Set<String> supportedZones = {cairoZone, dubaiZone};

  /// The IANA zone of a company from its payroll config fields.
  static String zoneFor({Object? timeZone, Object? currency}) {
    final explicit = timeZone?.toString().trim() ?? '';
    if (supportedZones.contains(explicit)) return explicit;
    if (currency?.toString().trim().toUpperCase() == 'AED') return dubaiZone;
    return cairoZone;
  }

  static final Map<String, tz.Location> _locations = {};

  /// The [tz.Location] of [zone]; Africa/Cairo for an unsupported name.
  static tz.Location location(String zone) {
    final name = supportedZones.contains(zone) ? zone : cairoZone;
    // Throws the same StateError as CairoClock when not initialised.
    final cairo = CairoClock.cairo;
    if (name == cairoZone) return cairo;
    return _locations[name] ??= tz.getLocation(name);
  }

  /// Wall clock of [value] in [zone]; `.toUtc()` first, never device local.
  static tz.TZDateTime toZone(DateTime value, String zone) =>
      tz.TZDateTime.from(value.toUtc(), location(zone));

  /// The calendar day of [now] in [zone], as a date (no time).
  static DateTime today(DateTime now, String zone) {
    final c = toZone(now, zone);
    return DateTime(c.year, c.month, c.day);
  }

  static bool isSameCalendarDay(DateTime a, DateTime b, String zone) {
    final ca = toZone(a, zone);
    final cb = toZone(b, zone);
    return ca.year == cb.year && ca.month == cb.month && ca.day == cb.day;
  }
}
