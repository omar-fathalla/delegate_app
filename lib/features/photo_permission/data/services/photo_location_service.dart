import 'dart:async';
import 'dart:ui' show Locale;

import 'package:delegate_app/features/attendance/presentation/attendance_location_fetcher.dart';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../../domain/entities/photo_geo.dart';
import 'photo_stamp_map.dart';

/// TAS-1149: what the internet knows about one spot: its address and a map
/// picture of the streets around it. Either may still be missing.
@immutable
class PhotoStampPlace {
  const PhotoStampPlace({required this.at, this.address, this.map});

  /// The position the place was looked up for.
  final PhotoGeo at;
  final String? address;
  final PhotoStampMap? map;

  /// This place with whatever [other] knows and it does not; the same object
  /// when that is nothing.
  PhotoStampPlace filledFrom(PhotoStampPlace other) {
    final addsAddress = address == null && other.address != null;
    final addsMap = map == null && other.map != null;
    if (!addsAddress && !addsMap) return this;
    return PhotoStampPlace(
      at: at,
      address: address ?? other.address,
      map: map ?? other.map,
    );
  }

  /// Photos this close share the place.
  static const double reuseMeters = 30;

  bool covers(PhotoGeo geo) =>
      Geolocator.distanceBetween(
        at.latitude,
        at.longitude,
        geo.latitude,
        geo.longitude,
      ) <=
      reuseMeters;
}

/// Reads the phone's position for the photo stamp. GPS only, so it works
/// offline. Any failure (service off, permission refused, no fix) is null:
/// a photo is never blocked by its location.
class PhotoLocationReader {
  PhotoLocationReader({
    AttendanceLocationFetcher? fetcher,
    Future<bool> Function()? ensurePermission,
    Future<List<Placemark>> Function(double lat, double lng)? lookUp,
    PhotoStampMapLoader? maps,
    DateTime Function()? now,
  }) : _fetcher =
           fetcher ??
           AttendanceLocationFetcher(
             highAccuracyTimeout: const Duration(seconds: 6),
             mediumAccuracyTimeout: const Duration(seconds: 4),
           ),
       _ensurePermission = ensurePermission,
       _lookUp = lookUp,
       _maps = maps ?? PhotoStampMapLoader(),
       _now = now ?? DateTime.now;

  final AttendanceLocationFetcher _fetcher;
  final Future<bool> Function()? _ensurePermission;
  final Future<List<Placemark>> Function(double lat, double lng)? _lookUp;
  final PhotoStampMapLoader _maps;
  final DateTime Function() _now;

  /// How long one good reading serves the next photos.
  static const Duration maxAge = Duration(minutes: 2);
  static const Duration addressTimeout = Duration(seconds: 6);

  PhotoGeo? _last;
  DateTime? _lastAt;
  Future<PhotoGeo?>? _running;
  bool _asked = false;
  DateTime? _failedAt;

  /// After a failed reading the next photos do not wait for another one.
  static const Duration retryAfter = Duration(seconds: 30);

  /// The position now, or a good one from the last two minutes. [force]
  /// tries again at once after a failure (the person asked for it).
  Future<PhotoGeo?> read({bool force = false}) {
    final failed = _failedAt;
    if (!force && failed != null) {
      final since = _now().difference(failed);
      if (!since.isNegative && since < retryAfter) return Future.value();
    }
    final last = _last;
    final at = _lastAt;
    if (last != null && at != null) {
      final age = _now().difference(at);
      if (!age.isNegative &&
          age <= maxAge &&
          (last.accuracy ?? double.infinity) <= PhotoGeo.preciseMeters) {
        return Future.value(last);
      }
    }
    return _running ??= _read().whenComplete(() => _running = null);
  }

  Future<PhotoGeo?> _read() async {
    try {
      if (!await (_ensurePermission ?? _permitted)()) return null;
      // Only a search that found nothing holds the next one back: GPS off or
      // a refused permission answers at once and may change any moment.
      _failedAt = null;
      final fix = await _fetcher.fetch();
      if (fix == null) {
        _failedAt = _now();
        return null;
      }
      final geo = photoGeoOf(fix.position);
      if (geo != null) {
        _last = geo;
        _lastAt = fix.position.timestamp;
      }
      return geo;
    } catch (e) {
      debugPrint('TAS-1149: no position for the photo: ${e.runtimeType}');
      return null;
    }
  }

  Future<bool> _permitted() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var p = await Geolocator.checkPermission();
    // Asked once per camera screen, not before every photo.
    if (p == LocationPermission.denied && !_asked) {
      _asked = true;
      p = await Geolocator.requestPermission();
    }
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  }

  /// Gets the map of a branch ready for [map].
  Future<void> prepareMap(String organizationId, String branchId) =>
      _maps.prepare(organizationId, branchId);

  /// The streets around [geo]; null when no ready map shows it.
  PhotoStampMap? map(PhotoGeo geo) => _maps.mapAt(geo);

  /// The address of [geo] from the phone's geocoder; null offline.
  Future<String?> address(PhotoGeo geo) async {
    try {
      final look =
          _lookUp ??
          (double lat, double lng) => Geocoding().placemarkFromCoordinates(
            lat,
            lng,
            locale: const Locale('ar'), // the stamp is Arabic
          );
      final found = await look(
        geo.latitude,
        geo.longitude,
      ).timeout(addressTimeout);
      return found.isEmpty ? null : photoAddressOf(found.first);
    } catch (e) {
      debugPrint('TAS-1149: no address for the photo: ${e.runtimeType}');
      return null;
    }
  }
}

/// Null for 0,0 (no position). The altitude is dropped when the phone says 0
/// with no accuracy for it: that is how "unknown" arrives.
PhotoGeo? photoGeoOf(Position p) {
  if (p.latitude == 0 && p.longitude == 0) return null;
  final altitudeKnown =
      p.altitude.isFinite && (p.altitude != 0 || p.altitudeAccuracy > 0);
  return PhotoGeo(
    latitude: p.latitude,
    longitude: p.longitude,
    altitude: altitudeKnown ? p.altitude : null,
    accuracy: p.accuracy.isFinite && p.accuracy > 0 ? p.accuracy : null,
    isMocked: p.isMocked,
  );
}

/// One line, no part repeated: street, area, city, governorate, country.
String? photoAddressOf(Placemark p) {
  final parts = <String>[];
  for (final raw in [
    p.street,
    p.subLocality,
    p.locality,
    p.administrativeArea,
    p.country,
  ]) {
    final part = raw?.trim() ?? '';
    if (part.isEmpty || parts.any((x) => x.contains(part))) continue;
    parts.add(part);
  }
  return parts.isEmpty ? null : parts.join('، ');
}
