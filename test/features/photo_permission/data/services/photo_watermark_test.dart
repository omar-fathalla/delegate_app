import 'dart:io';
import 'dart:typed_data';

import 'package:delegate_app/features/photo_permission/data/services/photo_watermark.dart';
import 'package:delegate_app/features/photo_permission/data/services/photo_location_service.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_geo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// TAS-302: field photos carry the branch and capture time in their pixels.
void main() {
  group('PhotoWatermark.formatStamp', () {
    test('morning time uses ص and pads day, month and minutes', () {
      expect(
        PhotoWatermark.formatStamp(DateTime(2026, 3, 5, 9, 7)),
        '05/03/2026  9:07 ص',
      );
    });

    test('afternoon time is 12-hour with م', () {
      expect(
        PhotoWatermark.formatStamp(DateTime(2026, 11, 24, 15, 30)),
        '24/11/2026  3:30 م',
      );
    });

    test('midnight and noon show 12', () {
      expect(
        PhotoWatermark.formatStamp(DateTime(2026, 1, 1, 0, 0)),
        '01/01/2026  12:00 ص',
      );
      expect(
        PhotoWatermark.formatStamp(DateTime(2026, 1, 1, 12, 0)),
        '01/01/2026  12:00 م',
      );
    });
  });

  // TAS-1149
  group('PhotoWatermark.detailLines', () {
    final at = DateTime(2026, 11, 30, 16, 27);
    const geo = PhotoGeo(
      latitude: 30.0444196,
      longitude: 31.2357116,
      altitude: 22.6,
      accuracy: 7.2,
    );
    String plain(String s) => s.replaceAll(RegExp('[\u2066\u2069]'), '');
    List<String> lines({PhotoGeo? geo, String? address}) => [
      for (final l in PhotoWatermark.detailLines(
        capturedAt: at,
        geo: geo,
        address: address,
      ))
        plain(l),
    ];

    test('online: address, coordinates, altitude and accuracy, time', () {
      expect(lines(geo: geo, address: 'شارع تجريبي، القاهرة'), [
        'شارع تجريبي، القاهرة',
        'Lat 30.044420°  Long 31.235712°',
        'الارتفاع 23 م  •  الدقة ±8 م',
        'الاثنين  30/11/2026  4:27 م',
      ]);
    });

    test('offline: the same without the address', () {
      expect(lines(geo: geo), hasLength(3));
      expect(lines(geo: geo).first, startsWith('Lat 30.044420°'));
    });

    test('no position says so', () {
      expect(lines(), ['الموقع غير متاح', 'الاثنين  30/11/2026  4:27 م']);
    });

    test('a mocked position is marked and gets no address', () {
      final out = lines(
        geo: const PhotoGeo(latitude: 1, longitude: 2, isMocked: true),
        address: 'x',
      );
      expect(out, contains('الموقع غير موثوق (موقع وهمي)'));
      expect(out, isNot(contains('x')));
    });
  });

  group('PhotoWatermark.stampBytes', () {
    /// A plain white JPEG, so any dark pixel comes from the stamp.
    List<int> whiteJpeg(int width, int height, {int? exifOrientation}) {
      final image = img.Image(width: width, height: height);
      img.fill(image, color: img.ColorRgb8(255, 255, 255));
      if (exifOrientation != null) {
        image.exif.imageIfd.orientation = exifOrientation;
      }
      return img.encodeJpg(image, quality: 95);
    }

    double meanLuma(img.Image image, int y0, int y1) {
      var sum = 0.0;
      var n = 0;
      for (var y = y0; y < y1; y++) {
        for (var x = 0; x < image.width; x++) {
          sum += image.getPixel(x, y).luminanceNormalized;
          n++;
        }
      }
      return sum / n;
    }

    testWidgets('keeps the size and darkens only the bottom strip', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final source = whiteJpeg(600, 800);
        final out = await PhotoWatermark.stampBytes(
          Uint8List.fromList(source),
          branchName: 'فرع مدينة نصر',
          capturedAt: DateTime(2026, 11, 24, 15, 30),
        );
        final decoded = img.decodeJpg(out)!;
        expect(decoded.width, 600);
        expect(decoded.height, 800);
        // Top of the photo is untouched, bottom strip is dark.
        expect(meanLuma(decoded, 0, 100), greaterThan(0.95));
        expect(meanLuma(decoded, 760, 775), lessThan(0.6));
      });
    });

    testWidgets('applies EXIF rotation before stamping', (tester) async {
      await tester.runAsync(() async {
        // Stored landscape 800x600 with "rotate 90" → seen as portrait 600x800.
        final source = whiteJpeg(800, 600, exifOrientation: 6);
        final out = await PhotoWatermark.stampBytes(
          Uint8List.fromList(source),
          branchName: 'فرع',
          capturedAt: DateTime(2026, 11, 24, 9),
        );
        final decoded = img.decodeJpg(out)!;
        expect(decoded.width, 600);
        expect(decoded.height, 800);
        expect(meanLuma(decoded, 760, 775), lessThan(0.6));
        expect(meanLuma(decoded, 0, 100), greaterThan(0.95));
      });
    });

    testWidgets('works with an empty branch name (date only)', (tester) async {
      await tester.runAsync(() async {
        final out = await PhotoWatermark.stampBytes(
          Uint8List.fromList(whiteJpeg(400, 300)),
          branchName: '  ',
          capturedAt: DateTime(2026, 11, 24, 9),
        );
        final decoded = img.decodeJpg(out)!;
        expect(meanLuma(decoded, 275, 285), lessThan(0.6));
      });
    });

    // TAS-1149: the map square is on the left, beside the text panel.
    testWidgets('draws the map picture, and stamps without a broken one', (
      tester,
    ) async {
      await tester.runAsync(() async {
        const geo = PhotoGeo(latitude: 30, longitude: 31);
        final green = img.Image(width: 120, height: 120);
        img.fill(green, color: img.ColorRgb8(0, 200, 0));
        Future<img.Image> stamp(Uint8List map) async => img.decodeJpg(
          await PhotoWatermark.stampBytes(
            Uint8List.fromList(whiteJpeg(600, 800)),
            branchName: 'فرع',
            capturedAt: DateTime(2026, 11, 24, 9),
            geo: geo,
            place: PhotoStampPlace(at: geo, map: map),
          ),
        )!;
        final withMap = await stamp(img.encodePng(green));
        final p = withMap.getPixel(40, 760);
        expect(p.g, greaterThan(150));
        expect(p.r, lessThan(60));
        final broken = await stamp(Uint8List.fromList([1, 2, 3]));
        expect(broken.getPixel(40, 760).luminanceNormalized, lessThan(0.6));
      });
    });

    test('rejects bytes that are not an image', () async {
      expect(
        () => PhotoWatermark.stampBytes(
          Uint8List.fromList([1, 2, 3]),
          branchName: 'x',
          capturedAt: DateTime(2026),
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  testWidgets('stampFile writes a new jpg next to the source', (tester) async {
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('tas302_');
      addTearDown(() => dir.delete(recursive: true));
      final white = img.Image(width: 200, height: 200);
      img.fill(white, color: img.ColorRgb8(255, 255, 255));
      final src = File('${dir.path}/shot.jpg')
        ..writeAsBytesSync(img.encodeJpg(white));
      final out = await PhotoWatermark.stampFile(
        src,
        branchName: 'فرع',
        capturedAt: DateTime(2026, 11, 24, 9),
      );
      expect(out.path, isNot(src.path));
      expect(out.path, startsWith('${dir.path}/shot_stamped_'));
      expect(out.existsSync(), isTrue);
      expect(src.readAsBytesSync(), img.encodeJpg(white)); // original untouched
    });
  });
}
