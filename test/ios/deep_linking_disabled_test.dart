import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-1014: on iOS the Firebase Auth reCAPTCHA fallback returns to the app
/// on the custom URL scheme (`<APP_URL_SCHEME>://firebaseauth/link?…`). With
/// Flutter deep linking on (the default when the key is missing), that URL
/// was pushed to GoRouter, which matched no route and showed «page not
/// found» over the OTP screen. The iOS app has no other deep links (no
/// associated domains, no app_links; push taps use onMessageOpenedApp), so
/// deep linking stays off and the URL is left to the Firebase plugin.
void main() {
  test('iOS Info.plist turns Flutter deep linking off', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final m = RegExp(
      r'<key>FlutterDeepLinkingEnabled</key>\s*<(true|false)\s*/>',
    ).firstMatch(plist);
    expect(m, isNotNull, reason: 'FlutterDeepLinkingEnabled must be set');
    expect(m!.group(1), 'false');
  });

  test(
    'the iOS app declares no universal links that would need deep linking',
    () {
      for (final f in Directory('ios/Runner').listSync().whereType<File>()) {
        if (!f.path.endsWith('.entitlements')) continue;
        expect(
          f.readAsStringSync().contains(
            'com.apple.developer.associated-domains',
          ),
          isFalse,
          reason:
              '${f.path}: universal links need FlutterDeepLinkingEnabled '
              'and a router rule that ignores the Firebase Auth callback',
        );
      }
    },
  );
}
