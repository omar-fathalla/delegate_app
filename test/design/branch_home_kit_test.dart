import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-958: the branch home (attendance by branch) and the marketing shell
/// take every colour from the colour scheme / TashilSemanticColors and every
/// text size from textTheme: no `Colors.*` (except transparent), no hex
/// colours, no hand-written `fontSize:`. The enlarged staff photo stays dark
/// through the app's dark theme (TAS-810 pattern), not black / white.
void main() {
  const files = [
    'lib/features/marketing/presentation/pages/branch_home_screen.dart',
    'lib/features/marketing/presentation/pages/marketing_main_screen.dart',
  ];

  for (final path in files) {
    final name = path.split('/').last;

    test('$name has no Colors.* except transparent', () {
      final src = File(path).readAsStringSync();
      final hits = RegExp(r'\bColors\.(?!transparent\b)\w+')
          .allMatches(src)
          .map((m) => m.group(0))
          .toList();
      expect(hits, isEmpty);
    });

    test('$name has no hex colours', () {
      final src = File(path).readAsStringSync();
      final hits = RegExp(r'0x[0-9A-Fa-f]{6,8}\b')
          .allMatches(src)
          .map((m) => m.group(0))
          .toList();
      expect(hits, isEmpty);
    });

    test('$name has no hand-written fontSize', () {
      final src = File(path).readAsStringSync();
      expect(src, isNot(contains('fontSize:')));
    });
  }

  test('the branch photo preview uses the dark theme, not black / white', () {
    final src = File(files.first).readAsStringSync();
    expect(src, contains('class BranchPhotoPreviewDialog'));
    expect(src, contains('AppTheme.darkTheme()'));
    expect(src, contains('scheme.scrim'));
  });
}
