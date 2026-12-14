import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Height of the HR web header row at text scale 1.0.
const double kHrHeaderBaseHeight = 64;

/// TAS-949: one height for the HR web page header, the top bar and the
/// sidebar header, so their bottom borders stay on one line. It is 64 at
/// the normal text size and grows by what the two text lines inside (a
/// small line over a title) grow with the text scale (200% browser font),
/// instead of a fixed 64 that they overflow. Each line is scaled from its
/// own font size, so a non-linear scaler (Android) is handled too. The text
/// scale is never clamped (text must be able to grow to 200%).
double hrHeaderHeight(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  final text = Theme.of(context).textTheme;
  double grow(TextStyle? style, double fallbackSize) {
    final size = style?.fontSize ?? fallbackSize;
    final lineHeight = style?.height ?? 1.5;
    return (scaler.scale(size) - size) * lineHeight;
  }

  final extra = grow(text.bodySmall, 12) + grow(text.titleLarge, 22);
  return math.max(kHrHeaderBaseHeight, kHrHeaderBaseHeight + extra);
}
