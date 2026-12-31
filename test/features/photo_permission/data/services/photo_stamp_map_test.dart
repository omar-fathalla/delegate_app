import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:delegate_app/features/photo_permission/data/services/photo_location_service.dart';
import 'package:delegate_app/features/photo_permission/data/services/photo_stamp_map.dart';
import 'package:delegate_app/features/photo_permission/data/services/photo_watermark.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_geo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// TAS-1149: the map on the photo stamp. Fake keys and positions only.
void main() {
  const geo = PhotoGeo(latitude: 30.04442, longitude: 31.235712, accuracy: 8);
  final bytes = Uint8List.fromList([1, 2, 3]);

  test('the pixel of a position matches the provider (measured marker)', () {
    final map = PhotoStampMap(
      bytes: bytes,
      latitude: 30.044,
      longitude: 31.236,
    );
    final p = map.pixelOf(
      const PhotoGeo(latitude: 30.0445, longitude: 31.2365),
    );
    expect(p.dx - PhotoStampMap.width / 2, closeTo(46.6, 0.5));
    expect(p.dy - PhotoStampMap.height / 2, closeTo(-54, 0.8));
  });

  test('a position off the picture is not shown on it', () {
    final map = PhotoStampMap(
      bytes: bytes,
      latitude: 30.0445,
      longitude: 31.2355,
    );
    expect(map.shows(geo), isTrue);
    expect(
      map.shows(const PhotoGeo(latitude: 30.0445, longitude: 31.2380)),
      isFalse,
    );
    expect(
      map.shows(const PhotoGeo(latitude: 30.0425, longitude: 31.2355)),
      isFalse,
    );
  });

  group('PhotoStampMapLoader', () {
    Map<String, Object> answer({double latitude = 30.0445}) => {
      'map': {
        'latitude': latitude,
        'longitude': 31.2355,
        'data': base64Encode(bytes),
      },
    };
    late List<Map<String, dynamic>> asked;
    late Map<String, String> disk;
    setUp(() {
      asked = [];
      disk = {};
    });
    PhotoStampMapLoader loader(
      Future<Object?> Function() server, {
      bool fresh = true,
    }) => PhotoStampMapLoader(
      call: (request) {
        asked.add(request);
        return server();
      },
      read: (key) async =>
          disk[key] == null ? null : StoredStampMap(disk[key]!, isFresh: fresh),
      write: (key, file) async => disk[key] = utf8.decode(file),
    );

    test('asks our server for the branch only, and keeps the map', () async {
      final l = loader(() async => answer());
      expect(l.mapAt(geo), isNull);
      await l.prepare('o1', 'b1');
      expect(l.mapAt(geo)?.bytes, bytes);
      expect(asked, [
        {'organizationId': 'o1', 'branchId': 'b1'},
      ]);
      await l.prepare('o1', 'b1');
      expect(asked, hasLength(1));

      // The next opening, without internet.
      final next = loader(() => Future.error(Exception('offline')));
      await next.prepare('o1', 'b1');
      expect(next.mapAt(geo)?.bytes, bytes);
      expect(asked, hasLength(1));
    });

    test('an old map is used at once and replaced when it can be', () async {
      await loader(() async => answer(latitude: 30.044)).prepare('o1', 'b1');
      final reply = Completer<Object?>();
      final l = loader(() => reply.future, fresh: false);
      await l.prepare('o1', 'b1');
      expect(l.mapAt(geo)?.latitude, 30.044);
      reply.complete(answer());
      await pumpEventQueue();
      expect(l.mapAt(geo)?.latitude, 30.0445);
    });

    test('offline: no map, and the next call tries again', () async {
      final l = loader(() => Future.error(Exception('offline')));
      await l.prepare('o1', 'b1');
      await l.prepare('o1', 'b1');
      expect(l.mapAt(geo), isNull);
      expect(asked, hasLength(2));
    });

    test('a branch without a map is asked for once', () async {
      final l = loader(() async => {'map': null});
      await l.prepare('o1', 'b1');
      await l.prepare('o1', 'b1');
      expect(l.mapAt(geo), isNull);
      expect(asked, hasLength(1));
      expect(disk, isEmpty);
    });

    test('two calls for one branch share one request', () async {
      final reply = Completer<Object?>();
      final l = loader(() => reply.future);
      final both = Future.wait([l.prepare('o1', 'b1'), l.prepare('o1', 'b1')]);
      await pumpEventQueue();
      reply.complete(answer());
      await both;
      expect(asked, hasLength(1));
    });

    test('a damaged file on the phone is loaded again', () async {
      disk['o1_b1'] = '{';
      final l = loader(() async => answer());
      await l.prepare('o1', 'b1');
      expect(l.mapAt(geo)?.bytes, bytes);
    });

    test('the closest branch map is used', () async {
      var latitude = 30.0435;
      final l = loader(() async => answer(latitude: latitude));
      await l.prepare('o1', 'far');
      latitude = 30.0445;
      await l.prepare('o1', 'near');
      expect(l.mapAt(geo)?.latitude, 30.0445);
    });
  });

  test('a place only gains what it lacks', () {
    final map = PhotoStampMap(bytes: bytes, latitude: 30, longitude: 31);
    const address = PhotoStampPlace(at: geo, address: 'a');
    final both = address.filledFrom(
      PhotoStampPlace(at: geo, address: 'b', map: map),
    );
    expect(both.address, 'a');
    expect(both.map, same(map));
    expect(both.filledFrom(address), same(both));
  });

  group('the stamp', () {
    final white = img.fill(
      img.Image(width: 1000, height: 1200),
      color: img.ColorRgb8(255, 255, 255),
    );
    final green = img.fill(
      img.Image(width: PhotoStampMap.width, height: PhotoStampMap.height),
      color: img.ColorRgb8(0, 160, 0),
    );

    Future<img.Image> stamp(Uint8List? mapBytes, {PhotoGeo at = geo}) async =>
        img.decodeJpg(
          await PhotoWatermark.stampBytes(
            img.encodeJpg(white),
            branchName: 'فرع تجريبي',
            capturedAt: DateTime(2026, 12, 31, 21),
            geo: at,
            place: PhotoStampPlace(
              at: at,
              address: 'شارع تجريبي',
              map: mapBytes == null
                  ? null
                  : PhotoStampMap(
                      bytes: mapBytes,
                      latitude: 30.0445,
                      longitude: 31.2355,
                    ),
            ),
          ),
        )!;

    int count(img.Image i, bool Function(img.Pixel) test) =>
        i.where(test).length;
    bool isGreen(img.Pixel p) => p.g > 120 && p.r < 70 && p.b < 70;
    bool isRed(img.Pixel p) => p.r > 190 && p.g < 110 && p.b < 110;

    testWidgets('has the map, the pin and the credit band', (t) async {
      await t.runAsync(() async {
        final out = await stamp(img.encodePng(green));
        expect(count(out, isGreen), greaterThan(30000));
        expect(count(out, isRed), greaterThan(300));
        // The credit band at the bottom of the map is light.
        expect(
          out.getPixel(270, 1200 - 22 - 6).luminanceNormalized,
          greaterThan(0.6),
        );
      });
    });

    testWidgets('a damaged map leaves the pin alone', (t) async {
      await t.runAsync(() async {
        final out = await stamp(bytes);
        expect(count(out, isGreen), 0);
        expect(count(out, isRed), greaterThan(300));
      });
    });

    testWidgets('a mock position gets no map', (t) async {
      await t.runAsync(() async {
        final out = await stamp(
          img.encodePng(green),
          at: const PhotoGeo(
            latitude: 30.0444,
            longitude: 31.2357,
            isMocked: true,
          ),
        );
        expect(count(out, isGreen), 0);
      });
    });
  });
}
