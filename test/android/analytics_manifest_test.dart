import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-683: Analytics is off by default in every Android build, never on in
/// dev, and never uses the advertising id. Reads the source manifests that
/// the Gradle merge combines (main + the dev flavor overlay).
void main() {
  final main = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();
  final dev = File(
    'android/app/src/dev/AndroidManifest.xml',
  ).readAsStringSync();

  String? metaValue(String manifest, String name) {
    final m = RegExp(
      '<meta-data\\s+android:name="${RegExp.escape(name)}"\\s+'
      'android:value="([^"]*)"\\s*/>',
    ).firstMatch(manifest);
    return m?.group(1);
  }

  test('collection off by default in every build (main manifest)', () {
    expect(metaValue(main, 'firebase_analytics_collection_enabled'), 'false');
  });

  test('no advertising id, no ad personalisation, no automatic screens', () {
    expect(
      metaValue(main, 'google_analytics_adid_collection_enabled'),
      'false',
    );
    expect(
      metaValue(
        main,
        'google_analytics_default_allow_ad_personalization_signals',
      ),
      'false',
    );
    expect(
      metaValue(main, 'google_analytics_automatic_screen_reporting_enabled'),
      'false',
    );
  });

  test('AD_ID permission removed in the merge, with the tools namespace', () {
    expect(
      main,
      contains('xmlns:tools="http://schemas.android.com/tools"'),
      reason: 'tools:node needs the namespace on <manifest>',
    );
    expect(
      RegExp(
        r'<uses-permission\s+android:name="com\.google\.android\.gms\.permission\.AD_ID"\s+tools:node="remove"\s*/>',
      ).hasMatch(main),
      isTrue,
    );
    expect(
      RegExp(
        r'<uses-permission\s+android:name="com\.google\.android\.gms\.permission\.AD_ID"\s*/>',
      ).hasMatch(main),
      isFalse,
      reason: 'AD_ID must never be requested',
    );
  });

  test('dev flavor: Analytics deactivated for good', () {
    expect(metaValue(dev, 'firebase_analytics_collection_deactivated'), 'true');
    expect(
      metaValue(main, 'firebase_analytics_collection_deactivated'),
      isNull,
      reason: 'prod must stay switchable at runtime',
    );
  });

  test('dev overlay is a valid manifest the merge can read', () {
    expect(
      dev,
      contains(
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">',
      ),
    );
    expect(dev, contains('<application>'));
    expect(dev.trim(), endsWith('</manifest>'));
  });
}
