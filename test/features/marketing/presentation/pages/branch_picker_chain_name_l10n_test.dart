// TAS-881: the «add branch» sheet on the marketing home shows the chain name
// in the app language: the locked chain label for a regular user (with an
// English fallback when the chain has no name) and the chain dropdown for a
// super admin.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pumpSheet(
  WidgetTester t, {
  required Locale locale,
  required String organizationId,
  UserRole? role,
}) async {
  t.view.physicalSize = const Size(800, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BranchPickerBottomSheet(
          userId: 'seed-fake-tas881-user',
          organizationId: organizationId,
          userRole: role,
          currentFavorites: const [],
          onBranchSelected: (_) {},
        ),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() async {
    BranchesSessionCache.invalidate();
    firestore = FakeFirebaseFirestore();
    await firestore.collection('organizations').doc('org-carrefour').set({
      'name': 'كارفور',
    });
    await firestore.collection('organizations').doc('org-unnamed').set({
      'name': '',
    });
    await firestore.collection('branches').doc('b1').set({
      'branchName': 'كارفور المعادي',
      'organizationUID': 'org-carrefour',
    });
    if (sl.isRegistered<FirebaseFirestore>()) {
      sl.unregister<FirebaseFirestore>();
    }
    sl.registerSingleton<FirebaseFirestore>(firestore);
  });

  tearDown(() {
    BranchesSessionCache.invalidate();
    if (sl.isRegistered<FirebaseFirestore>()) {
      sl.unregister<FirebaseFirestore>();
    }
  });

  testWidgets('English: the locked chain label is «Carrefour»', (t) async {
    await _pumpSheet(
      t,
      locale: const Locale('en'),
      organizationId: 'org-carrefour',
      role: UserRole.marketingPromotion,
    );
    expect(find.text('Carrefour'), findsOneWidget);
    expect(find.text('كارفور'), findsNothing);
  });

  testWidgets('Arabic: the locked chain label stays «كارفور»', (t) async {
    await _pumpSheet(
      t,
      locale: const Locale('ar'),
      organizationId: 'org-carrefour',
      role: UserRole.marketingPromotion,
    );
    expect(find.text('كارفور'), findsOneWidget);
  });

  testWidgets('English: a chain with no name falls back to «Chain»', (t) async {
    await _pumpSheet(
      t,
      locale: const Locale('en'),
      organizationId: 'org-unnamed',
      role: UserRole.marketingPromotion,
    );
    expect(find.text('Chain'), findsOneWidget);
    expect(find.text('السلسلة'), findsNothing);
  });

  testWidgets('English: the super admin chain dropdown is in English', (
    t,
  ) async {
    await _pumpSheet(
      t,
      locale: const Locale('en'),
      organizationId: 'all',
      role: UserRole.superAdmin,
    );
    // Fathalla Market is first and selected.
    expect(find.text('Fathalla Market'), findsWidgets);
    await t.tap(find.text('Fathalla Market').first);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Carrefour'), findsWidgets);
    expect(find.text('كارفور'), findsNothing);
    expect(find.text('فتح الله ماركت'), findsNothing);
  });
}
