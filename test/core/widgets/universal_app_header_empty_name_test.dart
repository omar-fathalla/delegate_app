import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/widgets/universal_app_header.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-998: a marketing account with no name (seed-fake-tas854-mk) must not
/// show a made-up name or Arabic text in the English header. The name falls
/// back to l10n `defaultUserName` («مستخدم» / User) and the role is shown.
void main() {
  final arabic = RegExp(r'[؀-ۿ]');

  Delegate noName({String fullName = ''}) => Delegate(
    uid: 'seed-fake-tas998-mk',
    firstName: '',
    middleName: '',
    lastName: '',
    fullName: fullName,
    nationalityID: '',
    motherName: '',
    city: '',
    phoneNumber: '01500000010',
    gender: DelegateGender.male,
    position: DelegatePosition.supervisor,
    paymentAmount: 0,
    birthDate: DateTime(1990),
    organizationUID: 'org',
    organizationName: 'Fake Org',
    companyUID: 'co',
    companyName: 'Fake Co',
    status: DelegateStatus.approved,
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
    role: UserRole.marketing,
  );

  Future<List<String>> headerTexts(
    WidgetTester t,
    String lang,
    Delegate delegate, {
    bool menuHasNews = false,
  }) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            appBar: UniversalAppHeader(
              delegate: delegate,
              menuItems: const [],
              onMenuSelected: (_) {},
              useDrawer: true,
              menuHasNews: menuHasNews,
              firestore: FakeFirebaseFirestore(),
            ),
            drawer: const Drawer(),
          ),
        ),
      ],
    );
    await t.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.lightTheme(),
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        routerConfig: router,
      ),
    );
    await t.pumpAndSettle();
    return t
        .widgetList<Text>(
          find.descendant(
            of: find.byType(UniversalAppHeader),
            matching: find.byType(Text),
          ),
        )
        .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
        .toList();
  }

  testWidgets('English: User and the role, no Arabic letters', (t) async {
    final texts = await headerTexts(t, 'en', noName());
    expect(texts, containsAll(['User', 'Marketing']));
    expect(texts, isNot(contains('Admin')));
    for (final text in texts) {
      expect(arabic.hasMatch(text), isFalse, reason: text);
    }
  });

  testWidgets('Arabic: «مستخدم» as before, and the role', (t) async {
    final texts = await headerTexts(t, 'ar', noName());
    expect(texts, containsAll(['مستخدم', 'تسويق']));
    expect(texts, isNot(contains('Admin')));
  });

  testWidgets('a name, when present, is shown unchanged', (t) async {
    final texts = await headerTexts(t, 'en', noName(fullName: 'Mona Adel'));
    expect(texts, contains('Mona Adel'));
    expect(texts, isNot(contains('User')));
  });

  testWidgets('red dot on the menu button only when it has news (TAS-1106)', (
    t,
  ) async {
    for (final news in [false, true]) {
      await headerTexts(t, 'ar', noName(), menuHasNews: news);
      final badge = t.widget<Badge>(
        find.byKey(const ValueKey('menuNewsBadge')),
      );
      expect(badge.isLabelVisible, news);
    }
  });

  test('resolveDisplayName keeps «مستخدم» as its default fallback', () {
    expect(UniversalAppHeader.resolveDisplayName(noName(), null), 'مستخدم');
    expect(
      UniversalAppHeader.resolveDisplayName(noName(), null, fallback: 'User'),
      'User',
    );
  });
}
