import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-624 guard (rule TAS-384, user decision 26 Nov 2026; danger buttons
/// included, user decision 30 Nov 2026): an icon button on a card is
/// `IconButton.filled` (primary / onPrimary). No `primaryContainer` or
/// `secondaryContainer` background there, and no red exception for delete
/// or penalty.
///
/// The test counts two things in `lib/` (same exclusions as
/// no_new_raw_styles_test.dart: the design system, the playground and
/// generated files):
/// 1. `IconButton.filledTonal(`: only allowed where the button is NOT on a
///    card. [_tonalAllowlist] lists every such file with its count and the
///    reason. A new tonal icon button on a card fails here.
/// 2. `IconButton.styleFrom(` with a `backgroundColor:` of
///    `primaryContainer` / `secondaryContainer`: none allowed (an override
///    wins over the variant, so `IconButton.filled` with such an override is
///    the same violation).
const _tonalAllowlist = <String, (int, String)>{
  'lib/features/admin/presentation/pages/create_admin_screen.dart': (
    1,
    'page-level back button, not on a card',
  ),
  'lib/features/admin/presentation/pages/super_admin_collections_screen.dart': (
    4,
    'print / share in the page header row above the invoice card, and the '
        'pagination bar of the transactions list',
  ),
  'lib/features/admin/presentation/widgets/supervisor_list_parts.dart': (
    1,
    'filter next to the search bar (TAS-1130)',
  ),
  'lib/features/admin/presentation/widgets/supervisor_attendance_view.dart': (
    1,
    'export next to the search bar (TAS-1130)',
  ),
  'lib/features/admin/presentation/widgets/supervisor_adjustments_view.dart': (
    1,
    'export next to the search bar (TAS-1130)',
  ),
  'lib/features/attendance/presentation/pages/attendance_screen.dart': (
    1,
    'close button of a full-screen overlay',
  ),
  'lib/features/feedback/presentation/pages/submit_feedback_screen.dart': (
    1,
    'remove button over the picked image',
  ),
  'lib/features/hr/presentation/pages/tabs/hr_delegates_tab.dart': (
    1,
    'refresh in the list toolbar',
  ),
  'lib/features/penalties/presentation/pages/admin_penalties_list_page.dart': (
    1,
    'refresh in the filter header (the pin buttons are filled / outlined)',
  ),
  'lib/features/photo_permission/presentation/pages/photo_details_page.dart': (
    2,
    'previous / next arrows over the photo',
  ),
  'lib/features/photo_permission/presentation/pages/super_admin_photos_and_permissions_screen.dart':
      (
        4,
        'grid / refresh in the filter toolbar, and delete / share in the '
            'full-screen photo viewer (no red override)',
      ),
  'lib/features/private_label/presentation/widgets/private_label_capture_sheet.dart':
      (1, 'barcode scan next to a dropdown in a sheet'),
  'lib/features/tasks/presentation/pages/task_details_screen.dart': (
    1,
    'AppBar action',
  ),
  'lib/features/tracking/presentation/widgets/tracking_live_map_view.dart': (
    1,
    'refresh in the side-panel header over the map',
  ),
  // Left for the supervisor design tickets (TAS-602), which are editing these
  // screens on their own branch; they move to filled there.
  'lib/features/hr/presentation/pages/hr_delegate_attendance_detail_screen.dart':
      (2, 'TAS-602 (supervisor design) owns this screen'),
  'lib/features/tracking/presentation/pages/delegate_tracking_screen.dart': (
    1,
    'TAS-602 (supervisor design) owns this screen',
  ),
};

/// `lib/` Dart files as (posix path, file). Windows lists `lib\\features\\…`;
/// the allowlist keys and the exclusions use `/`, so normalise first.
Iterable<(String, File)> _libFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .map((f) => (f.path.replaceAll(r'\', '/'), f))
    .where((e) => e.$1.endsWith('.dart'))
    .where((e) => !e.$1.contains('lib/core/design/'))
    .where((e) => !e.$1.contains('lib/features/playground/'))
    .where((e) => !e.$1.contains('/generated/'))
    .where((e) => !e.$1.startsWith('lib/l10n'))
    .where((e) => !e.$1.endsWith('.g.dart'))
    .where((e) => !e.$1.endsWith('.freezed.dart'));

/// Body of each `IconButton.styleFrom(...)` call, up to its closing paren.
Iterable<String> _styleFromBodies(String src) sync* {
  const open = 'IconButton.styleFrom(';
  var from = 0;
  while (true) {
    final start = src.indexOf(open, from);
    if (start < 0) return;
    var depth = 1;
    var i = start + open.length;
    while (i < src.length && depth > 0) {
      final c = src[i];
      if (c == '(') depth++;
      if (c == ')') depth--;
      i++;
    }
    yield src.substring(start + open.length, i - 1);
    from = i;
  }
}

/// Body of each `CircleAvatar(...)` call, up to its closing paren.
Iterable<String> _circleAvatarBodies(String src) sync* {
  const open = 'CircleAvatar(';
  var from = 0;
  while (true) {
    final start = src.indexOf(open, from);
    if (start < 0) return;
    var depth = 1;
    var i = start + open.length;
    while (i < src.length && depth > 0) {
      final c = src[i];
      if (c == '(') depth++;
      if (c == ')') depth--;
      i++;
    }
    yield src.substring(start + open.length, i - 1);
    from = i;
  }
}

void main() {
  test('IconButton.filledTonal only where it is not on a card', () {
    final tonal = RegExp(r'IconButton\.filledTonal\(');
    final found = <String, int>{};
    for (final (path, f) in _libFiles()) {
      final n = tonal.allMatches(f.readAsStringSync()).length;
      if (n > 0) found[path] = n;
    }
    final over = <String>[];
    found.forEach((path, n) {
      final allowed = _tonalAllowlist[path]?.$1 ?? 0;
      if (n > allowed) over.add('$path: $n (allowed $allowed)');
    });
    expect(
      over,
      isEmpty,
      reason:
          'An icon button on a card must be IconButton.filled (TAS-384, '
          'TAS-624). If the new tonal button is really not on a card, add it '
          'to _tonalAllowlist with the reason.',
    );
    // Lower the allowlist when a screen is cleaned up.
    final stale = <String>[];
    _tonalAllowlist.forEach((path, entry) {
      if ((found[path] ?? 0) < entry.$1) {
        stale.add('$path: ${found[path] ?? 0} < ${entry.$1}');
      }
    });
    expect(stale, isEmpty, reason: 'Lower _tonalAllowlist to the new count.');
  });

  test('no primaryContainer / secondaryContainer icon-button background', () {
    final container = RegExp(
      r'backgroundColor\s*:[^,]*\b(primaryContainer|secondaryContainer)\b',
    );
    final offenders = <String>[];
    for (final (path, f) in _libFiles()) {
      for (final body in _styleFromBodies(f.readAsStringSync())) {
        if (container.hasMatch(body)) offenders.add(path);
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Icon buttons on cards are IconButton.filled with no background '
          'override (TAS-384, TAS-624).',
    );
  });
  // TAS-664: the anti-fraud cards had a red (errorContainer) delegate circle
  // and a plain grey delete button. A circle on a card is primary / onPrimary,
  // including the danger ones (TAS-384, user decision 30 Nov 2026).
  test('no CircleAvatar with an errorContainer background', () {
    final error = RegExp(r'backgroundColor\s*:[^,]*\berrorContainer\b');
    // Left as they are, with the reason. Lower or drop when cleaned up.
    const allowlist = <String, (int, String)>{
      'lib/features/admin/presentation/pages/manage_marketing_screen.dart': (
        1,
        'suspended marketing account (a blocked state), outside TAS-664',
      ),
    };
    final found = <String, int>{};
    for (final (path, f) in _libFiles()) {
      for (final body in _circleAvatarBodies(f.readAsStringSync())) {
        if (error.hasMatch(body)) found[path] = (found[path] ?? 0) + 1;
      }
    }
    final offenders = <String>[];
    found.forEach((path, n) {
      if (n > (allowlist[path]?.$1 ?? 0)) offenders.add('$path: $n');
    });
    expect(
      offenders,
      isEmpty,
      reason:
          'A circle on a card is primary / onPrimary (TAS-384, TAS-664); '
          'danger is not a reason for errorContainer there.',
    );
  });

  test(
    'anti-fraud cards: delete log is IconButton.filled, circles primary',
    () {
      final src = File(
        'lib/features/admin/presentation/pages/anti_fraud_audit_screen.dart',
      ).readAsStringSync();
      // Each delete-log button: the IconButton call right before its tooltip.
      final tooltip = RegExp(r'tooltip: _t\.afDeleteLog,');
      final matches = tooltip.allMatches(src).toList();
      expect(matches, hasLength(2), reason: 'regular card + wide row');
      for (final m in matches) {
        final before = src.substring(0, m.start);
        final call = before.lastIndexOf('IconButton');
        final head = src.substring(call, m.start);
        expect(head, startsWith('IconButton.filled('));
        // An Icon colour would win over the filled variant's onPrimary.
        expect(head, isNot(contains('color:')));
      }
      final containers = <String>[];
      for (final body in _circleAvatarBodies(src)) {
        if (RegExp(
          r'backgroundColor\s*:[^,]*\b(errorContainer|primaryContainer)\b',
        ).hasMatch(body)) {
          containers.add(body.trim().split('\n').first);
        }
      }
      expect(containers, isEmpty);
    },
  );
}
