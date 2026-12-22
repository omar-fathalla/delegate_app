// TAS-1115: «مرتبي» is its own menu entry, for delegate tokens only.
import 'package:delegate_app/features/home/presentation/pages/main_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../hr/domain/services/payroll_fixtures.dart';

class _Pushes extends NavigatorObserver {
  int count = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => count++;
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ar'));

  List<String> values(UserRole role, {bool hasManyChains = false}) => [
    for (final e in delegateMenuEntries(
      role: role,
      l10n: l10n,
      hasManyChains: hasManyChains,
    ))
      e.$1,
  ];

  test('delegate: right after the profile, the rest as before', () {
    expect(values(UserRole.delegate, hasManyChains: true), [
      'profile',
      'salary',
      'help_videos',
      'tasks',
      // No fines catalog for the delegate (TAS-1117).
      'penalties',
      'org_switch',
      'settings',
      'logout',
    ]);
    final entry = delegateMenuEntries(
      role: UserRole.delegate,
      l10n: l10n,
      hasManyChains: false,
    ).firstWhere((e) => e.$1 == 'salary');
    expect(entry.$4, 'مرتبي');
  });

  test('hidden from every other role', () {
    for (final role in UserRole.values) {
      if (role == UserRole.delegate) continue;
      expect(values(role), isNot(contains('salary')), reason: role.name);
    }
  });

  testWidgets('opens for a delegate, nothing for another role', (tester) async {
    final pushes = _Pushes();
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorObservers: [pushes],
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final before = pushes.count;
    openMySalary(context, fakePayrollDelegate(role: UserRole.hr));
    expect(pushes.count, before);
    openMySalary(context, fakePayrollDelegate());
    expect(pushes.count, before + 1);
  });
}
