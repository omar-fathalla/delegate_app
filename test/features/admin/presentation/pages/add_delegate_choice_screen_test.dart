// TAS-1189: «إضافة مندوب» first asks «فتح الله ماركت» or «الشركات العامة». A
// choice the company cannot use stays visible with the reason, and the
// general form gets a chain that is never the base one. Fake data only.
import 'dart:async';

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/data/add_delegate_chains.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/admin/data/company_chains.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_choice_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _fathalla = ValueKey('add_delegate_choice_fathalla');
const _general = ValueKey('add_delegate_choice_general');

Delegate _supervisor({String org = 'base'}) => Delegate(
  uid: 'seed-fake-supervisor',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Supervisor',
  fullName: 'Fake Supervisor',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: org,
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
  companyName: 'Fake Co',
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
  role: UserRole.admin,
);

AddDelegateChains _chains(List<String> joined) => AddDelegateChains.from(
  base: const BaseChain(uid: 'base', name: 'فتح الله (تجريبي)'),
  joined: [
    for (final id in joined)
      CompanyChainOption(uid: id, name: 'Chain $id', joined: true),
  ],
);

Future<void> _pump(
  WidgetTester t,
  AddDelegateChainsLoader loader, {
  Locale locale = const Locale('ar'),
  double textScale = 1,
}) async {
  WebRuntimePolicy.debugIsWebOverride = false;
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: AddDelegateChoiceScreen(
        supervisor: _supervisor(),
        debugChainsLoader: loader,
      ),
    ),
  );
}

bool _enabled(WidgetTester t, Key card) =>
    t
        .widget<InkWell>(
          find.descendant(of: find.byKey(card), matching: find.byType(InkWell)),
        )
        .onTap !=
    null;

void main() {
  tearDown(WebRuntimePolicy.debugReset);

  testWidgets('in both: general opens the form on a non-base chain', (t) async {
    await _pump(t, () async => _chains(['base', 'b', 'a']));
    await t.pumpAndSettle();
    expect(find.text('المندوب هيشتغل فين؟'), findsOneWidget);
    expect(_enabled(t, _general), isTrue);
    // Until TAS-1190 the papers are sent from the website.
    expect(_enabled(t, _fathalla), isFalse);
    expect(find.text('تقديم ورق فتح الله لسه من الموقع.'), findsOneWidget);

    await t.tap(find.byKey(_general));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final form = t.widget<AddDelegateFormScreen>(
      find.byType(AddDelegateFormScreen),
    );
    // The supervisor's own chain is the base one, so the first other chain.
    expect(form.registrationChain?.uid, 'a');
  });

  testWidgets('not in Fathalla: the card says who registers the company', (
    t,
  ) async {
    await _pump(t, () async => _chains(['a']));
    await t.pumpAndSettle();
    expect(_enabled(t, _fathalla), isFalse);
    expect(find.textContaining('شركتك لسه مش مسجلة في فتح الله'), findsOne);
    expect(_enabled(t, _general), isTrue);
  });

  for (final joined in [
    ['base'],
    <String>[],
  ]) {
    testWidgets('no other chain ($joined): general is locked', (t) async {
      await _pump(t, () async => _chains(joined));
      await t.pumpAndSettle();
      expect(_enabled(t, _general), isFalse);
      expect(
        find.textContaining('شركتك مش مشتركة في سلسلة تانية غير فتح الله'),
        findsOne,
      );
      await t.tap(find.byKey(_general));
      await t.pumpAndSettle();
      expect(find.byType(AddDelegateFormScreen), findsNothing);
    });
  }

  testWidgets('a failed load offers a retry, not «not registered»', (t) async {
    var calls = 0;
    await _pump(t, () async {
      if (calls++ == 0) throw StateError('offline');
      return _chains(['a']);
    });
    await t.pumpAndSettle();
    expect(find.text('ماقدرناش نحمّل سلاسل شركتك'), findsOneWidget);
    expect(find.byKey(_fathalla), findsNothing);
    await t.tap(find.text('إعادة المحاولة'));
    await t.pumpAndSettle();
    expect(find.byKey(_general), findsOneWidget);
  });

  testWidgets('locked cards are announced as disabled buttons', (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, () async => _chains(['base']));
    await t.pumpAndSettle();
    expect(
      t.getSemantics(find.byKey(_general)),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
    );
    handle.dispose();
  });

  testWidgets('English at 200% text on a small phone: no Arabic, no overflow', (
    t,
  ) async {
    await _pump(
      t,
      () async => _chains(['base']),
      locale: const Locale('en'),
      textScale: 2,
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Where will the delegate work?'), findsOneWidget);
    expect(find.textContaining(RegExp('[\u0600-\u06FF]')), findsNothing);
  });
}
