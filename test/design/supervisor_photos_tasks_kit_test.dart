import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-604 (TAS-599 group هـ): the field photos tab, supervisor photo
/// permissions and tasks screens stay on the m3 kit: no ElevatedButton for
/// actions, no ChoiceChip (filters are FilterChip), confirmations through
/// showTashilDialog, and no hand-picked Colors shades outside the photo
/// viewer overlays.
void main() {
  const files = {
    'lib/features/hr/presentation/pages/tabs/hr_photos_tab.dart': true,
    'lib/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart':
        true,
    'lib/features/tasks/presentation/pages/create_task_screen.dart': false,
    'lib/features/tasks/presentation/pages/admin_tasks_screen.dart': false,
  };

  for (final entry in files.entries) {
    test('${entry.key.split('/').last} follows the kit', () {
      final src = File(entry.key).readAsStringSync();
      expect(src, isNot(contains('ElevatedButton')));
      expect(src, isNot(contains('ChoiceChip')));
      expect(src, isNot(contains('showDialog<')));
      if (entry.value) expect(src, contains('showTashilDialog<bool>('));
      // Shades and named colours; the photos tab keeps white / black only
      // on the full-screen photo viewer and grid overlays (media scrim).
      expect(
        RegExp(
          r'Colors\.(red|green|orange|blue|purple|teal|indigo|deepPurple|blueGrey)\b',
        ).hasMatch(src),
        isFalse,
      );
    });
  }

  test('the tasks list FAB is extended with a label', () {
    final src = File(
      'lib/features/tasks/presentation/pages/admin_tasks_screen.dart',
    ).readAsStringSync();
    expect(src, contains('FloatingActionButton.extended('));
  });
}
