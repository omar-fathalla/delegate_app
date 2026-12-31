import 'dart:async';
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

  group('PhotoStampMapLoader', () {
    late List<(String, String)> asked;
    PhotoStampMapLoader loader({
      String apiKey = 'fakekey',
      Uint8List? cached,
      Future<Uint8List> Function()? answer,
    }) {
      asked = [];
      return PhotoStampMapLoader(
        apiKey: apiKey,
        readCache: (_) async => cached,
        download: (url, key) {
          asked.add((url, key));
          return answer?.call() ?? Future.value(bytes);
        },
      );
    }

    test(
      'asks for the rounded position; the name on disk has no key',
      () async {
        final map = await loader().load(geo);
        expect(map?.latitude, 30.0445);
        expect(map?.longitude, 31.2355);
        final (url, key) = asked.single;
        final query = Uri.parse(url).queryParameters;
        expect(query['center'], 'lonlat:31.2355,30.0445');
        expect(query['apiKey'], 'fakekey');
        expect(key, 'z16_30.0445_31.2355');
      },
    );

    test('a map on the phone needs neither the internet nor a key', () async {
      final map = await loader(apiKey: '', cached: bytes).load(geo);
      expect(map?.bytes, bytes);
      expect(asked, isEmpty);
    });

    test('a build without a key asks nobody', () async {
      expect(await loader(apiKey: '').load(geo), isNull);
      expect(asked, isEmpty);
    });

    test('offline: no map, and the next call tries again', () async {
      final l = loader(answer: () => Future.error(Exception('offline')));
      expect(await l.load(geo), isNull);
      expect(await l.load(geo), isNull);
      expect(asked, hasLength(2));
    });

    test('two calls for one place share one request', () async {
      final answer = Completer<Uint8List>();
      final l = loader(answer: () => answer.future);
      final both = Future.wait([l.load(geo), l.load(geo)]);
      await pumpEventQueue();
      answer.complete(bytes);
      expect((await both).map((m) => m?.bytes), [bytes, bytes]);
      expect(asked, hasLength(1));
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
