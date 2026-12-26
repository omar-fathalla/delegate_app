// TAS-1027: the app ships only the zones it uses (tz_subset_data.g.dart)
// instead of the whole IANA database. These tests prove the subset gives the
// same answers as the full database and covers every zone the app may use.
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/core/time/tz_subset_data.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as full;
import 'package:timezone/timezone.dart' as tz;

void main() {
  test('CairoClock loads the subset and leaves tz.local at UTC', () {
    CairoClock.ensureInitialized();
    // Same as initializeTimeZones(): tz.local is package:timezone's UTC.
    expect(tz.local.name, 'Etc/UTC');
    expect(tz.getLocation('Etc/UTC').name, 'Etc/UTC');
    expect(CairoClock.cairo.name, 'Africa/Cairo');
    expect(CompanyClock.location(CompanyClock.dubaiZone).name, 'Asia/Dubai');
  });

  test('every zone CompanyClock supports is in the subset', () {
    expect(tzSubsetZoneNames.toSet(), containsAll(CompanyClock.supportedZones));
    expect(
      buildTzSubsetLocations().map((l) => l.name).toList(),
      tzSubsetZoneNames,
    );
  });

  test('subset matches the full database every hour from 2020 to 2035', () {
    // Subset locations are built directly (not read back from the global
    // database), so loading the full database below cannot mask a mismatch.
    final subset = buildTzSubsetLocations();
    full.initializeTimeZones();
    final start = DateTime.utc(2020).millisecondsSinceEpoch;
    final end = DateTime.utc(2036).millisecondsSinceEpoch;
    const hour = 3600 * 1000;
    for (final mine in subset) {
      final reference = tz.getLocation(mine.name);
      expect(identical(reference, mine), isFalse);
      var checked = 0;
      var dstHours = 0;
      for (var t = start; t < end; t += hour) {
        final a = mine.timeZone(t);
        final b = reference.timeZone(t);
        if (a.offset != b.offset ||
            a.isDst != b.isDst ||
            a.abbreviation != b.abbreviation) {
          fail(
            '${mine.name} at ${DateTime.fromMillisecondsSinceEpoch(t, isUtc: true)}: '
            'subset $a, full $b',
          );
        }
        if (a.isDst) dstHours++;
        checked++;
      }
      expect(checked, greaterThan(140000));
      if (mine.name == CompanyClock.cairoZone) {
        // Egypt brought summer time back in 2023: the subset must have it.
        expect(dstHours, greaterThan(0));
      }
    }
  });

  test('Cairo summer and winter wall clock from the subset', () {
    CairoClock.ensureInitialized();
    final summer = CairoClock.toCairo(DateTime.utc(2026, 7, 1, 12));
    final winter = CairoClock.toCairo(DateTime.utc(2026, 1, 1, 12));
    expect(summer.hour, 15);
    expect(winter.hour, 14);
    final dubai = CompanyClock.toZone(
      DateTime.utc(2026, 7, 1, 21),
      CompanyClock.dubaiZone,
    );
    expect(dubai.day, 2);
    expect(dubai.hour, 1);
  });
}
