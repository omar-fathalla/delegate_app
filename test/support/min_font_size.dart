import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-602 review: HR web text never goes below [min] (TAS-141/163).
/// Checks every laid-out paragraph except icon glyphs; returns the texts
/// that are smaller, so a failure names them.
List<String> textsBelow(WidgetTester t, {double min = 12}) {
  final small = <String>[];
  for (final rich in t.widgetList<RichText>(find.byType(RichText))) {
    final span = rich.text;
    final style = span.style;
    final family = style?.fontFamily ?? '';
    if (family.contains('MaterialIcons') ||
        family.contains('Material Symbols')) {
      continue;
    }
    final text = span.toPlainText().trim();
    if (text.isEmpty) continue;
    final size = style?.fontSize ?? 14;
    if (size < min) small.add('$text ($size)');
  }
  return small;
}
