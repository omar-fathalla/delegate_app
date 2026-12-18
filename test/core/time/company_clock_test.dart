// TAS-740: «today» in the company's zone. Dubai companies (AED, or an
// explicit `timeZone`) use Asia/Dubai (UTC+4); every other company keeps
// Africa/Cairo exactly as before.
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(CairoClock.ensureInitialized);

  group('zoneFor', () {
    test('AED currency is Asia/Dubai', () {
      expect(CompanyClock.zoneFor(currency: 'AED'), CompanyClock.dubaiZone);
      expect(CompanyClock.zoneFor(currency: ' aed '), CompanyClock.dubaiZone);
    });

    test('EGP, missing or unknown currency is Africa/Cairo', () {
      expect(CompanyClock.zoneFor(currency: 'EGP'), CompanyClock.cairoZone);
      expect(CompanyClock.zoneFor(), CompanyClock.cairoZone);
      expect(CompanyClock.zoneFor(currency: 'USD'), CompanyClock.cairoZone);
    });

    test('an explicit supported timeZone wins over the currency', () {
      expect(
        CompanyClock.zoneFor(timeZone: 'Africa/Cairo', currency: 'AED'),
        CompanyClock.cairoZone,
      );
      expect(
        CompanyClock.zoneFor(timeZone: 'Asia/Dubai', currency: 'EGP'),
        CompanyClock.dubaiZone,
      );
    });

    test('an unsupported timeZone falls back to the currency rule', () {
      expect(
        CompanyClock.zoneFor(timeZone: 'Europe/London', currency: 'AED'),
        CompanyClock.dubaiZone,
      );
      expect(
        CompanyClock.zoneFor(timeZone: 'nonsense'),
        CompanyClock.cairoZone,
      );
    });
  });

  group('isSameCalendarDay / today', () {
    // 00:30 Dubai on 8 Dec = 20:30 UTC on 7 Dec = 22:30 Cairo on 7 Dec.
    final dubaiHalfPastMidnight = DateTime.utc(2026, 12, 7, 20, 30);

    test('Dubai 00:30: today is 8 Dec in Dubai, 7 Dec in Cairo', () {
      expect(
        CompanyClock.today(dubaiHalfPastMidnight, CompanyClock.dubaiZone),
        DateTime(2026, 12, 8),
      );
      expect(
        CompanyClock.today(dubaiHalfPastMidnight, CompanyClock.cairoZone),
        DateTime(2026, 12, 7),
      );
    });

    test('a 00:10 Dubai check-in is still today at 00:30 Dubai', () {
      final checkIn = DateTime.utc(2026, 12, 7, 20, 10); // 00:10 Dubai 8 Dec
      expect(
        CompanyClock.isSameCalendarDay(
          checkIn,
          dubaiHalfPastMidnight,
          CompanyClock.dubaiZone,
        ),
        isTrue,
      );
    });

    test('an 18:00 Dubai check-in is yesterday at 00:30 Dubai', () {
      final checkIn = DateTime.utc(2026, 12, 7, 14); // 18:00 Dubai 7 Dec
      expect(
        CompanyClock.isSameCalendarDay(
          checkIn,
          dubaiHalfPastMidnight,
          CompanyClock.dubaiZone,
        ),
        isFalse,
      );
    });

    test('Cairo zone matches CairoClock exactly (Egypt unchanged)', () {
      final instants = [
        for (var h = 0; h < 48; h++)
          DateTime.utc(2026, 7, 1).add(Duration(minutes: 37 * h)),
      ];
      for (final a in instants) {
        for (final b in instants) {
          expect(
            CompanyClock.isSameCalendarDay(a, b, CompanyClock.cairoZone),
            CairoClock.isSameCairoCalendarDay(a, b),
          );
        }
      }
    });

    test('an unsupported zone name is treated as Cairo', () {
      expect(
        CompanyClock.today(dubaiHalfPastMidnight, 'Europe/London'),
        DateTime(2026, 12, 7),
      );
    });
  });
}
