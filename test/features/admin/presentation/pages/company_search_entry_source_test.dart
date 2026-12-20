// TAS-979: company search had no reachable mobile entry for the super admin
// and the chain admin, and the only button used `Navigator.pushNamed` on a
// `MaterialApp.router` app (no route table), so it never opened.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no Navigator.pushNamed to the company search route in lib/', () {
    final hits = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where(
          (f) => RegExp(
            r"pushNamed\([^)]*'/admin/company-search'",
          ).hasMatch(f.readAsStringSync()),
        )
        .map((f) => f.path)
        .toList();
    expect(hits, isEmpty);
  });

  test('super admin dashboard has a company search action via go_router', () {
    final src = File(
      'lib/features/admin/presentation/pages/super_admin_dashboard_screen.dart',
    ).readAsStringSync();
    expect(src, contains("Key('super_admin_company_search')"));
    expect(src, contains("context.push('/admin/company-search')"));
  });

  test('chain admin home has a company search item scoped to its chain', () {
    final src = File(
      'lib/features/admin/presentation/pages/admin_home_screen.dart',
    ).readAsStringSync();
    expect(src, contains("Key('admin_quick_company_search')"));
    // Whitespace-insensitive: dart format decides where the call breaks.
    expect(src, matches(RegExp(r"context\.push\(\s*'/admin/company-search',")));
    expect(src, contains('extra: adminDelegate.organizationUID'));
  });

  test('the go_router table still declares /admin/company-search', () {
    final src = File('lib/config/routes/app_router.dart').readAsStringSync();
    expect(src, contains("path: '/admin/company-search'"));
    expect(
      src,
      contains('CompanySearchScreen(organizationUID: organizationUID)'),
    );
  });
}
