import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Height of the HR web header row at text scale 1.0.
const double kHrHeaderBaseHeight = 64;

/// Room the two text lines (a small line over a title) take at scale 1.0.
const double _kHrHeaderTwoLines = 48;

/// TAS-949: one height for the HR web page header, the top bar and the
/// sidebar header, so their bottom borders stay on one line. It is 64 at
/// the normal text size and grows with the text scale (200% browser font),
/// instead of a fixed 64 that the two text lines overflow. The text scale is
/// never clamped (text must be able to grow to 200%).
double hrHeaderHeight(BuildContext context) {
  final scaled = MediaQuery.textScalerOf(context).scale(_kHrHeaderTwoLines);
  return math.max(
    kHrHeaderBaseHeight,
    kHrHeaderBaseHeight - _kHrHeaderTwoLines + scaled,
  );
}
