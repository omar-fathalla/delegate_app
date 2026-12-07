import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// TAS-593 (user decision 30 Nov 2026): every snackbar in the app goes
// through showTashilSnackBar / showTashilSnackBarOn (or AppSnackBar, which
// calls it), so all of them stay until closed and have a × button. Only the
// helper itself may build a SnackBar or call showSnackBar.
const _helper = 'lib/core/design/widgets/snackbars.dart';

final _direct = RegExp(
  r'\.showSnackBar\(|(?<![A-Za-z0-9_])SnackBar\(|(?<![A-Za-z0-9_])SnackBarAction\(',
);

/// Lines of [source] that build a snackbar directly (line comments ignored).
List<int> directSnackBarLines(String source) {
  final hits = <int>[];
  final lines = source.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final code = lines[i].split('//').first;
    if (_direct.hasMatch(code)) hits.add(i + 1);
  }
  return hits;
}

void main() {
  test('the guard catches a direct snackbar', () {
    expect(
      directSnackBarLines(
        "ScaffoldMessenger.of(context).showSnackBar(\n"
        "  const SnackBar(content: Text('x')),\n"
        ");",
      ),
      [1, 2],
    );
    expect(directSnackBarLines("showTashilSnackBar(context, 'x');"), isEmpty);
    expect(directSnackBarLines('_showSnackBar(message);'), isEmpty);
    expect(directSnackBarLines('// SnackBar( in a comment'), isEmpty);
  });

  test('no SnackBar or showSnackBar outside the helper (TAS-593)', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path == _helper) continue;
      for (final line in directSnackBarLines(f.readAsStringSync())) {
        offenders.add('$path:$line');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Use showTashilSnackBar(context, message) or '
          'showTashilSnackBarOn(messenger, message) from $_helper, '
          'so the message stays until closed and has a × button.',
    );
  });
}
