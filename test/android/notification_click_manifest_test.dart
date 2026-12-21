import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-565: pushes sent by older server builds carry
/// `android.notification.clickAction = FLUTTER_NOTIFICATION_CLICK`. The FCM
/// SDK then starts an intent with that action instead of the launcher, so
/// MainActivity must accept it or a tap on the push opens nothing.
void main() {
  test('MainActivity accepts FLUTTER_NOTIFICATION_CLICK', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final activity = RegExp(
      r'<activity[^>]*android:name="\.MainActivity"[\s\S]*?</activity>',
    ).firstMatch(manifest);
    expect(activity, isNotNull);
    final body = activity!.group(0)!;
    final filter = RegExp(
      r'<intent-filter>(?:(?!</intent-filter>)[\s\S])*'
      r'android:name="FLUTTER_NOTIFICATION_CLICK"'
      r'(?:(?!</intent-filter>)[\s\S])*</intent-filter>',
    ).firstMatch(body);
    expect(filter, isNotNull, reason: 'no intent-filter for the push action');
    expect(
      filter!.group(0),
      contains('android.intent.category.DEFAULT'),
      reason: 'implicit activity intents need the DEFAULT category',
    );
  });
}
