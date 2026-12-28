import 'dart:async';
import 'dart:ui' show Locale;

import 'package:delegate_app/features/attendance/presentation/attendance_location_fetcher.dart';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as img;

import '../../domain/entities/photo_geo.dart';

/// TAS-1149: what the internet adds to a stamp for one spot: its address and
/// a small map picture. Either may be missing (no internet, slow network).
@immutable
class PhotoStampPlace {
  const PhotoStampPlace({required this.at, this.address, this.map});

  /// The position the address and the map were made for.
  final PhotoGeo at;
  final String? address;

  /// PNG / JPEG bytes of the map around [at], no marker on it.
  final Uint8List? map;

  /// Photos this close share the address and the map.
  static const double reuseMeters = 30;

  bool covers(PhotoGeo geo) =>
      Geolocator.distanceBetween(
        at.latitude,
        at.longitude,
        geo.latitude,
        geo.longitude,
      ) <=
      reuseMeters;

  /// True when this has something [other] lacks.
  bool addsTo(PhotoStampPlace? other) =>
      (address != null && other?.address == null) ||
      (map != null && other?.map == null);

  PhotoStampPlace copyWith({String? address, Uint8List? map}) =>
      PhotoStampPlace(
        at: at,
        address: address ?? this.address,
        map: map ?? this.map,
      );
}

/// Reads the phone's position for the photo stamp. GPS only, so it works
/// offline. Any failure (service off, permission refused, no fix) is null:
/// a photo is never blocked by its location.
class PhotoLocationReader {
  PhotoLocationReader({
    AttendanceLocationFetcher? fetcher,
    Future<bool> Function()? ensurePermission,
    Future<List<Placemark>> Function(double lat, double lng)? lookUp,
    DateTime Function()? now,
  }) : _fetcher =
           fetcher ??
           AttendanceLocationFetcher(
             highAccuracyTimeout: const Duration(seconds: 6),
             mediumAccuracyTimeout: const Duration(seconds: 4),
           ),
       _ensurePermission = ensurePermission,
       _lookUp = lookUp,
       _now = now ?? DateTime.now;

  final AttendanceLocationFetcher _fetcher;
  final Future<bool> Function()? _ensurePermission;
  final Future<List<Placemark>> Function(double lat, double lng)? _lookUp;
  final DateTime Function() _now;

  /// How long one good reading serves the next photos.
  static const Duration maxAge = Duration(minutes: 2);
  static const double maxReuseAccuracyMeters = 100;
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
          (last.accuracy ?? double.infinity) <= maxReuseAccuracyMeters) {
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

/// True when a map picture has no map in it yet: tiles not loaded (offline)
/// leave one flat colour and the Google logo.
Future<bool> isBlankMapPicture(Uint8List bytes) => compute(_isBlank, bytes);

bool _isBlank(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return true;
  final counts = <int, int>{};
  var total = 0;
  for (var y = 0; y < image.height; y += 3) {
    for (var x = 0; x < image.width; x += 3) {
      final p = image.getPixel(x, y);
      final key =
          ((p.r.toInt() >> 3) << 10) |
          ((p.g.toInt() >> 3) << 5) |
          (p.b.toInt() >> 3);
      counts[key] = (counts[key] ?? 0) + 1;
      total++;
    }
  }
  if (total == 0) return true;
  final top = counts.values.toList()..sort((a, b) => b.compareTo(a));
  return top.take(2).fold<int>(0, (s, c) => s + c) / total > 0.8;
}
