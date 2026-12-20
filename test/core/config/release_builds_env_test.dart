import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-78: the app defaults to ENV=dev, so every store/prod build command must
/// ask for prod explicitly. A release built without it would talk to
/// tashil-dev.
void main() {
  const prodBuilds = <String, String>{
    '.github/workflows/android-release.yml': 'flutter build appbundle',
    '.github/workflows/deploy-ios.yml': 'flutter build ipa',
    'scripts/build_web.sh':
        'flutter build web --release --dart-define=ENV=prod',
  };

  for (final entry in prodBuilds.entries) {
    test('${entry.key} builds with --dart-define=ENV=prod', () {
      final lines = File(
        entry.key,
      ).readAsLinesSync().where((l) => l.contains(entry.value)).toList();
      expect(lines, isNotEmpty, reason: 'no "${entry.value}" in ${entry.key}');
      for (final l in lines) {
        expect(l, contains('--dart-define=ENV=prod'), reason: l.trim());
      }
    });
  }

  // TAS-675: the App Store workflow builds the prod flavor (Release-prod,
  // prod GoogleService-Info.plist) and never passes signing settings on the
  // xcodebuild / flutter command line: since Flutter 3.50.1 the plugins are
  // Swift packages and command-line signing hits every package target.
  test('.github/workflows/deploy-ios.yml builds the prod flavor', () {
    final text = File('.github/workflows/deploy-ios.yml').readAsStringSync();
    final build = text
        .split('\n')
        .where((l) => l.contains('flutter build ipa'))
        .toList();
    expect(build, isNotEmpty);
    for (final l in build) {
      expect(l, contains('--flavor prod'), reason: l.trim());
    }
    for (final setting in [
      'PROVISIONING_PROFILE_SPECIFIER=',
      'CODE_SIGN_IDENTITY=',
      'security default-keychain',
    ]) {
      expect(text, isNot(contains(setting)), reason: setting);
    }
    // Grok review on TAS-675: one App Store run at a time, a missing ipa
    // fails the artifact step, and patrol never ships in the store ipa.
    expect(text, contains('group: deploy-ios'));
    expect(text, contains('if-no-files-found: error'));
    expect(text, contains('patrol'));
    expect(text, isNot(contains('ios/build/Runner.ipa')));
    // Grok review on 6020a3af: Patrol is checked by a script that does not
    // depend on how the plugins are linked, a TestFlight upload only goes
    // out from main, and the provisioning profile is removed at the end.
    expect(
      text,
      contains('bash scripts/ci/check_ipa_no_patrol.sh "\$IPA_PATH"'),
    );
    expect(
      text,
      contains(
        "if: github.event.inputs.upload_to_app_store == 'true' && "
        "github.ref == 'refs/heads/main'",
      ),
    );
    expect(text, contains("github.ref != 'refs/heads/main'"));
    expect(text, contains('PROFILE_UUID=\$UUID'));
    expect(text, contains('"\$PROFILE_UUID".mobileprovision'));
  });

  // TAS-751: Flutter 3.50.1 keeps dev_dependencies in iOS release builds, so
  // patrol is removed from the checkout after the tests and before pod
  // install / flutter build ipa, in CI and in the manual store build.
  test('iOS store builds remove patrol before building', () {
    final text = File('.github/workflows/deploy-ios.yml').readAsStringSync();
    const strip = 'bash scripts/ci/strip_dev_plugins_for_store.sh';
    final stripAt = text.indexOf(strip);
    // Grok review on 6290551b: every anchor must exist, or the order checks
    // below would compare against -1 and always pass.
    final testAt = text.indexOf('run: flutter test');
    final podAt = text.indexOf('pod install');
    final buildAt = text.indexOf('flutter build ipa');
    expect(stripAt, greaterThan(0), reason: 'no strip step in deploy-ios.yml');
    expect(testAt, greaterThan(0), reason: 'no flutter test step');
    expect(podAt, greaterThan(0), reason: 'no pod install step');
    expect(buildAt, greaterThan(0), reason: 'no flutter build ipa step');
    expect(stripAt, greaterThan(testAt));
    expect(stripAt, lessThan(podAt));
    expect(stripAt, lessThan(buildAt));

    final manual = File('scripts/ios_store_build.sh').readAsStringSync();
    final manualStrip = manual.indexOf(strip);
    final manualBuild = manual.indexOf('flutter build ipa');
    expect(manualStrip, greaterThan(0));
    expect(manualBuild, greaterThan(0));
    expect(manualStrip, lessThan(manualBuild));
    expect(manual, contains('git-common-dir'));
    expect(manual, contains('--flavor prod'));
    expect(manual, contains('--dart-define=ENV=prod'));
    expect(manual, contains('scripts/ci/check_ipa_no_patrol.sh'));
    expect(manual, contains('scripts/ci/check_ipa_entitlements.sh'));
    expect(manual, contains('trap restore EXIT'));

    final stripScript = File(
      'scripts/ci/strip_dev_plugins_for_store.sh',
    ).readAsStringSync();
    expect(stripScript, contains('DEV_PLUGINS=(patrol)'));
    // Any other dev-only plugin with iOS code stops the store build too.
    expect(stripScript, contains('dev_dependency'));

    // Without the plugin symlink (store build) pod install must still work.
    final podfile = File('ios/Podfile').readAsStringSync();
    expect(podfile, contains('if File.directory?(patrol_plugin)'));
    expect(
      podfile,
      contains("pod 'patrol', :path => '.symlinks/plugins/patrol/darwin'"),
    );
    expect(podfile, contains('Pod::UI.warn'));
  });

  // TAS-751: app code never imports patrol (it is removed from store builds).
  test('lib/ does not import package:patrol', () {
    final offenders = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.readAsStringSync().contains('package:patrol/'))
        .map((f) => f.path)
        .toList();
    expect(offenders, isEmpty);
  });
}
