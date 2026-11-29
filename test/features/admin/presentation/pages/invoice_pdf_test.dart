import 'dart:convert';

import 'package:delegate_app/features/admin/presentation/pages/super_admin_collections_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// TAS-375: printing 5.15 / pdf 3.13 / image 4.13 / archive 4.7 moved
/// together. The invoice export turns a PNG screenshot into a one-page PDF;
/// that path decodes the PNG through package:image (the call that broke with
/// image 4.11.0 + archive 4.0.9).
void main() {
  test('invoice PNG becomes a one-page A4 PDF with the image', () async {
    final canvas = img.Image(width: 120, height: 80);
    img.fill(canvas, color: img.ColorRgb8(103, 80, 164));
    final png = img.encodePng(canvas);

    final bytes = await buildInvoicePdf(png).save();
    final text = latin1.decode(bytes, allowInvalid: true);

    expect(text.startsWith('%PDF-'), isTrue);
    // One page, A4 (595.28 x 841.89 pt). Saving fails if the PNG cannot be
    // decoded, so reaching here also proves the image path works.
    expect(text, contains('/Count 1>>'));
    expect(text, matches(RegExp(r'/MediaBox\s*\[\s*0\s+0\s+595\.2')));
    expect(bytes.length, greaterThan(1000));
  });
}
