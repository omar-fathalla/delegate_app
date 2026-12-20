import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/private_label/domain/entities/private_label_permissions.dart';
import 'package:delegate_app/features/private_label/data/datasources/private_label_permissions_remote_data_source.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_promotion_home_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/injection_container.dart' as di;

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

class MockPermissionsDataSource extends Mock
    implements PrivateLabelPermissionsRemoteDataSource {}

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
  late MockPermissionsDataSource mockPermissionsDataSource;
  late StreamController<PrivateLabelPermissions?> streamController;
  late FakeFirebaseFirestore fakeFirestore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeFirestore = FakeFirebaseFirestore();
    mockPermissionsDataSource = MockPermissionsDataSource();
    streamController = StreamController<PrivateLabelPermissions?>.broadcast();

    when(
      () => mockPermissionsDataSource.streamUserPermissions(any()),
    ).thenAnswer((_) => streamController.stream);

    if (di.sl.isRegistered<PrivateLabelPermissionsRemoteDataSource>()) {
      di.sl.unregister<PrivateLabelPermissionsRemoteDataSource>();
    }
    di.sl.registerSingleton<PrivateLabelPermissionsRemoteDataSource>(
      mockPermissionsDataSource,
    );
  });

  tearDown(() async {
    await streamController.close();
    if (di.sl.isRegistered<PrivateLabelPermissionsRemoteDataSource>()) {
      di.sl.unregister<PrivateLabelPermissionsRemoteDataSource>();
    }
  });

  testWidgets(
    'MarketingPromotionHomeScreen renders clean shortcut card to Private Label tab and triggers onNavigateTab(3)',
    (tester) async {
      final delegate = _createPromoDelegate();
      int? navigatedTab;

      await tester.pumpWidget(
        _buildTestApp(
          MarketingPromotionHomeScreen(
            delegate: delegate,
            firestore: fakeFirestore,
            onNavigateTab: (tabIndex) {
              navigatedTab = tabIndex;
            },
          ),
        ),
      );
      await tester.pump();

      // Verify Welcome Duties banner
      expect(find.text('متابعة تقارير الصور الميدانية'), findsOneWidget);

      // Verify Live Pulse is visible
      expect(find.text('المؤشرات والنبض اللحظي'), findsOneWidget);

      // Initially without permissions, shortcut card is not shown
      expect(find.text('مركز العلامة الخاصة'), findsNothing);

      // Emit private label permissions
      streamController.add(
        const PrivateLabelPermissions(
          userId: 'promo123',
          canCapture: true,
          canReviewAudit: true,
        ),
      );
      await tester.pump(Duration.zero);
      await tester.pump();

      // Verify shortcut card appears
      expect(find.text('مركز العلامة الخاصة'), findsOneWidget);
      expect(find.text('Private Label'), findsOneWidget);
      expect(find.text('فتح'), findsOneWidget);

      // Tap on the shortcut card to navigate
      await tester.tap(find.text('مركز العلامة الخاصة'));
      await tester.pump();

      // Verify onNavigateTab was called with 3 (the Private Label tab index)
      expect(navigatedTab, equals(3));
    },
  );

  // TAS-937: on a 320dp phone with the font at 130% the title row of the
  // «Private Label Hub» card overflowed by ~95px. The «Private Label» chip
  // now drops under the title, and the title is shown whole.
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final (width, scale) in const [
      (320.0, 1.0),
      (320.0, 1.3),
      (360.0, 1.0),
      (360.0, 1.3),
    ]) {
      for (final pinned in [false, true]) {
        testWidgets(
          'TAS-937: shortcut card fits at ${width.toInt()}dp x$scale '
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
            streamController.add(
              const PrivateLabelPermissions(
                userId: 'promo123',
                canCapture: true,
                canReviewAudit: true,
              ),
            );
            await tester.pump(Duration.zero);
            await tester.pump();

            final title = locale.languageCode == 'ar'
                ? 'مركز العلامة الخاصة'
                : 'Private Label Hub';
            // The card is drawn (the test would pass without it otherwise).
            expect(find.text(title), findsOneWidget);
            expect(find.text('Private Label'), findsOneWidget);
            expect(tester.takeException(), isNull);
            final paragraph = tester.renderObject<RenderParagraph>(
              find.text(title),
            );
            expect(paragraph.didExceedMaxLines, isFalse);
            final screen = tester.getRect(find.byType(Scaffold));
            for (final f in [find.text(title), find.text('Private Label')]) {
              final r = tester.getRect(f);
              expect(r.left, greaterThanOrEqualTo(screen.left));
              expect(r.right, lessThanOrEqualTo(screen.right));
            }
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

    // Each permissions event calls setState on the screen and rebuilds it.
    for (var i = 0; i < 3; i++) {
      streamController.add(
        PrivateLabelPermissions(
          userId: 'promo123',
          canCapture: i.isEven,
          canReviewAudit: true,
        ),
      );
      await tester.pump(Duration.zero);
      await tester.pump();
    }

    expect(
      countingFirestore.photoPermissionQueries,
      1,
      reason: 'rebuilds must reuse the subscribed stream',
    );
  });
}
