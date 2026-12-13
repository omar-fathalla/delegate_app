// TAS-900: the promo card on the admin home (mobile, and the same widget on
// the web desktop home, admin_desktop_home_web.dart) lists the four chains
// in the app language, in the order it always showed, without Fathalla.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_home_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _sup = Delegate(
  uid: 'seed-fake-tas900-sup',
  firstName: 'Fake',
  middleName: '',
  lastName: '',
  fullName: 'Fake Supervisor',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: '',
  companyUID: 'seed-fake-tas900-co',
  companyName: 'Fake Co',
  status: DelegateStatus.active,
  delegatePublicId: 'X',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 't',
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

Future<List<String>> _chainLabels(WidgetTester t, Locale locale) async {
  t.view.physicalSize = const Size(1000, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: AdminHomePromoCard(adminDelegate: _sup),
        ),
      ),
    ),
  );
  await t.pump();
  return [
    for (final l in t.widgetList<AdminHomeInfoLabel>(
      find.byType(AdminHomeInfoLabel),
    ))
      if (l.icon == Icons.storefront_rounded) l.text,
  ];
}

void main() {
  test('the card lists Zahran, Gomla, Carrefour, Beit El Gomla', () {
    expect(adminHomePromoChains, [
      ChainKey.zahran,
      ChainKey.gomla,
      ChainKey.carrefour,
      ChainKey.beitElGomla,
    ]);
  });

  testWidgets('English: four chains, English, in order, no Fathalla', (
    t,
  ) async {
    final en = lookupAppLocalizations(const Locale('en'));
    final labels = await _chainLabels(t, const Locale('en'));
    expect(labels, [
      en.chainZahranMarket,
      en.chainGomlaMarket,
      en.chainCarrefour,
      en.chainBeitElGomla,
    ]);
    for (final s in labels) {
      expect(RegExp(r'[؀-ۿ]').hasMatch(s), isFalse, reason: s);
    }
    expect(labels, isNot(contains(en.chainFathallaMarket)));
  });

  testWidgets('Arabic: the same texts as before', (t) async {
    final labels = await _chainLabels(t, const Locale('ar'));
    expect(labels, ['زهران ماركت', 'جملة ماركت', 'كارفور', 'بيت الجملة']);
  });
}
