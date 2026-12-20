import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-804 ratchet (m3-catalog C-02, AGENTS.md "icon-only buttons always
/// have a tooltip"): an `IconButton` with no `tooltip:` has no name for
/// TalkBack and no hint on long press. The app still has some from before
/// the rule; this test only stops the number from growing. When you add the
/// tooltip, lower the baseline to the new count in the same change.
///
/// Same exclusions as no_new_raw_styles_test.dart: the playground and
/// generated files. The design-review skill's scan.py runs the same check
/// on one screen.
const _baseline = 47; // TAS-804, TAS-810

final _call = RegExp(r'(?<![A-Za-z0-9_])IconButton(?:\.(?!styleFrom\b)\w+)?\(');
final _tooltip = RegExp(r'\btooltip\s*:');

/// Removes `//` comments, keeping line breaks (strings are left alone).
String _stripLineComments(String source) => source
    .split('\n')
    .map((l) {
      final i = l.indexOf('//');
      if (i < 0) return l;
      // Keep URLs like 'https://…' inside strings.
      if (i > 0 && l[i - 1] == ':') return l;
      return l.substring(0, i);
    })
    .join('\n');

/// Lines of [source] where an IconButton call has no tooltip argument.
List<int> iconButtonsWithoutTooltip(String source) {
  final code = _stripLineComments(source);
  final hits = <int>[];
  for (final m in _call.allMatches(code)) {
    var depth = 0;
    var end = code.length;
    for (var k = m.end - 1; k < code.length; k++) {
      final c = code[k];
      if (c == '(') depth++;
      if (c == ')' && --depth == 0) {
        end = k;
        break;
      }
    }
    if (!_tooltip.hasMatch(code.substring(m.end, end))) {
      hits.add('\n'.allMatches(code.substring(0, m.start)).length + 1);
    }
  }
  return hits;
}

void main() {
  test('the guard finds an IconButton with no tooltip', () {
    expect(
      iconButtonsWithoutTooltip(
        'IconButton(\n  icon: const Icon(Icons.close),\n  onPressed: f,\n)',
      ),
      [1],
    );
    expect(
      iconButtonsWithoutTooltip(
        "IconButton.filled(tooltip: 'x', icon: Icon(Icons.a), onPressed: f)",
      ),
      isEmpty,
    );
    expect(
      iconButtonsWithoutTooltip(
        'IconButton(icon: Icon(Icons.a, size: g(1)), tooltip: t, onPressed: f)',
      ),
      isEmpty,
    );
    expect(
      iconButtonsWithoutTooltip(
        'style: IconButton.styleFrom(backgroundColor: c),',
      ),
      isEmpty,
    );
    expect(iconButtonsWithoutTooltip('// IconButton( in a comment'), isEmpty);
  });

  test('no new IconButton without a tooltip in lib/ (TAS-804)', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path.contains('lib/features/playground/') ||
          path.contains('/generated/') ||
          path.endsWith('.g.dart') ||
          path.endsWith('.freezed.dart')) {
        continue;
      }
      for (final line in iconButtonsWithoutTooltip(f.readAsStringSync())) {
        offenders.add('$path:$line');
      }
    }
    expect(
      offenders.length,
      lessThanOrEqualTo(_baseline),
      reason:
          'New IconButton without a tooltip (${offenders.length} > '
          '$_baseline). Add tooltip: (MaterialLocalizations '
          'closeButtonTooltip / clearButtonTooltip, or an AppLocalizations '
          'string).\n${offenders.join('\n')}',
    );
  });
}
