// TAS-1076: on an 800dp tablet at 200% font, the HR sidebar's pending
// counts («Device unlink requests» 8, «Leaves and excuses» 5) sat on the
// item's icon and covered the label's first letter. Labelled rows now show
// the count at the end of the row; it must never touch the icon or label.
import 'dart:io';

import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_desktop_sidebar.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Delegate _hr() => Delegate(
  uid: 'seed-fake-hr-alpha',
  firstName: 'Fake',
  middleName: '',
  lastName: 'HR',
  fullName: 'Fake HR',
  nationalityID: '__firebase_auth__:fake@example.com',
  motherName: '',
  city: '',
  phoneNumber: '01000000006',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: 'seed-fake-co-alpha',
  companyName: 'Fake Company Alpha',
  status: DelegateStatus.approved,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'system_admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.hr,
  email: 'fake@example.com',
);

void main() {
  setUp(() async {
    sl.allowReassignment = true;
    SharedPreferences.setMockInitialValues({'app_locale': 'en'});
    final prefs = await SharedPreferences.getInstance();
    if (!sl.isRegistered<SharedPreferences>()) {
      sl.registerLazySingleton<SharedPreferences>(() => prefs);
    }
    if (!sl.isRegistered<LocaleProvider>()) {
      sl.registerLazySingleton(() => LocaleProvider(sl<SharedPreferences>()));
      localeProvider = sl<LocaleProvider>();
    }
    if (!sl.isRegistered<ThemeCubit>()) {
      sl.registerLazySingleton(() => ThemeCubit(sl<SharedPreferences>()));
    }
    WebRuntimePolicy.debugReset();
    HRDesktopSidebar.debugPendingCount = (collection, _) =>
        Stream.value(collection == 'device_unbind_requests' ? 8 : 5);
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    HRDesktopSidebar.debugPendingCount = null;
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'tablet 800dp ${locale.languageCode} x$scale: counts clear of icon '
        'and label',
        (tester) async {
          WebRuntimePolicy.debugIsWebOverride = false;
          tester.view.physicalSize = const Size(800, 1280);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Row(
                  children: [
                    HRDesktopSidebar(
                      delegate: _hr(),
                      selectedIndex: 0,
                      onItemSelected: (_) {},
                      isExpanded: true,
                      onToggleExpanded: () {},
                      onOpenSettings: () {},
                      onOpenProfile: () {},
                    ),
                    const Expanded(child: SizedBox.expand()),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final sidebar = find.byType(HRDesktopSidebar);
          // No count sits on an icon in a labelled row any more.
          expect(
            find.descendant(
              of: find.descendant(of: sidebar, matching: find.byType(Badge)),
              matching: find.byType(Icon),
            ),
            findsNothing,
          );
          var checked = 0;
          for (final count in const ['8', '5']) {
            final countText = find.descendant(
              of: sidebar,
              matching: find.text(count),
            );
            if (countText.evaluate().isEmpty) continue;
            final badge = find.ancestor(
              of: countText.first,
              matching: find.byType(Badge),
            );
            expect(badge, findsOneWidget);
            final badgeRect = tester.getRect(badge);
            final row = find
                .ancestor(of: badge, matching: find.byType(Row))
                .first;
            final others = [
              ...find
                  .descendant(of: row, matching: find.byType(Icon))
                  .evaluate(),
              ...find
                  .descendant(of: row, matching: find.byType(Text))
                  .evaluate()
                  .where((e) => (e.widget as Text).data != count),
            ];
            expect(others, isNotEmpty);
            for (final e in others) {
              final rect = tester.getRect(
                find.byElementPredicate((x) => identical(x, e)),
              );
              expect(
                rect.overlaps(badgeRect),
                isFalse,
                reason: 'count $count overlaps ${e.widget}',
              );
            }
            checked++;
          }
          expect(checked, greaterThan(0), reason: 'no count was shown');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  // Same bug in the phone header menu (seen on the emulator, 360dp at
  // 200%): the leave and device rows wrapped their icon in a count Badge.
  // They now pass the count as a trailing Badge.
  test('HR header menu shows pending counts at the row end', () {
    final src = File(
      'lib/features/hr/presentation/pages/hr_main_screen.dart',
    ).readAsStringSync();
    final menu = src.substring(
      src.indexOf('PopupMenuItem<String> buildMenuItem('),
      src.indexOf("value: 'monthly_payroll'"),
    );
    expect(menu, isNot(contains('icon: _buildLeaveRequestsBadge(')));
    expect(menu, contains('trailing: _buildPendingCountBadge('));
    final devices = src.substring(
      src.indexOf("value: 'device_unbind_requests',"),
      src.indexOf("value: 'anti_fraud'"),
    );
    expect(devices, isNot(contains('icon: _buildDeviceRequestsBadge(')));
    expect(devices, contains('trailing: _buildPendingCountBadge('));
  });
}
