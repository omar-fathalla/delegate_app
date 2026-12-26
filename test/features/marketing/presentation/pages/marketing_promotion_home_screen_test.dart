import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_promotion_home_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Counts how often the live pulse query is built (TAS-90).
class _CountingFirestore extends FakeFirebaseFirestore {
  int photoPermissionQueries = 0;

  @override
  CollectionReference<Map<String, dynamic>> collectionGroup(
    String collectionPath,
  ) {
    if (collectionPath == 'photo_permissions') photoPermissionQueries++;
    return super.collectionGroup(collectionPath);
  }
}

DelegateModel _createPromoDelegate({
  String uid = 'promo123',
  String name = 'Osama Marketing Promotion',
  UserRole role = UserRole.marketingPromotion,
}) {
  return DelegateModel(
    uid: uid,
    firstName: 'Osama',
    middleName: 'M',
    lastName: 'Promotion',
    fullName: name,
    nationalityID: '12345678901234',
    motherName: 'Mother',
    city: 'Cairo',
    phoneNumber: '+201000000000',
    gender: DelegateGender.male,
    position: DelegatePosition.promoter,
    birthDate: DateTime(1990, 1, 1),
    organizationUID: 'org1',
    companyUID: 'comp1',
    organizationName: 'Test Org',
    companyName: 'Test Comp',
    status: DelegateStatus.active,
    delegatePublicId: 'pub123',
    allReceiptCodes: const [],
    createdAt: DateTime(2026, 1, 1),
    createdBy: 'superAdmin',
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
}

Widget _buildTestApp(Widget child) {
  return MaterialApp(
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar'), Locale('en')],
    locale: const Locale('ar'),
    home: Scaffold(body: child),
  );
}

void main() {
  late FakeFirebaseFirestore fakeFirestore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeFirestore = FakeFirebaseFirestore();
  });

  testWidgets(
    'MarketingPromotionHomeScreen shows the duties and the live pulse, without a Private Label card',
    (tester) async {
      final delegate = _createPromoDelegate();

      await tester.pumpWidget(
        _buildTestApp(
          MarketingPromotionHomeScreen(
            delegate: delegate,
            firestore: fakeFirestore,
            onNavigateTab: (_) {},
          ),
        ),
      );
      await tester.pump();

      // Verify Welcome Duties banner
      expect(find.text('متابعة تقارير الصور الميدانية'), findsOneWidget);

      // Verify Live Pulse is visible
      expect(find.text('المؤشرات والنبض اللحظي'), findsOneWidget);

      // TAS-1132: Private Label moved out of the app.
      expect(find.text('مركز العلامة الخاصة'), findsNothing);
      expect(find.text('Private Label'), findsNothing);
    },
  );

  // TAS-937: the home fits on a 320dp phone with the font at 130%.
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final (width, scale) in const [
      (320.0, 1.0),
      (320.0, 1.3),
      (360.0, 1.0),
      (360.0, 1.3),
    ]) {
      for (final pinned in [false, true]) {
        testWidgets(
          'TAS-937: home fits at ${width.toInt()}dp x$scale '
          '${locale.languageCode}${pinned ? ' with pinned departments' : ''}',
          (tester) async {
            SharedPreferences.setMockInitialValues({
              if (pinned)
                'pinned_photo_departments_promo123': ['Dept One', 'Dept Two'],
            });
            tester.view.physicalSize = Size(width, 1600);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            await tester.pumpWidget(
              MaterialApp(
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: const [Locale('ar'), Locale('en')],
                locale: locale,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 1600),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Scaffold(
                    body: MarketingPromotionHomeScreen(
                      delegate: _createPromoDelegate(),
                      firestore: fakeFirestore,
                      onNavigateTab: (_) {},
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('TAS-90: live pulse query is built once across rebuilds', (
    tester,
  ) async {
    final countingFirestore = _CountingFirestore();

    await tester.pumpWidget(
      _buildTestApp(
        MarketingPromotionHomeScreen(
          delegate: _createPromoDelegate(),
          firestore: countingFirestore,
          onNavigateTab: (_) {},
        ),
      ),
    );
    await tester.pump();
    expect(countingFirestore.photoPermissionQueries, 1);

    for (var i = 0; i < 3; i++) {
      tester
          .element(find.byType(MarketingPromotionHomeScreen))
          .markNeedsBuild();
      await tester.pump();
    }

    expect(
      countingFirestore.photoPermissionQueries,
      1,
      reason: 'rebuilds must reuse the subscribed stream',
    );
  });
}
