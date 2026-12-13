import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-626 (TAS-618 review note 1): the open session's duration is written
/// by sessionDurationLabel on the two screens that show a running session,
/// and nowhere else builds it by hand.
void main() {
  test('sessionDurationLabel is used by the attendance and home screens', () {
    const users = [
      'lib/features/attendance/presentation/pages/attendance_screen.dart',
      'lib/features/home/presentation/pages/delegate_home_screen.dart',
    ];
    for (final path in users) {
      expect(
        File(path).readAsStringSync(),
        contains('sessionDurationLabel('),
        reason: path,
      );
    }
    final elsewhere = <String>[
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !users.contains(f.path) &&
            !f.path.endsWith('session_duration_label.dart') &&
            f.readAsStringSync().contains('sessionDurationLabel('))
          f.path,
    ];
    expect(elsewhere, isEmpty);
  });
}
