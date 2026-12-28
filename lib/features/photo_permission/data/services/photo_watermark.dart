import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:delegate_app/core/design/bidi.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/photo_geo.dart';
import 'photo_location_service.dart';

/// TAS-302: burns the branch name and the capture date/time into a field
/// photo. TAS-1149: with the position (coordinates, altitude, accuracy), and
/// the address and a small map when the phone was online.
///
/// The stamp is part of the JPEG pixels, so every place that shows, downloads
/// or shares the uploaded file carries it, with no change on the viewer side.
///
/// Arabic text is laid out by Flutter's [TextPainter] (the `image` package
/// fonts are bitmap Latin only); decoding, compositing and JPEG encoding run
/// in a background isolate through the `image` package.
class PhotoWatermark {
  PhotoWatermark._();

  /// JPEG quality of the stamped file. The picker already compressed the
  /// photo (quality 50, max 1080px), so this keeps the size close to it.
  static const int jpegQuality = 80;

  /// `24/11/2026  3:05 م` for a Cairo wall-clock [time].
  static String formatStamp(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    final hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final period = time.hour < 12 ? 'ص' : 'م';
    return '${two(time.day)}/${two(time.month)}/${time.year}  '
        '$hour12:${two(time.minute)} $period';
  }

  /// Stamps [source] and writes the result next to it as `<name>_stamped.jpg`.
  static Future<File> stampFile(
    File source, {
    required String branchName,
    required DateTime capturedAt,
    PhotoGeo? geo,
    PhotoStampPlace? place,
  }) async {
    final bytes = await source.readAsBytes();
    final stamped = await stampBytes(
      bytes,
      branchName: branchName,
      capturedAt: capturedAt,
      geo: geo,
      place: place,
    );
    final path = source.path;
    final dot = path.lastIndexOf('.');
    final base = dot > path.lastIndexOf(Platform.pathSeparator)
        ? path.substring(0, dot)
        : path;
    final out = File(
      '${base}_stamped_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await out.writeAsBytes(stamped, flush: true);
    return out;
  }

  /// Returns JPEG bytes of [source] with the stamp drawn on it.
  ///
  /// [capturedAt] is shown as is (pass Cairo wall-clock time).
  static Future<Uint8List> stampBytes(
    Uint8List source, {
    required String branchName,
    required DateTime capturedAt,
    PhotoGeo? geo,
    PhotoStampPlace? place,
  }) async {
    final photo = await compute(_decodeUpright, source);
    final strip = await _renderStrip(
      width: photo.width,
      branchName: branchName.trim(),
      capturedAt: capturedAt,
      geo: geo,
      place: place,
    );
    return compute(_composeAndEncode, _ComposeJob(photo, strip, jpegQuality));
  }

  /// `Lat 30.044420° Long 31.235712°` (six decimals, about 10 cm).
  static String formatCoordinates(PhotoGeo geo) =>
      'Lat ${geo.latitude.toStringAsFixed(6)}°  '
      'Long ${geo.longitude.toStringAsFixed(6)}°';

  static const _weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// The lines under the branch name, in order. Address and map need the
  /// internet; everything else comes from the phone.
  static List<String> detailLines({
    required DateTime capturedAt,
    PhotoGeo? geo,
    String? address,
  }) => [
    if (geo != null && !geo.isMocked && (address ?? '').trim().isNotEmpty)
      address!.trim(),
    if (geo == null)
      'الموقع غير متاح'
    else ...[
      Bidi.ltr(formatCoordinates(geo)),
      if (geo.altitude != null || geo.accuracy != null)
        [
          if (geo.altitude != null)
            'الارتفاع ${Bidi.ltr('${geo.altitude!.round()}')} م',
          if (geo.accuracy != null)
            'الدقة ${Bidi.ltr('±${geo.accuracy!.ceil()}')} م',
        ].join('  •  '),
      if (geo.isMocked) 'الموقع غير موثوق (موقع وهمي)',
    ],
    '${_weekdays[capturedAt.weekday - 1]}  ${formatStamp(capturedAt)}',
  ];

  /// The stamp as a picture as wide as the photo: a rounded map square on
  /// the left (a pin when there is no map) and a dark rounded panel with the
  /// text beside it. With no position at all, the panel takes the width.
  static Future<img.Image> _renderStrip({
    required int width,
    required String branchName,
    required DateTime capturedAt,
    PhotoGeo? geo,
    PhotoStampPlace? place,
  }) async {
    final base = (width * 0.032).clamp(11.0, 60.0);
    final margin = base * 0.7;
    final padding = base * 0.7;
    final radius = Radius.circular(base * 0.5);
    final minSquare = geo == null ? 0.0 : width * 0.24;
    final panelLeft = geo == null ? margin : margin + minSquare + margin * 0.6;
    final maxTextWidth = width - margin - panelLeft - padding * 2;

    TextPainter painter(String text, FontWeight weight, double size) {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: Colors.white,
            fontFamily: 'Cairo', // bundled app font: same look on every phone
            fontSize: size,
            fontWeight: weight,
            height: 1.35,
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.right,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: maxTextWidth);
    }

    final lines = <TextPainter>[
      if (branchName.isNotEmpty)
        painter(branchName, FontWeight.w700, base * 1.15),
      for (final line in detailLines(
        capturedAt: capturedAt,
        geo: geo,
        address: place?.address,
      ))
        painter(line, FontWeight.w500, base * 0.85),
    ];
    final textHeight = lines.fold<double>(0, (h, p) => h + p.height);
    final panelHeight = math.max(textHeight + padding * 2, minSquare);
    final height = (panelHeight + margin).ceil();

    final mapBytes = geo == null || geo.isMocked ? null : place?.map;
    final map = mapBytes == null ? null : await _decodeMap(mapBytes);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final panel = Paint()..color = Colors.black.withValues(alpha: 0.6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(panelLeft, 0, width - margin, panelHeight),
        radius,
      ),
      panel,
    );
    if (geo != null) {
      final square = Rect.fromLTWH(
        margin,
        panelHeight - minSquare,
        minSquare,
        minSquare,
      );
      final shape = RRect.fromRectAndRadius(square, radius);
      canvas.save();
      canvas.clipRRect(shape);
      if (map != null) {
        final side = math.min(map.width, map.height).toDouble();
        canvas.drawImageRect(
          map,
          Rect.fromCenter(
            center: Offset(map.width / 2, map.height / 2),
            width: side,
            height: side,
          ),
          square,
          Paint()..filterQuality = FilterQuality.high,
        );
      } else {
        canvas.drawRect(square, panel);
      }
      canvas.restore();
      _drawPin(canvas, square.center, minSquare * 0.3);
    }
    var y = (panelHeight - textHeight) / 2;
    for (final line in lines) {
      line.paint(canvas, Offset(width - margin - padding - line.width, y));
      y += line.height;
      line.dispose();
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    map?.dispose();
    try {
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      if (data == null) {
        throw StateError('watermark strip could not be rasterised');
      }
      return img.Image.fromBytes(
        width: width,
        height: height,
        bytes: data.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
    } finally {
      image.dispose();
    }
  }

  /// A map that cannot be read costs the map, never the stamp.
  static Future<ui.Image?> _decodeMap(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  /// A red map pin whose tip is on [tip].
  static void _drawPin(Canvas canvas, Offset tip, double height) {
    final r = height * 0.34;
    final head = tip.translate(0, -(height - r));
    final body = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(head.dx - r * 0.86, head.dy + r * 0.5)
      ..arcToPoint(
        Offset(head.dx + r * 0.86, head.dy + r * 0.5),
        radius: Radius.circular(r),
        largeArc: true,
      )
      ..close();
    canvas.drawPath(body, Paint()..color = Colors.red);
    canvas.drawCircle(head, r * 0.4, Paint()..color = Colors.white);
  }
}

/// Decodes the photo and applies its EXIF orientation, so the strip lands on
/// the bottom of the picture as the user sees it.
img.Image _decodeUpright(Uint8List bytes) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    decoded = null; // some format sniffers throw on truncated input
  }
  if (decoded == null) {
    throw const FormatException('unsupported photo format');
  }
  return img.bakeOrientation(decoded);
}

class _ComposeJob {
  final img.Image photo;
  final img.Image strip;
  final int quality;
  const _ComposeJob(this.photo, this.strip, this.quality);
}

Uint8List _composeAndEncode(_ComposeJob job) {
  final photo = job.photo.numChannels == 3
      ? job.photo
      : job.photo.convert(numChannels: 3);
  img.compositeImage(
    photo,
    job.strip,
    dstX: 0,
    dstY: photo.height - job.strip.height,
  );
  return img.encodeJpg(photo, quality: job.quality);
}
