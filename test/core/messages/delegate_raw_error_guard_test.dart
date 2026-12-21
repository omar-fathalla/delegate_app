import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-449 guard: no raw error reaches a delegate in the sign-in and session
/// code (messages 1, 2 and 10). A string shown to the delegate must not
/// carry `$e`, `${e.code}` or `e.toString()`, and a failure must not be built
/// from an exception's own text or message. Debug and Crashlytics lines may.
///
/// TAS-451 widens [scope] to attendance, photos and the profile.
const scope = [
  'lib/features/auth',
  'lib/core/services/session_management_service.dart',
  'lib/core/messages',
  // TAS-451: attendance, photos, the profile and tasks.
  'lib/features/attendance',
  'lib/features/photo_permission',
  'lib/features/profile',
  'lib/features/tasks',
  // TAS-467: photo cache, logout and the HR leave screen show `l10n.xxx(e)`.
  'lib/core/services/photo_cache_manager.dart',
  'lib/core/widgets/app_logout_modal.dart',
  'lib/core/widgets/device_lock_dialog.dart',
  'lib/features/hr/presentation/pages/delegate_leaves_and_requests_screen.dart',
];

final _forbidden = <RegExp>[
  // An exception interpolated into a string literal: '... $e', '${error.code}'.
  RegExp(
    r'''['"][^'"\n]*\$\{?(e|err|error|ex)(?![A-Za-z0-9_])(\.(code|message|toString\(\)))?\}?[^'"\n]*['"]''',
  ),
  // A failure built from the exception itself.
  RegExp(r'Failure\(\s*(e|err|error|ex)\.(toString\(\)|message)'),
  // TAS-451 review: the exception's text returned or kept for display.
  // A `.toLowerCase()` / `.contains` after it only classifies, so it passes.
  // An app exception that carries our own Arabic text is marked `// own text`.
  RegExp(
    r'(return|=)\s*(e|err|error|ex)\.(message|toString\(\))(?!\.(toLowerCase|contains))',
  ),
  // TAS-467: an ARB message filled with the exception: `l10n.xxxFailed(e)`.
  RegExp(
    r'(l10n|\)!)\s*\.\w+\(\s*(e|err|error|ex)\s*\)|\.\w+Failed\(\s*(e|err|error|ex)\s*\)',
  ),
  // TAS-451 review: the ternary form `? e.message!.trim()`.
  RegExp(r'[?:]\s*(e|err|error|ex)\.message'),
];

/// Whether line [i] shows a raw error to the person.
///
/// A line that throws or builds a Failure is judged on its own: a debugPrint
/// just above must not excuse it (TAS-467). The same holds for a line inside
/// a throw / Failure( statement that did not end yet (dart format splits
/// long texts onto the next line).
bool violates(List<String> lines, int i) {
  final line = lines[i];
  if (line.trimLeft().startsWith('//') ||
      line.contains('// own text') ||
      line.contains('// classified')) {
    return false;
  }
  if (!_forbidden.any((r) => r.hasMatch(line))) return false;
  final opensStatement =
      [
        for (var j = i - 2; j < i; j++)
          if (j >= 0) lines[j],
      ].any(
        (l) =>
            (l.contains('throw') || l.contains('Failure(')) && !l.contains(';'),
      );
  final judgesAlone =
      line.contains('throw') || line.contains('Failure(') || opensStatement;
  if (judgesAlone) return !_isLog(line);
  // Comment lines do not count as a log call (TAS-451 review).
  final around = [
    for (var j = i - 2; j <= i; j++)
      if (j >= 0 && !lines[j].trimLeft().startsWith('//')) lines[j],
  ].join(' ');
  return !_isLog(around);
}

bool _isLog(String line) => RegExp(
  r'debugPrint|print\(|log\(|logOps|Crashlytics|recordError|reason:\s|_log\(',
).hasMatch(line);

void main() {
  test('no raw error text in delegate sign-in and session messages', () {
    final files = <File>[
      for (final p in scope)
        if (FileSystemEntity.isDirectorySync(p))
          ...Directory(p)
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))
        else
          File(p),
    ];
    expect(files, isNotEmpty);
    final hits = <String>[];
    for (final f in files) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (violates(lines, i)) {
          hits.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test(
    'TAS-451 review: the guard catches an exception text kept for display',
    () {
      bool hit(String line) => _forbidden.any((r) => r.hasMatch(line));
      expect(hit('    final raw = error.message?.trim();'), isTrue);
      expect(
        hit(
          '  final text = error.toString().replaceAll(\'Exception: \', \'\');',
        ),
        isTrue,
      );
      expect(hit('    return e.message;'), isTrue);
      expect(hit('  final errStr = e.toString().toLowerCase();'), isFalse);
      // TAS-467: `l10n.xxx(e)` and a throw right after a debugPrint.
      expect(hit("      message = l10n.photoSaveFailed(e);"), isTrue);
      expect(
        hit("      throw ServerFailure('حدث خطأ غير متوقع: \$e');"),
        isTrue,
      );
      // TAS-451 review: the ternary form is caught too.
      expect(hit('            ? e.message!.trim()'), isTrue);
    },
  );

  test('TAS-467 review: a split throw right after a debugPrint is caught', () {
    expect(
      violates([
        "      debugPrint('x: \$e');",
        '      throw ServerFailure(',
        "        'حدث خطأ: \$e',",
      ], 2),
      isTrue,
    );
    expect(
      violates([
        "      debugPrint('x: \$e');",
        "      throw ServerFailure('حدث خطأ: \$e');",
      ], 1),
      isTrue,
    );
    // A real log line stays allowed.
    expect(violates(["      debugPrint('x: \$e');"], 0), isFalse);
  });
}
