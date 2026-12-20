import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/presentation/widgets/delegate_tracking_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-624 (rule TAS-384): the icon buttons on the tracking card are
/// IconButton.filled, so their fill is colorScheme.primary (not the faded
/// primaryContainer override they had) in light and dark.
DelegateTrackingSession _session({bool mock = false}) {
  final now = DateTime.now();
  return DelegateTrackingSession(
    delegateId: 'seed-fake-del-alpha-1',
    delegateName: 'Fake Delegate alpha 1',
    delegatePhone: '01000000001',
    companyId: 'seed-fake-co-alpha',
    organizationId: 'seed-fake-hr-org',
    branchId: 'seed-fake-branch-alpha',
    branchName: 'Fake Branch Alpha',
    branchLat: 30,
    branchLng: 31,
    geofenceRadius: 100,
    isTrackingEnabled: true,
    currentStatus: TrackingStatus.values.first,
    currentDistanceMeters: 10,
    lastLatitude: 30,
    lastLongitude: 31,
    lastUpdated: now,
    checkInTime: now.subtract(const Duration(hours: 1)),
    isMockLocationDetected: mock,
    mockDetectedAt: mock ? now.subtract(const Duration(minutes: 5)) : null,
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  for (final brightness in Brightness.values) {
    testWidgets('card icon buttons are primary ($brightness)', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF6750A4),
        brightness: brightness,
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(colorScheme: scheme),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: DelegateTrackingCard(
                  session: _session(),
                  onToggleTracking: (_) {},
                  onRefreshPing: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      for (final tip in ['اتصال هاتفي', 'واتساب', 'تحديث الإشارة']) {
        final material = tester.widget<Material>(
          find
              .descendant(
                of: find
                    .ancestor(
                      of: find.byTooltip(tip),
                      matching: find.byType(IconButton),
                    )
                    .first,
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, scheme.primary, reason: tip);
      }
    });
  }

  // TAS-529: the fake-GPS badge clears the flag after a confirm, and only
  // when the screen passes the action (not for an organization admin).
  Future<void> pumpCard(WidgetTester tester, {VoidCallback? onClear}) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: DelegateTrackingCard(
                session: _session(mock: true),
                onToggleTracking: (_) {},
                onClearMockFlag: onClear,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('fake-GPS badge clears the flag after confirm', (tester) async {
    var cleared = 0;
    await pumpCard(tester, onClear: () => cleared++);
    await tester.tap(find.byIcon(Icons.gpp_bad_rounded));
    await tester.pumpAndSettle();
    expect(find.text('تشيل علامة الموقع الوهمي؟'), findsOneWidget);
    await tester.tap(find.text('شيل العلامة'));
    await tester.pumpAndSettle();
    expect(cleared, 1);
  });

  testWidgets('fake-GPS badge has no action without onClearMockFlag', (
    tester,
  ) async {
    await pumpCard(tester);
    await tester.tap(find.byIcon(Icons.gpp_bad_rounded));
    await tester.pumpAndSettle();
    expect(find.text('تشيل علامة الموقع الوهمي؟'), findsNothing);
  });
}
