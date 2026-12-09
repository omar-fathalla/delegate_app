// TAS-740: each company's zone, read once from company_payroll_configs.
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/hr/data/company_time_zone_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AED config is Dubai, EGP / missing is Cairo, one read each', () async {
    final reads = <String>[];
    final cache = CompanyTimeZoneCache(
      read: (id) async {
        reads.add(id);
        return switch (id) {
          'seed-fake-tas740-ae' => {'currency': 'AED'},
          'seed-fake-tas740-eg' => {'currency': 'EGP'},
          _ => null,
        };
      },
    );
    addTearDown(cache.dispose);

    expect(
      cache.of('seed-fake-tas740-ae'),
      CompanyClock.cairoZone,
      reason: 'Cairo until read',
    );
    await cache.ensure([
      'seed-fake-tas740-ae',
      'seed-fake-tas740-eg',
      'seed-fake-tas740-none',
      '',
    ]);
    expect(cache.of('seed-fake-tas740-ae'), CompanyClock.dubaiZone);
    expect(cache.of('seed-fake-tas740-eg'), CompanyClock.cairoZone);
    expect(cache.of('seed-fake-tas740-none'), CompanyClock.cairoZone);
    expect(cache.of(''), CompanyClock.cairoZone);

    await cache.ensure(['seed-fake-tas740-ae']);
    expect(await cache.resolve('seed-fake-tas740-ae'), CompanyClock.dubaiZone);
    expect(reads, hasLength(3));
  });

  test('an explicit timeZone field is used', () async {
    final cache = CompanyTimeZoneCache(
      read: (_) async => {'timeZone': 'Asia/Dubai', 'currency': 'EGP'},
    );
    addTearDown(cache.dispose);
    expect(await cache.resolve('x'), CompanyClock.dubaiZone);
  });

  test('a failed read (rules, offline) is Cairo, and notifies', () async {
    final cache = CompanyTimeZoneCache(
      read: (_) async => throw StateError('permission-denied'),
    );
    addTearDown(cache.dispose);
    var notified = 0;
    cache.addListener(() => notified++);
    expect(await cache.resolve('x'), CompanyClock.cairoZone);
    expect(cache.isKnown('x'), isTrue);
    expect(notified, 1);
  });
}
