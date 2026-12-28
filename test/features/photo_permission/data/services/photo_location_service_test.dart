import 'dart:async';

import 'package:delegate_app/features/attendance/presentation/attendance_location_fetcher.dart';
import 'package:delegate_app/features/photo_permission/data/services/photo_location_service.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_geo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

/// TAS-1149. Made-up positions only.
void main() {
  var now = DateTime.utc(2026, 12, 28, 10);
  setUp(() => now = DateTime.utc(2026, 12, 28, 10));

  Position pos({double lat = 30, double acc = 8, bool mocked = false}) =>
      Position(
        latitude: lat,
        longitude: 31,
        timestamp: now,
        accuracy: acc,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
        isMocked: mocked,
      );

  (PhotoLocationReader, int Function()) reader(
    Future<Position> Function() get, {
    bool allowed = true,
    Future<List<Placemark>> Function(double, double)? lookUp,
  }) {
    var reads = 0;
    return (
      PhotoLocationReader(
        fetcher: AttendanceLocationFetcher(
          getCurrentPosition: (_) {
            reads++;
            return get();
          },
          getLastKnownPosition: () async => null,
          now: () => now,
        ),
        ensurePermission: () async => allowed,
        lookUp: lookUp,
        now: () => now,
      ),
      () => reads,
    );
  }

  test('one good reading serves the next photos for two minutes', () async {
    final (r, reads) = reader(() async => pos());
    expect((await r.read())!.latitude, 30);
    now = now.add(const Duration(seconds: 119));
    await r.read();
    expect(reads(), 1);
    now = now.add(const Duration(seconds: 2));
    await r.read();
    expect(reads(), 2);
  });

  test('an imprecise reading is used once, not kept', () async {
    final (r, reads) = reader(() async => pos(acc: 400));
    expect((await r.read())!.accuracy, 400);
    await r.read();
    expect(reads(), 2);
  });

  test('refused permission and any error are "no position"', () async {
    final (refused, reads) = reader(() async => pos(), allowed: false);
    expect(await refused.read(), isNull);
    expect(reads(), 0);
    final (broken, _) = reader(() => Future.error(StateError('gps')));
    expect(await broken.read(), isNull);
  });

  test('a search with no fix is not repeated for 30 s unless asked', () async {
    var none = true;
    final (r, reads) = reader(
      () async => none ? throw TimeoutException('no fix') : pos(),
    );
    expect(await r.read(), isNull);
    expect(reads(), 2, reason: 'high, then medium accuracy');
    none = false;
    expect(await r.read(), isNull);
    expect(reads(), 2);
    expect(await r.read(force: true), isNotNull);
  });

  test('GPS switched on after a refusal is used at once', () async {
    var allowed = false;
    final r = PhotoLocationReader(
      fetcher: AttendanceLocationFetcher(
        getCurrentPosition: (_) async => pos(),
        now: () => now,
      ),
      ensurePermission: () async => allowed,
      now: () => now,
    );
    expect(await r.read(), isNull);
    allowed = true;
    expect(await r.read(), isNotNull);
  });

  test('mock flag kept; unknown altitude and 0,0 dropped', () {
    expect(photoGeoOf(pos(mocked: true))!.isMocked, isTrue);
    expect(photoGeoOf(pos())!.altitude, isNull);
    final zero = Position.fromMap({'latitude': 0.0, 'longitude': 0.0});
    expect(photoGeoOf(zero), isNull);
  });

  test('address: no repeats; offline error is null', () async {
    const geo = PhotoGeo(latitude: 30, longitude: 31);
    final (ok, _) = reader(
      () async => pos(),
      lookUp: (_, _) async => const [
        Placemark(
          street: '5 شارع تجريبي، القاهرة',
          locality: 'القاهرة',
          administrativeArea: 'محافظة القاهرة',
          country: 'مصر',
        ),
      ],
    );
    expect(
      await ok.address(geo),
      '5 شارع تجريبي، القاهرة، محافظة القاهرة، مصر',
    );
    final (off, _) = reader(
      () async => pos(),
      lookUp: (_, _) => Future.error(TimeoutException('offline')),
    );
    expect(await off.address(geo), isNull);
  });

  test('a place covers photos within 30 m', () {
    const at = PhotoGeo(latitude: 30, longitude: 31);
    const place = PhotoStampPlace(at: at, address: 'x');
    expect(
      place.covers(const PhotoGeo(latitude: 30.0002, longitude: 31)),
      isTrue,
    );
    expect(
      place.covers(const PhotoGeo(latitude: 30.0005, longitude: 31)),
      isFalse,
    );
  });

  test('only a real position within 100 m names a place', () {
    PhotoGeo at(double? accuracy, {bool mocked = false}) => PhotoGeo(
      latitude: 30,
      longitude: 31,
      accuracy: accuracy,
      isMocked: mocked,
    );
    expect(at(100).isPrecise, isTrue);
    expect(at(101).isPrecise, isFalse);
    expect(at(null).isPrecise, isFalse);
    expect(at(5, mocked: true).isPrecise, isFalse);
  });
}
