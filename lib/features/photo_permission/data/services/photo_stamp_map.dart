import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../domain/entities/photo_geo.dart';

/// TAS-1149: the picture of the streets around a photo, drawn on its stamp.
///
/// Geoapify (OpenStreetMap data) allows its map pictures to be stored and
/// shared with [attribution] on them; Google does not (Maps Platform terms
/// 3.2.3), so a Google map must never be put here.
@immutable
class PhotoStampMap {
  const PhotoStampMap({
    required this.bytes,
    required this.latitude,
    required this.longitude,
  });

  /// The encoded picture, [width] x [height], centred on the position below.
  final Uint8List bytes;
  final double latitude;
  final double longitude;

  static const int width = 480;
  static const int height = 500;
  static const int zoom = 16;

  /// The bottom rows hold the provider's own credit line; the stamp leaves
  /// them out and writes [attribution] itself.
  static const int creditRows = 24;
  static const String attribution =
      'Powered by Geoapify\n© OpenStreetMap contributors';

  /// Geoapify's zoom levels use 512 px tiles (measured with a marker).
  static const double _worldPixels = 512.0 * (1 << zoom);

  static Offset _world(double latitude, double longitude) {
    final lat = latitude * math.pi / 180;
    return Offset(
      (longitude + 180) / 360 * _worldPixels,
      (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) /
          2 *
          _worldPixels,
    );
  }

  /// Where [geo] is on the picture, in its pixels.
  Offset pixelOf(PhotoGeo geo) =>
      _world(geo.latitude, geo.longitude) -
      _world(latitude, longitude) +
      const Offset(width / 2, height / 2);
}

/// Loads [PhotoStampMap]s and keeps them on the phone, so a branch visited
/// before has its map at once and without internet.
///
/// Null whenever there is no map (no key in this build, offline, a slow or
/// refused request): the stamp then shows the red pin alone.
class PhotoStampMapLoader {
  PhotoStampMapLoader({
    this.apiKey = const String.fromEnvironment('GEOAPIFY_KEY'),
    Future<Uint8List?> Function(String key)? readCache,
    Future<Uint8List> Function(String url, String key)? download,
  }) : _readCache = readCache ?? _cached,
       _download = download ?? _fetch;

  final String apiKey;
  final Future<Uint8List?> Function(String key) _readCache;
  final Future<Uint8List> Function(String url, String key) _download;

  /// A first request for a new place can take about 30 s. Nothing waits for
  /// it: the photo is stamped again when the map arrives.
  static const Duration timeout = Duration(seconds: 45);

  /// Maps are centred on a grid of about 50 m, so photos of one branch share
  /// one, and the exact position is not sent to the provider.
  static const int _gridPerDegree = 2000;

  static final CacheManager _disk = CacheManager(
    Config(
      'tashil_photo_stamp_maps',
      stalePeriod: const Duration(days: 180),
      maxNrOfCacheObjects: 200,
    ),
  );

  final Map<String, Future<PhotoStampMap?>> _running = {};

  Future<PhotoStampMap?> load(PhotoGeo geo) {
    final lat = (geo.latitude * _gridPerDegree).round() / _gridPerDegree;
    final lng = (geo.longitude * _gridPerDegree).round() / _gridPerDegree;
    final key =
        'z${PhotoStampMap.zoom}_${lat.toStringAsFixed(4)}'
        '_${lng.toStringAsFixed(4)}';
    // A block body: returning the removed future would make it wait for itself.
    return _running[key] ??= _load(key, lat, lng).whenComplete(() {
      _running.remove(key);
    });
  }

  Future<PhotoStampMap?> _load(String key, double lat, double lng) async {
    try {
      var bytes = await _readCache(key);
      if (bytes == null) {
        if (apiKey.isEmpty) return null;
        final url = Uri.https('maps.geoapify.com', '/v1/staticmap', {
          'style': 'osm-carto',
          'width': '${PhotoStampMap.width}',
          'height': '${PhotoStampMap.height}',
          'center': 'lonlat:$lng,$lat',
          'zoom': '${PhotoStampMap.zoom}',
          'lang': 'ar',
          'format': 'png',
          'apiKey': apiKey,
        });
        bytes = await _download('$url', key).timeout(timeout);
      }
      return PhotoStampMap(bytes: bytes, latitude: lat, longitude: lng);
    } catch (e) {
      // The type only: the error text holds the address with the key.
      debugPrint('TAS-1149: no map for the photo: ${e.runtimeType}');
      return null;
    }
  }

  static Future<Uint8List?> _cached(String key) async {
    final File? file = (await _disk.getFileFromCache(key))?.file;
    return file != null && await file.exists() ? file.readAsBytes() : null;
  }

  static Future<Uint8List> _fetch(String url, String key) async =>
      (await _disk.downloadFile(url, key: key)).file.readAsBytes();
}
