// TAS-528: on web the role shells are deferred, so `/hr/login` and the HR
// web never download them. This walks the import graph from lib/main.dart
// the way dart2js does for a web build (web branch of conditional imports,
// `deferred` imports cut) and fails when a shell or its DI lands back in
// the main bundle through a normal import.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _pkg = 'package:delegate_app/';
const _webConditions = {
  'dart.library.js_interop',
  'dart.library.html',
  'dart.library.js',
  'dart.library.js_util',
  'dart.library.ui_web',
};

final _directive = RegExp(
  r'''^\s*(import|export|part)\s+'([^']+)'([^;]*);''',
  multiLine: true,
);
final _conditional = RegExp(r'''if\s*\(\s*([\w.]+)\s*\)\s*'([^']+)'\s*''');

String? _resolve(String fromFile, String uri) {
  if (uri.startsWith('dart:')) return null;
  if (uri.startsWith('package:')) {
    if (!uri.startsWith(_pkg)) return null;
    return 'lib/${uri.substring(_pkg.length)}';
  }
  final dir = File(fromFile).parent.uri;
  final resolved = dir.resolve(uri).toFilePath();
  final root = Directory.current.uri.toFilePath();
  return resolved.startsWith(root) ? resolved.substring(root.length) : resolved;
}

/// Files reachable from [root] in a web build, without deferred imports.
Set<String> _webMainClosure(String root) {
  final seen = <String>{};
  final stack = [root];
  while (stack.isNotEmpty) {
    final file = stack.removeLast();
    if (!seen.add(file)) continue;
    final f = File(file);
    if (!f.existsSync()) continue;
    for (final m in _directive.allMatches(f.readAsStringSync())) {
      final rest = m.group(3)!;
      if (RegExp(r'\bdeferred\b').hasMatch(rest)) continue;
      var uri = m.group(2)!;
      for (final c in _conditional.allMatches(rest)) {
        if (_webConditions.contains(c.group(1))) {
          uri = c.group(2)!;
          break;
        }
      }
      final next = _resolve(file, uri);
      if (next != null) stack.add(next);
    }
  }
  return seen;
}

void main() {
  late Set<String> main;

  setUpAll(() => main = _webMainClosure('lib/main.dart'));

  test('the walker sees the HR web and the router', () {
    expect(main, contains('lib/config/routes/app_router.dart'));
    expect(
      main,
      contains('lib/features/hr/presentation/pages/hr_login_screen.dart'),
    );
    expect(
      main,
      contains('lib/config/routes/role_shells/role_shells_web.dart'),
    );
    expect(
      main,
      isNot(contains('lib/config/routes/role_shells/role_shells_direct.dart')),
    );
  });

  test('role shells and their DI are not in the web main bundle', () {
    const deferredOnly = [
      'lib/features/home/presentation/pages/main_screen.dart',
      'lib/features/admin/presentation/pages/admin_main_screen.dart',
      'lib/web/admin_desktop/admin_desktop_shell_web.dart',
      'lib/features/marketing/presentation/pages/marketing_main_screen.dart',
      'lib/features/accountant/presentation/pages/accountant_main_screen.dart',
      'lib/features/marketing_search/presentation/pages/marketing_search_screen.dart',
      'lib/config/routes/role_shells/role_dependencies.dart',
      'lib/features/private_label/private_label_injection.dart',
      'lib/features/marketing_search/presentation/bloc/marketing_search_bloc.dart',
      'lib/features/admin/presentation/bloc/manage_admins_bloc.dart',
    ];
    final leaked = deferredOnly.where(main.contains).toList();
    expect(
      leaked,
      isEmpty,
      reason: 'a normal import pulls these back into main.dart.js',
    );
  });

  test('each role shell entry is imported deferred on web', () {
    final web = File(
      'lib/config/routes/role_shells/role_shells_web.dart',
    ).readAsStringSync();
    for (final entry in [
      'admin_shell_entry',
      'delegate_shell_entry',
      'marketing_shell_entry',
      'accountant_shell_entry',
      'marketing_search_entry',
    ]) {
      expect(
        RegExp("role_shells/$entry\\.dart'\\s+deferred as").hasMatch(web),
        isTrue,
        reason: '$entry must stay a deferred import',
      );
    }
  });

  test('mobile keeps normal imports of the role shells', () {
    final io = _webMainClosure(
      'lib/config/routes/role_shells/role_shells_direct.dart',
    );
    expect(
      io,
      contains('lib/features/home/presentation/pages/main_screen.dart'),
    );
    expect(
      io,
      contains('lib/features/admin/presentation/pages/admin_main_screen.dart'),
    );
  });

  test('main.dart.js and its parts: browser revalidates, CDN keeps cache', () {
    final hosting =
        (jsonDecode(File('firebase.json').readAsStringSync())
                as Map<String, dynamic>)['hosting']
            as Map<String, dynamic>;
    final rules = (hosting['headers'] as List).cast<Map<String, dynamic>>();
    final js = rules.singleWhere((r) => r['source'] == '/main.dart.js*');
    final value = ((js['headers'] as List).single as Map)['value'] as String;
    expect(value, contains('max-age=0'));
    expect(value, contains('must-revalidate'));
    expect(value, contains('s-maxage='));
    // no-store would stop the CDN cache too (and the TAS-200 warm-up).
    expect(value, isNot(contains('no-store')));
    expect(value, isNot(contains('no-cache')));
  });
}
