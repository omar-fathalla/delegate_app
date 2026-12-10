import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-698: the App Store workflow uploads the build's dSYMs to Crashlytics
/// (prod) so iOS crashes are symbolicated, without ever stopping a release.
void main() {
  const workflow = '.github/workflows/deploy-ios.yml';
  const script = 'scripts/ci/upload_dsyms.sh';

  group('deploy-ios.yml', () {
    late String text;
    setUp(() => text = File(workflow).readAsStringSync());

    String stepOf(String name) {
      final at = text.indexOf('- name: $name');
      expect(at, greaterThan(0), reason: 'no "$name" step');
      final next = text.indexOf('\n      - name:', at + 1);
      return text.substring(at, next < 0 ? text.length : next);
    }

    test('dSYM steps sit after the IPA artifact and before TestFlight', () {
      final ipaArtifact = text.indexOf('- name: 📤 Upload IPA artifact');
      final dsymArtifact = text.indexOf('- name: 🧾 Upload dSYMs artifact');
      final upload = text.indexOf('- name: 🐞 Upload dSYMs to Crashlytics');
      final testFlight = text.indexOf('- name: 🚀 Upload to TestFlight');
      for (final at in [ipaArtifact, dsymArtifact, upload, testFlight]) {
        expect(at, greaterThan(0));
      }
      expect(dsymArtifact, greaterThan(ipaArtifact));
      // The artifact first, so the dSYMs are kept even if the upload fails.
      expect(upload, greaterThan(dsymArtifact));
      expect(testFlight, greaterThan(upload));
    });

    test('the upload never stops the release and cannot hang it', () {
      final step = stepOf('🐞 Upload dSYMs to Crashlytics (prod)');
      expect(step, contains('continue-on-error: true'));
      expect(step, contains('timeout-minutes: 10'));
      expect(step, contains('bash $script'));
      expect(step, contains('build/ios/archive/Runner.xcarchive/dSYMs'));
      expect(step, contains('ios/config/prod/GoogleService-Info.plist'));
      // Every dispatch uploads (decision in the comment); only TestFlight is main-only.
      expect(step, isNot(contains('if:')));
    });

    test('the dSYMs artifact is kept 90 days', () {
      final step = stepOf('🧾 Upload dSYMs artifact');
      expect(step, contains('name: ios-release-dsyms'));
      expect(step, contains('path: build/ios/archive/Runner.xcarchive/dSYMs'));
      expect(step, contains('retention-days: 90'));
    });

    test(
      'no upload-symbols in the Xcode project (dev builds drop Crashlytics)',
      () {
        final pbx = File(
          'ios/Runner.xcodeproj/project.pbxproj',
        ).readAsStringSync();
        expect(pbx, isNot(contains('upload-symbols')));
      },
    );
  });

  group('upload_dsyms.sh', () {
    late Directory tmp;
    late String dsyms;
    late String gsp;
    late String log;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('tas698_');
      dsyms = '${tmp.path}/dSYMs';
      Directory('$dsyms/Runner.app.dSYM').createSync(recursive: true);
      gsp = '${tmp.path}/GoogleService-Info.plist';
      File(gsp).writeAsStringSync('<plist/>');
      log = '${tmp.path}/calls.log';
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    /// A fake upload-symbols that records its arguments and exits with [code].
    String fakeTool(String path, {int code = 0}) {
      final file = File(path)..createSync(recursive: true);
      file.writeAsStringSync('#!/bin/sh\necho "\$@" >> "$log"\nexit $code\n');
      Process.runSync('chmod', ['+x', path]);
      return path;
    }

    Future<ProcessResult> run({
      String? podTool,
      String roots = '',
      String? dsymsDir,
      String? gspFile,
    }) {
      return Process.run(
        'bash',
        [script, dsymsDir ?? dsyms, gspFile ?? gsp],
        environment: {
          'DSYM_POD_TOOL': podTool ?? '${tmp.path}/no-pod/upload-symbols',
          'DSYM_SEARCH_ROOTS': roots.isEmpty ? '${tmp.path}/none' : roots,
        },
      );
    }

    String lastLine(ProcessResult r) =>
        (r.stdout as String).trim().split('\n').last;

    test('uploads with the pod tool when it exists', () async {
      final tool = fakeTool('${tmp.path}/pod/upload-symbols');
      final r = await run(podTool: tool);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(lastLine(r), startsWith('dSYM upload: done via pod'));
      expect(File(log).readAsStringSync().trim(), '-gsp $gsp -p ios $dsyms');
    });

    test('falls back to the SwiftPM checkout when there is no pod', () async {
      final root = '${tmp.path}/DerivedData';
      fakeTool(
        '$root/Runner-abc/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols',
      );
      final r = await run(roots: root);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(r.stdout, contains('upload-symbols (swiftpm): '));
      expect(lastLine(r), startsWith('dSYM upload: done via swiftpm'));
    });

    test('no upload-symbols anywhere: skipped, exit 0', () async {
      final r = await run();
      expect(r.exitCode, 0);
      expect(
        lastLine(r),
        'dSYM upload: skipped (no upload-symbols (pod or SwiftPM checkout))',
      );
    });

    test('no dSYMs: skipped before looking for the tool', () async {
      final tool = fakeTool('${tmp.path}/pod/upload-symbols');
      final r = await run(podTool: tool, dsymsDir: '${tmp.path}/missing');
      expect(r.exitCode, 0);
      expect(lastLine(r), startsWith('dSYM upload: skipped (no dSYMs in'));
      expect(File(log).existsSync(), isFalse);
    });

    test('no GoogleService-Info.plist: skipped', () async {
      final tool = fakeTool('${tmp.path}/pod/upload-symbols');
      final r = await run(podTool: tool, gspFile: '${tmp.path}/nope.plist');
      expect(r.exitCode, 0);
      expect(lastLine(r), startsWith('dSYM upload: skipped (no '));
      expect(File(log).existsSync(), isFalse);
    });

    test(
      'upload-symbols fails: failed, exit 1 (continue-on-error keeps the job green)',
      () async {
        final tool = fakeTool('${tmp.path}/pod/upload-symbols', code: 3);
        final r = await run(podTool: tool);
        expect(r.exitCode, 1);
        expect(lastLine(r), startsWith('dSYM upload: failed via pod'));
      },
    );
  });
}
