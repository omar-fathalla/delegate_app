import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-625 (and TAS-355 / TAS-623 before it): bottom sheets take their drag
/// handle from the theme (`bottomSheetTheme.showDragHandle: true`,
/// `lib/config/theme/app_theme.dart`). So:
///
/// 1. No sheet draws a second handle by hand: a pill about 30-50 wide and
///    3-6 high (any order of `width` / `height`, on one line or several).
/// 2. A modal sheet opened with a transparent background would draw the
///    theme handle outside its own card, on the scrim. Such a sheet either
///    drops the transparent background (colour and shape from the theme) or
///    turns the theme handle off (`showDragHandle: false`).
///
/// The one source of this rule: it replaces `branch_sheets_handle_test.dart`
/// (TAS-623) and the handle regex of `profile_sheets_design_test.dart`
/// (TAS-355).
void main() {
  /// Hand-drawn handles that stay, with why.
  const handleAllowlist = {
    // SheetFrame's own handle: a button that cycles the sheet heights;
    // showActionSheet turns the theme's off (see sheets_test.dart).
    'lib/core/design/widgets/sheets.dart',
    // Pane resize handle, not a sheet.
    'lib/core/design/layout.dart',
    // HR web sheets opened with `showDragHandle: false`.
    'lib/web/hr_system/hr_home_overview_web.dart',
    'lib/web/hr_system/delegate_subscription_requests_web.dart',
  };

  /// Transparent sheets left as they were, tracked in TAS-961 (each draws
  /// its own card under the theme handle).
  const transparentAllowlist = {
    'lib/features/admin/presentation/widgets/update_national_id_request_sheet.dart',
    'lib/features/hr/presentation/pages/tabs/hr_photos_tab.dart',
    'lib/features/tracking/presentation/widgets/tracking_live_map_view.dart',
    'lib/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart',
  };

  /// Sheets that turn the theme handle off (they draw their own or need
  /// none). Anything else keeps it (TAS-623 / TAS-355 / TAS-625).
  const noHandleAllowlist = {
    'lib/core/design/widgets/sheets.dart',
    'lib/web/hr_system/hr_home_overview_web.dart',
    'lib/web/hr_system/delegate_subscription_requests_web.dart',
  };

  final files =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('handle finder catches every old shape', () {
    expect(handlePills('Container(width: 40, height: 4)'), hasLength(1));
    expect(
      handlePills('Container(\n  width: 38,\n  height: 4.5,\n)'),
      hasLength(1),
    );
    expect(
      handlePills('Container(\n  height: 5,\n  margin: m,\n  width: 44,\n)'),
      hasLength(1),
    );
    expect(handlePills('Container(width: 36, height: 4)'), hasLength(1));
    expect(handlePills('SizedBox(width: 40, height: 40)'), isEmpty);
    expect(handlePills('SizedBox(width: 120, height: 4)'), isEmpty);
  });

  test('no hand-drawn drag handle in lib/', () {
    final found = <String>[];
    for (final f in files) {
      final path = f.path.replaceAll(r'\', '/');
      if (handleAllowlist.contains(path)) continue;
      for (final line in handlePills(f.readAsStringSync())) {
        found.add('$path:$line');
      }
    }
    expect(found, isEmpty, reason: 'use the theme drag handle (TAS-625)');
  });

  test('only the allowlist turns the theme drag handle off', () {
    final found = <String>[];
    for (final f in files) {
      final path = f.path.replaceAll(r'\', '/');
      if (noHandleAllowlist.contains(path)) continue;
      if (RegExp(
        r'showDragHandle\s*:\s*false',
      ).hasMatch(f.readAsStringSync())) {
        found.add(path);
      }
    }
    expect(found, isEmpty, reason: 'keep the theme drag handle (TAS-625)');
  });

  test('transparent finder reads only the sheet call arguments', () {
    const sheet = '''
showModalBottomSheet(
  context: context,
  backgroundColor: Colors.transparent,
  builder: (_) => Dialog(backgroundColor: Colors.transparent),
);''';
    expect(transparentSheets(sheet), [1]);
    expect(
      transparentSheets(
        sheet.replaceFirst('context,', 'context, showDragHandle: false,'),
      ),
      isEmpty,
    );
    expect(
      transparentSheets(
        sheet
            .replaceFirst('showModalBottomSheet', 'showM3ModalBottomSheet')
            .replaceFirst('  backgroundColor: Colors.transparent,\n', ''),
      ),
      isEmpty,
    );
    expect(
      transparentSheets(
        sheet.replaceFirst('showModalBottomSheet', 'showM3ModalBottomSheet'),
      ),
      [1],
    );
    // Nested type arguments, and brackets inside a string or a comment.
    expect(
      transparentSheets(
        sheet.replaceFirst(
          'showModalBottomSheet(',
          "showModalBottomSheet<Map<String, dynamic>>(\n  barrierLabel: 'x)',\n"
              '  // showDragHandle: false,\n',
        ),
      ),
      [1],
    );
    // A transparent Dialog inside a normal sheet is not the sheet's background.
    expect(
      transparentSheets(
        sheet.replaceFirst('  backgroundColor: Colors.transparent,\n', ''),
      ),
      isEmpty,
    );
  });

  test('no transparent modal sheet keeps the theme drag handle', () {
    final found = <String>[];
    for (final f in files) {
      final path = f.path.replaceAll(r'\', '/');
      if (transparentAllowlist.contains(path)) continue;
      for (final line in transparentSheets(f.readAsStringSync())) {
        found.add('$path:$line');
      }
    }
    expect(found, isEmpty, reason: 'drop the transparent background (TAS-625)');
  });
}

final _num = r'(\d+(?:\.\d+)?)';

/// Lines of `width: 30..50` with a `height: 3..6` within the same few lines,
/// before or after it.
List<int> handlePills(String src) {
  final lines = <int>[];
  for (final m in RegExp('width\\s*:\\s*$_num\\b').allMatches(src)) {
    final w = double.parse(m.group(1)!);
    if (w < 30 || w > 50) continue;
    final from = (m.start - 120).clamp(0, src.length);
    final to = (m.end + 120).clamp(0, src.length);
    final near = src.substring(from, to);
    final pill = RegExp('height\\s*:\\s*$_num\\b').allMatches(near).any((h) {
      final v = double.parse(h.group(1)!);
      return v >= 3 && v <= 6;
    });
    if (pill) lines.add('\n'.allMatches(src.substring(0, m.start)).length + 1);
  }
  return lines;
}

/// Lines of `showModalBottomSheet(` / `showM3ModalBottomSheet(` calls whose
/// own arguments (not the builder's widgets) set
/// `backgroundColor: Colors.transparent` without `showDragHandle: false`.
List<int> transparentSheets(String src) {
  final lines = <int>[];
  for (final m in RegExp(r'\bshow(?:M3)?ModalBottomSheet\b').allMatches(src)) {
    final open = _callOpenParen(src, m.end);
    if (open == null) continue;
    final args = _topLevelArgs(src, open + 1);
    final transparent = RegExp(
      r'backgroundColor\s*:\s*Colors\.transparent',
    ).hasMatch(args);
    final noHandle = RegExp(r'showDragHandle\s*:\s*false').hasMatch(args);
    if (transparent && !noHandle) {
      lines.add('\n'.allMatches(src.substring(0, m.start)).length + 1);
    }
  }
  return lines;
}

/// Index of the `(` that opens the call, after optional (nested) type
/// arguments such as `<Map<String, dynamic>>`; null if this is no call.
int? _callOpenParen(String src, int i) {
  i = _skipSpace(src, i);
  if (i < src.length && src[i] == '<') {
    var angle = 0;
    for (; i < src.length; i++) {
      if (src[i] == '<') angle++;
      if (src[i] == '>' && --angle == 0) break;
    }
    i = _skipSpace(src, i + 1);
  }
  return i < src.length && src[i] == '(' ? i : null;
}

int _skipSpace(String src, int i) {
  while (i < src.length && src[i].trim().isEmpty) {
    i++;
  }
  return i;
}

/// The text of the call's own arguments from [i] (just after its `(`), with
/// nested brackets, string literals and `//` comments left out.
String _topLevelArgs(String src, int i) {
  final top = StringBuffer();
  var depth = 1;
  while (i < src.length && depth > 0) {
    final c = src[i];
    if (c == "'" || c == '"') {
      // Skip a string literal (escapes included).
      i++;
      while (i < src.length && src[i] != c) {
        if (src[i] == r'\') i++;
        i++;
      }
    } else if (c == '/' && i + 1 < src.length && src[i + 1] == '/') {
      while (i < src.length && src[i] != '\n') {
        i++;
      }
    } else if ('([{'.contains(c)) {
      depth++;
    } else if (')]}'.contains(c)) {
      depth--;
    } else if (depth == 1) {
      top.write(c);
    }
    i++;
  }
  return top.toString();
}
