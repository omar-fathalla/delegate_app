import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-623: the branch-marketing sheets («إضافة فرع», «حالة التواجد»,
/// «الاتصال بالمشرف») take their drag handle from the theme
/// (`bottomSheetTheme.showDragHandle: true`), so none draws a second one by
/// hand or turns the theme's off. Same check as TAS-355 for the profile.
void main() {
  const path = 'lib/features/marketing/presentation/pages/branch_home_screen.dart';

  test('$path: one theme drag handle', () {
    final src = File(path).readAsStringSync();
    expect(src, isNot(contains('showDragHandle: false')));
    expect(RegExp(r'width: 4[0]?,\s*height: 4\b').hasMatch(src), isFalse);
  });
}
