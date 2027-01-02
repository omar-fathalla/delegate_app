import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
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

  /// Whether [geo] is on the picture, with room around it for the pin.
  bool shows(PhotoGeo geo) {
    final p = pixelOf(geo);
    return p.dx >= _edge &&
        p.dx <= width - _edge &&
        p.dy >= 2 * _edge &&
        p.dy <= height - creditRows - _edge;
  }

  static const double _edge = 16;
}

/// The maps of the branches a photo may be taken at (TAS-1187). Our server
/// makes one picture per branch; the phone keeps it, so the stamp has its map
/// at once and without internet. The phone's own position is sent to nobody.
///
/// A branch has no map when it was never loaded (offline), has no position,
/// or the photo was taken off its picture: the stamp then shows the pin alone.
class PhotoStampMapLoader {
  PhotoStampMapLoader({
    Future<Object?> Function(Map<String, dynamic> request)? call,
    Future<StoredStampMap?> Function(String key)? read,
    Future<void> Function(String key, Uint8List file)? write,
  }) : _call = call ?? _callServer,
       _read = read ?? _readDisk,
       _write = write ?? _writeDisk;

  final Future<Object?> Function(Map<String, dynamic> request) _call;
  final Future<StoredStampMap?> Function(String key) _read;
  final Future<void> Function(String key, Uint8List file) _write;

  /// The first request for a branch may take the server about 35 s. Nothing
  /// waits for it: the photo is stamped again when the map arrives.
  static const Duration timeout = Duration(seconds: 65);

  /// A stored map is used at once at any age, and asked for again after this
  /// long, in case the branch moved.
  static const Duration refreshAfter = Duration(days: 7);

  static final CacheManager _disk = CacheManager(
    Config(
      'tashil_branch_stamp_maps',
      stalePeriod: const Duration(days: 180),
      maxNrOfCacheObjects: 200,
    ),
  );

  final Map<String, PhotoStampMap> _maps = {};
  final Set<String> _done = {};
  final Map<String, Future<void>> _running = {};

  /// Makes the branch's map ready for [mapAt]. A failed request is tried
  /// again by the next call.
  Future<void> prepare(String organizationId, String branchId) {
    final key = '${organizationId}_$branchId';
    if (organizationId.isEmpty || branchId.isEmpty || _done.contains(key)) {
      return Future.value();
    }
    // A block body: returning the removed future would make it wait for itself.
    return _running[key] ??= _prepare(key, organizationId, branchId)
        .whenComplete(() {
          _running.remove(key);
        });
  }

  Future<void> _prepare(String key, String org, String branch) async {
    try {
      final stored = await _read(key);
      final map = stored == null ? null : _parse(jsonDecode(stored.text));
      if (map != null) {
        _maps[key] = map;
        if (stored!.isFresh) {
          _done.add(key);
          return;
        }
      }
    } catch (e) {
      debugPrint('TAS-1187: unreadable stored map: ${e.runtimeType}');
    }
    final refresh = _refresh(key, org, branch);
    // An old map is good enough to go on with.
    if (_maps.containsKey(key)) {
      unawaited(refresh);
    } else {
      await refresh;
    }
  }

  Future<void> _refresh(String key, String org, String branch) async {
    try {
      final answer = await _call({
        'organizationId': org,
        'branchId': branch,
      }).timeout(timeout);
      if (answer is! Map || !answer.containsKey('map')) return;
      _done.add(key);
      final map = _parse(answer['map']);
      if (map == null) return;
      _maps[key] = map;
      await _write(key, utf8.encode(jsonEncode(answer['map'])));
    } catch (e) {
      debugPrint('TAS-1187: no map for the branch: ${e.runtimeType}');
    }
  }

  static PhotoStampMap? _parse(Object? v) {
    if (v is! Map) return null;
    final lat = v['latitude'], lng = v['longitude'], data = v['data'];
    if (lat is! num || lng is! num || data is! String) return null;
    return PhotoStampMap(
      bytes: base64Decode(data),
      latitude: lat.toDouble(),
      longitude: lng.toDouble(),
    );
  }

  /// The ready map that shows [geo], the one centred closest to it.
  PhotoStampMap? mapAt(PhotoGeo geo) {
    const centre = Offset(PhotoStampMap.width / 2, PhotoStampMap.height / 2);
    PhotoStampMap? best;
    var bestDistance = double.infinity;
    for (final map in _maps.values) {
      if (!map.shows(geo)) continue;
      final d = (map.pixelOf(geo) - centre).distance;
      if (d < bestDistance) {
        best = map;
        bestDistance = d;
      }
    }
    return best;
  }

  static Future<Object?> _callServer(Map<String, dynamic> request) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable(
          CloudCallableNames.getBranchStampMap,
          options: HttpsCallableOptions(timeout: timeout),
        )
        .call<Object?>(request);
    return result.data;
  }

  static Future<StoredStampMap?> _readDisk(String key) async {
    final info = await _disk.getFileFromCache(key);
    if (info == null || !await info.file.exists()) return null;
    return StoredStampMap(
      await info.file.readAsString(),
      isFresh: info.validTill.isAfter(DateTime.now()),
    );
  }

  static Future<void> _writeDisk(String key, Uint8List file) => _disk.putFile(
    key,
    file,
    key: key,
    maxAge: refreshAfter,
    fileExtension: 'json',
  );
}

/// A map as kept on the phone.
@immutable
class StoredStampMap {
  const StoredStampMap(this.text, {required this.isFresh});
  final String text;
  final bool isFresh;
}
