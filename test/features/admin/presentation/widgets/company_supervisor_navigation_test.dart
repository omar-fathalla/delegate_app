import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/navigation.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/universal_app_header.dart';
import 'package:delegate_app/features/admin/presentation/widgets/company_supervisor_navigation.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-657: the company supervisor's header and menu match the delegate's:
/// ☰ at the start (right in RTL) opens a modal navigation rail, the bell
/// stays at the end, no photo, the name with «مشرف الشركة» under it.
Delegate _person(UserRole role) => Delegate(
  uid: 'seed-fake-supervisor-x',
  firstName: 'مشرف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مشرف تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000005',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Fake Org',
  companyUID: 'co',
  companyName: 'Fake Co',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  version: 1,
  documents: const [],
  role: role,
);

void main() {
  final l10n = AppLocalizationsAr();
  final supervisor = _person(UserRole.admin);

  group('who gets the drawer', () {
    test('only UserRole.admin (not the other company-shell roles)', () {
      expect(usesSupervisorDrawer(supervisor), isTrue);
      for (final role in [
        UserRole.hr,
        UserRole.accountant,
        UserRole.superAdmin,
        UserRole.technicalSupport,
        UserRole.organizationAdmin,
        UserRole.branchesMarketingManager,
      ]) {
        expect(usesSupervisorDrawer(_person(role)), isFalse, reason: '$role');
      }
    });
  });

  group('menu entries', () {
    final values = companySupervisorMenuEntries(
      delegate: supervisor,
      l10n: l10n,
    ).map((e) => e.value).toList();

    test('profile first; penalties, logout, settings last (AGENTS.md)', () {
      expect(values.first, 'profile');
      expect(values.sublist(values.length - 3), [
        'penalties_management',
        'logout',
        'settings',
      ]);
    });

    test('«شرح التطبيق» under the profile, with its new count (TAS-1106)', () {
      expect(values[1], 'help_videos');
      SupervisorMenuEntry help(int n) => companySupervisorMenuEntries(
        delegate: supervisor,
        l10n: l10n,
        newHelpVideos: n,
      ).firstWhere((e) => e.value == 'help_videos');
      expect(help(0).badge, isNull);
      expect(help(2).badge, 2);
    });

    test('no entry repeats a bottom tab (Grok TAS-657 note 4)', () {
      expect(values, isNot(contains('hr_attendance')));
      expect(values, isNot(contains('leaves_and_excuses')));
    });

    test('keeps the old popup values for the supervisor', () {
      for (final v in [
        'delegate_tracking',
        'monthly_payroll',
        'device_unbind_requests',
        'field_photos',
        'tasks',
      ]) {
        expect(values, contains(v), reason: v);
      }
      expect(values.toSet().length, values.length, reason: 'no duplicates');
    });

    test('TAS-1129: merged screens have one entry each', () {
      expect(values, isNot(contains('delegate_subscriptions')));
      expect(values, isNot(contains('anti_fraud')));
      expect(values, contains('device_unbind_requests'));
      expect(
        companySupervisorTabs(
          l10n,
          pendingLeaves: 1,
          pendingSubscriptions: 2,
        ).last.badge,
        3,
      );
    });

    test('TAS-1130: «نظام الصور» and «سجل الحضور» have one entry each', () {
      expect(values, isNot(contains('supervisor_photo_permissions')));
      expect(values, isNot(contains('attendance_adjustments')));
      expect(
        companySupervisorMenuEntries(
          delegate: supervisor,
          l10n: l10n,
        ).firstWhere((e) => e.value == 'field_photos').label,
        l10n.supervisorPhotosTitle,
      );
      expect(
        companySupervisorTabs(l10n)[2].label,
        l10n.supervisorAttendanceLog,
      );
    });

    test('no fines catalog for the company supervisor (TAS-1117)', () {
      expect(values, isNot(contains('penalty_rules_catalog')));
      expect(values, contains('penalties_management'));
    });

    test('pending counts: badge only when above 0', () {
      SupervisorMenuEntry unbind(int n) => companySupervisorMenuEntries(
        delegate: supervisor,
        l10n: l10n,
        pendingUnbinds: n,
      ).firstWhere((e) => e.value == 'device_unbind_requests');
      expect(unbind(0).badge, isNull);
      expect(unbind(3).badge, 3);
      expect(companySupervisorTabs(l10n, pendingLeaves: 2).last.badge, 2);
      expect(companySupervisorTabs(l10n).last.badge, isNull);
    });
  });

  group('header and rail at 360dp RTL', () {
    Future<List<String>> pump(WidgetTester t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final selected = <String>[];
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Builder(
            builder: (context) {
              final l = AppLocalizations.of(context)!;
              final tabs = companySupervisorTabs(l, pendingLeaves: 4);
              final entries = companySupervisorMenuEntries(
                delegate: supervisor,
                l10n: l,
                pendingUnbinds: 2,
              );
              return Scaffold(
                appBar: UniversalAppHeader(
                  delegate: supervisor,
                  showActiveOrganization: false,
                  useDrawer: true,
                  menuItems: const [],
                  onMenuSelected: selected.add,
                  extraActions: [
                    IconButton(
                      key: const Key('bell'),
                      icon: const Icon(Symbols.notifications_rounded),
                      onPressed: () {},
                    ),
                  ],
                  firestore: FakeFirebaseFirestore(),
                ),
                drawer: ModalNavigationRail(
                  primary: tabs,
                  secondary: [for (final e in entries) e.destination],
                  selectedIndex: 0,
                  onDestinationSelected: (i) {
                    if (i >= tabs.length) {
                      selected.add(entries[i - tabs.length].value);
                    }
                  },
                ),
              );
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      return selected;
    }

    testWidgets('☰ on the right, bell on the left, no photo, role label', (
      t,
    ) async {
      await pump(t);
      expect(find.byType(AppAvatar), findsNothing);
      expect(find.text('مشرف تجريبي'), findsOneWidget);
      expect(find.text('مشرف الشركة'), findsOneWidget);
      final menu = t.getCenter(find.byIcon(Symbols.menu_rounded));
      final bell = t.getCenter(find.byKey(const Key('bell')));
      // RTL: the leading menu is at the right edge, the bell at the left.
      expect(menu.dx, greaterThan(300));
      expect(bell.dx, lessThan(60));
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('the rail lists the entries with badges and sends values', (
      t,
    ) async {
      final selected = await pump(t);
      await t.tap(find.byIcon(Symbols.menu_rounded));
      await t.pumpAndSettle();
      expect(find.byType(ModalNavigationRail), findsOneWidget);
      expect(find.text('4'), findsOneWidget, reason: 'leaves on «الطلبات»');
      expect(find.text('2'), findsOneWidget, reason: 'device unbinds');
      await t.scrollUntilVisible(
        find.text('مسير الرواتب والعمولات'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await t.tap(find.text('مسير الرواتب والعمولات'));
      await t.pumpAndSettle();
      expect(selected, ['monthly_payroll']);
      expect(t.takeException(), isNull);
    });

    // TAS-657: the system back closes the open rail and keeps the app.
    testWidgets('back closes the rail, the page stays', (t) async {
      await pump(t);
      await t.tap(find.byIcon(Symbols.menu_rounded));
      await t.pumpAndSettle();
      expect(find.byType(ModalNavigationRail), findsOneWidget);
      final handled = await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(handled, isTrue, reason: 'the app handled back itself');
      expect(find.byType(ModalNavigationRail), findsNothing);
      expect(find.text('مشرف الشركة'), findsOneWidget);
    });
  });
}
