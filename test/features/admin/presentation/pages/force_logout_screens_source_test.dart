// TAS-871: both screens that force a delegate to sign out show the failure
// through forceLogoutFailureText, so an unknown error never says «check the
// internet» (the super admin screen used to hard-code that text).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const screens = [
    'lib/features/admin/presentation/pages/super_admin_session_control_screen.dart',
    'lib/features/admin/presentation/pages/admin_delegates_screen.dart',
  ];
  for (final path in screens) {
    test('$path shows the failure reason', () {
      final src = File(path).readAsStringSync();
      expect(src, contains('forceLogoutFailureText('));
      expect(src, contains('forceLogoutFailureOf('));
      expect(src, isNot(contains('تأكد من الاتصال بالإنترنت')));
      expect(src, isNot(contains('result != null')));
    });
  }
}
