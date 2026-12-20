// TAS-966: the «دليل المهام والمسؤوليات» card on /hr/home. Icon circles are
// primary + onPrimary (TAS-384), the description takes its size from the
// theme (no hand-written fontSize), and switching the role never leaves the
// wrong duty expanded. Fake data only.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_home_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/web/hr_system/hr_home_overview_web.dart';
import 'package:delegate_app/web/hr_system/hr_home_side_cards_web.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Delegate _delegate(UserRole role) => Delegate(
  uid: 'seed-fake-tas966-${role.name}',
  firstName: 'موظف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'موظف تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: role == UserRole.organizationAdmin ? '' : 'seed-fake-co',
  companyName: 'شركة ألفا التجريبية',
  status: DelegateStatus.approved,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

ThemeData _theme(Brightness b) => b == Brightness.light
    ? AppTheme.lightTheme(const Color(0xFF6750A4))
    : AppTheme.darkTheme(const Color(0xFF6750A4));

Future<void> _pump(
  WidgetTester t, {
  required ValueListenable<Delegate> delegate,
  Brightness brightness = Brightness.light,
}) async {
  t.view.physicalSize = const Size(1440, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: _theme(brightness),
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: kHrOverviewSideColumnWidth,
              child: ValueListenableBuilder<Delegate>(
                valueListenable: delegate,
                builder: (_, d, _) => HrHomeDutiesCard(delegate: d),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

List<AdminHomeDuty> _duties(UserRole role) =>
    adminHomeDuties(_delegate(role), isArabic: true);

void main() {
  setUp(() {
    WebRuntimePolicy.debugReset();
    WebRuntimePolicy.debugIsWebOverride = true;
  });
  tearDown(WebRuntimePolicy.debugReset);

  for (final b in Brightness.values) {
    testWidgets('icon circles are primary with an onPrimary icon (${b.name})', (
      t,
    ) async {
      await _pump(
        t,
        delegate: ValueNotifier(_delegate(UserRole.admin)),
        brightness: b,
      );
      final cs = _theme(b).colorScheme;
      final duties = _duties(UserRole.admin);
      expect(duties, hasLength(4));
      for (var i = 0; i < duties.length; i++) {
        final circle = find.byKey(ValueKey('hr_home_duty_icon_admin_$i'));
        expect(circle, findsOneWidget);
        final deco = t.widget<Container>(circle).decoration! as BoxDecoration;
        expect(deco.shape, BoxShape.circle);
        expect(deco.color, cs.primary, reason: 'duty $i circle');
        final icon = t.widget<Icon>(
          find.descendant(of: circle, matching: find.byType(Icon)),
        );
        expect(icon.icon, duties[i].icon);
        expect(icon.color, cs.onPrimary, reason: 'duty $i icon');
      }
    });
  }

  testWidgets('the description uses textTheme.bodyMedium, no hand fontSize', (
    t,
  ) async {
    await _pump(t, delegate: ValueNotifier(_delegate(UserRole.admin)));
    await t.tap(find.byKey(const ValueKey('hr_home_duty_admin_0')));
    await t.pumpAndSettle();
    final desc = _duties(UserRole.admin).first.desc;
    final text = t.widget<Text>(find.text(desc));
    final theme = Theme.of(t.element(find.text(desc)));
    final body = theme.textTheme.bodyMedium!;
    expect(text.style?.fontSize, body.fontSize);
    expect(text.style?.fontFamily, body.fontFamily);
    expect(text.style?.height, 1.55);
    expect(text.style?.color, theme.colorScheme.onSurfaceVariant);
  });

  testWidgets(
    'switching the role (4 duties -> 3) leaves no wrong duty expanded',
    (t) async {
      final delegate = ValueNotifier(_delegate(UserRole.admin));
      addTearDown(delegate.dispose);
      await _pump(t, delegate: delegate);
      final staff = _duties(UserRole.admin);
      final org = _duties(UserRole.organizationAdmin);
      expect(staff, hasLength(4));
      expect(org, hasLength(3));

      await t.tap(find.byKey(const ValueKey('hr_home_duty_admin_0')));
      await t.pumpAndSettle();
      expect(find.text(staff.first.desc), findsOneWidget);

      delegate.value = _delegate(UserRole.organizationAdmin);
      await t.pumpAndSettle();

      expect(find.byType(ExpansionTile), findsNWidgets(3));
      expect(find.text(staff.first.desc), findsNothing);
      for (final d in org) {
        expect(
          find.text(d.desc),
          findsNothing,
          reason: 'no org duty opens by itself: "${d.title}"',
        );
      }
      expect(
        find.byKey(const ValueKey('hr_home_duty_organizationAdmin_0')),
        findsOneWidget,
      );
    },
  );
}
