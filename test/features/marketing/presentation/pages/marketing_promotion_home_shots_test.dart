// TAS-1059: the promotion home in Arabic / English, light / dark, and on
// narrow phones with text x1.3 and x2.0. Asserts no overflow; with
//   --dart-define=PROMO_HOME_SHOTS=/absolute/output/dir
// it also writes PNGs for the before / after screenshots on Linear.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_promotion_home_screen.dart';
import 'package:delegate_app/features/private_label/data/datasources/private_label_permissions_remote_data_source.dart';
import 'package:delegate_app/features/private_label/domain/entities/private_label_permissions.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotsDir = String.fromEnvironment('PROMO_HOME_SHOTS');

class _MockPermissions extends Mock
    implements PrivateLabelPermissionsRemoteDataSource {}

DelegateModel _promo() => DelegateModel(
  uid: 'seed-fake-promo-tas1059',
  firstName: 'أسامة',
  middleName: 'م',
  lastName: 'تجريبي',
  fullName: 'أسامة تجريبي',
  nationalityID: '00000000000000',
  motherName: 'Mother',
  city: 'Cairo',
  phoneNumber: '+201000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990, 1, 1),
  organizationUID: 'org-fake',
  companyUID: 'comp-fake',
  organizationName: 'Fake Org',
  companyName: 'Fake Comp',
  status: DelegateStatus.active,
  delegatePublicId: 'pub-fake',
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
  role: UserRole.marketingPromotion,
);

Future<void> _iconFont() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  final mi = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (root != null && mi.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(mi.readAsBytesSync())));
    await loader.load();
  }
}

final _shotKey = GlobalKey();

void main() {
  setUpAll(_iconFont);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final ds = _MockPermissions();
    when(() => ds.streamUserPermissions(any())).thenAnswer(
      (_) => Stream<PrivateLabelPermissions?>.value(
        const PrivateLabelPermissions(
          userId: 'seed-fake-promo-tas1059',
          canCapture: true,
          canViewReports: true,
          canReviewAudit: true,
        ),
      ),
    );
    if (di.sl.isRegistered<PrivateLabelPermissionsRemoteDataSource>()) {
      di.sl.unregister<PrivateLabelPermissionsRemoteDataSource>();
    }
    di.sl.registerSingleton<PrivateLabelPermissionsRemoteDataSource>(ds);
  });

  tearDown(() {
    if (di.sl.isRegistered<PrivateLabelPermissionsRemoteDataSource>()) {
      di.sl.unregister<PrivateLabelPermissionsRemoteDataSource>();
    }
  });

  for (final c in [
    ('ar', Brightness.light, 412.0, 1.0),
    ('en', Brightness.light, 412.0, 1.0),
    ('ar', Brightness.dark, 412.0, 1.0),
    ('en', Brightness.dark, 412.0, 1.0),
    ('ar', Brightness.light, 360.0, 1.3),
    ('en', Brightness.light, 320.0, 1.3),
    ('ar', Brightness.light, 360.0, 2.0),
  ]) {
    final (lang, brightness, width, scale) = c;
    final name = 'promo-home-$lang-${brightness.name}-${width.toInt()}-x$scale';
    testWidgets('$name renders without overflow', (t) async {
      t.view.physicalSize = Size(width, scale > 1.5 ? 2600 : 1500);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      const seed = Color(0xFF6750A4);
      await t.pumpWidget(
        RepaintBoundary(
          key: _shotKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: brightness == Brightness.light
                ? AppTheme.lightTheme(seed)
                : AppTheme.darkTheme(seed),
            locale: Locale(lang),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: MarketingPromotionHomeScreen(
                delegate: _promo(),
                firestore: FakeFirebaseFirestore(),
                onNavigateTab: (_) {},
              ),
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      if (_shotsDir.isEmpty) return;
      await t.runAsync(() async {
        final boundary =
            _shotKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$_shotsDir/$name.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    });
  }
}
