import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-683: iOS Analytics keys. `ios/Runner/Info.plist` is shared by both
/// flavors; dev gets its extra keys at build time from
/// `ios/scripts/firebase_config.sh` (PlistBuddy) or, without PlistBuddy,
/// from `tashil_plist_tools.py patch-info`. Both paths must keep the prod
/// keys (Grok review, 9 Dec).
const _prodKeys = {
  'FIREBASE_ANALYTICS_COLLECTION_ENABLED': false,
  'GOOGLE_ANALYTICS_ADID_COLLECTION_ENABLED': false,
  'GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED': false,
  'GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS': false,
  'FirebaseAutomaticScreenReportingEnabled': false,
};

/// `<key>K</key>` followed by `<true/>` / `<false/>`.
Map<String, bool> _bools(String plist) {
  final out = <String, bool>{};
  for (final m in RegExp(
    r'<key>([^<]+)</key>\s*<(true|false)\s*/>',
  ).allMatches(plist)) {
    out[m.group(1)!] = m.group(2) == 'true';
  }
  return out;
}

String? _python() {
  for (final p in ['python3', '/usr/bin/python3']) {
    try {
      final r = Process.runSync(p, ['--version']);
      if (r.exitCode == 0) return p;
    } catch (_) {}
  }
  return null;
}

void main() {
  final source = File('ios/Runner/Info.plist').readAsStringSync();

  test(
    'Info.plist: collection off by default, no IDFA/IDFV, no auto screens',
    () {
      final keys = _bools(source);
      _prodKeys.forEach((k, v) => expect(keys[k], v, reason: k));
      expect(
        keys.containsKey('FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED'),
        isFalse,
        reason: 'prod must stay switchable at runtime',
      );
    },
  );

  test('Podfile uses the Analytics build without AdSupport', () {
    final podfile = File('ios/Podfile').readAsStringSync();
    expect(
      RegExp(
        r'^\$FirebaseAnalyticsWithoutAdIdSupport = true$',
        multiLine: true,
      ).hasMatch(podfile),
      isTrue,
    );
  });

  test(
    'PlistBuddy path (firebase_config.sh) adds Analytics keys in dev only',
    () {
      final script = File('ios/scripts/firebase_config.sh').readAsStringSync();
      final devStart = script.indexOf('if [ "\$APP_ENV" = dev ]; then');
      final devEnd = script.indexOf('python3 "\$PY" patch-info');
      expect(devStart, greaterThan(0));
      expect(devEnd, greaterThan(devStart));
      for (final m in RegExp('ANALYTICS').allMatches(script)) {
        expect(
          m.start > devStart && m.start < devEnd,
          isTrue,
          reason: 'an Analytics key is touched outside the dev block',
        );
      }
    },
  );

  final py = _python();

  for (final env in ['prod', 'dev']) {
    test('python fallback patch-info $env keeps the Analytics keys', () {
      final dir = Directory.systemTemp.createTempSync('tas683_plist');
      addTearDown(() => dir.deleteSync(recursive: true));
      final copy = File('${dir.path}/Info.plist')..writeAsStringSync(source);
      final r = Process.runSync(py!, [
        'ios/scripts/tashil_plist_tools.py',
        'patch-info',
        copy.path,
        env,
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final keys = _bools(copy.readAsStringSync());
      _prodKeys.forEach((k, v) => expect(keys[k], v, reason: '$env $k'));
      expect(
        keys['FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED'],
        env == 'dev' ? isTrue : isNull,
      );
    }, skip: py == null ? 'python3 not available' : false);
  }
}
