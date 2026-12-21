// TAS-854: when the add-branch sheet fails to load synchronously (here: no
// FirebaseFirestore registered, so `di.sl` throws inside `initState`), it shows
// the localized error with a retry button instead of crashing on
// `AppLocalizations.of` during `initState`.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:delegate_app/core/services/firestore_client_health.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _DeadFirestore extends Mock implements FirebaseFirestore {}

Future<void> _pump(WidgetTester t, Locale locale) async {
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
          userId: 'seed-fake-tas854-user',
          organizationId: 'org-x',
          currentFavorites: const [],
          onBranchSelected: (_) {},
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  setUp(() {
    BranchesSessionCache.invalidate();
    if (sl.isRegistered<FirebaseFirestore>()) {
      sl.unregister<FirebaseFirestore>();
    }
  });

  testWidgets('English: a sync load failure shows the English error', (
    t,
  ) async {
    await _pump(t, const Locale('en'));
    expect(t.takeException(), isNull);
    expect(find.text("Couldn't load branches"), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('Arabic: a sync load failure shows the Arabic error', (t) async {
    await _pump(t, const Locale('ar'));
    expect(t.takeException(), isNull);
    expect(find.text('فشل في جلب الفروع'), findsOneWidget);
  });

  // TAS-916: when the Firestore web client died, the sheet shows the reload
  // message in the app language; a generic failure keeps its own message.
  group('dead Firestore client', () {
    setUp(() {
      final firestore = _DeadFirestore();
      when(() => firestore.collection(any())).thenThrow(
        Exception(
          'FIRESTORE INTERNAL ASSERTION FAILED: Unexpected state (ID: ca9)',
        ),
      );
      sl.registerSingleton<FirebaseFirestore>(firestore);
      FirestoreClientHealth.debugIsWebOverride = true;
    });
    tearDown(() {
      sl.unregister<FirebaseFirestore>();
      FirestoreClientHealth.debugIsWebOverride = null;
      FirestoreClientHealth.debugReset();
    });

    testWidgets('English: the reload message is English', (t) async {
      await _pump(t, const Locale('en'));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('Connection error – reload the page'), findsOneWidget);
      expect(find.text("Couldn't load branches"), findsNothing);
      // Retrying a dead client fails again; the sheet offers the reload.
      expect(find.text('Reload page'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('mobile: no reload message, the generic error and retry', (
      t,
    ) async {
      FirestoreClientHealth.debugIsWebOverride = false;
      await _pump(t, const Locale('en'));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text("Couldn't load branches"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Connection error – reload the page'), findsNothing);
    });

    testWidgets('Arabic: the reload message is the same Arabic text', (
      t,
    ) async {
      await _pump(t, const Locale('ar'));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(
        find.text('حدث خطأ في الاتصال – أعد تحميل الصفحة'),
        findsOneWidget,
      );
    });
  });
}
