import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/domain/utils/tracking_geofence_status.dart';
import 'package:delegate_app/features/tracking/presentation/widgets/delegate_tracking_card.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-764: on a phone the card overflowed by 16px once the fake-GPS shield
/// showed, and the geofence status text vanished. The card must lay out with
/// no overflow, and keep the status text visible, on phone and tablet widths,
/// with the shield, the mismatch chip, every action and a larger text scale.
///
/// TAS-765: the card is drawn in the app font (Cairo, preloaded by
/// test/flutter_test_config.dart). In the wide test font the 320dp phone at
/// 1.3x overflowed by 8px, which never happens on a device.
///
/// TAS-776: the card has no side margin of its own; the map's 16dp inset is
/// the only one, so the card is exactly screen width - 32. 716 and 744 are
/// the widths where the tablet layout now starts (it moved 32dp earlier).
const _longName = 'محمد عبد الرحمن إبراهيم السيد الشربيني';

DelegateTrackingSession _session({
  required bool mock,
  required bool mismatch,
  required bool phone,
  String name = 'Fake Delegate alpha 1',
  bool trackingOn = true,
}) {
  final now = DateTime.now();
  return DelegateTrackingSession(
    delegateId: 'seed-fake-del-alpha-1',
    delegateName: name,
    delegatePhone: phone ? '01000000001' : '',
    companyId: 'seed-fake-co-alpha',
    organizationId: 'seed-fake-hr-org',
    branchId: 'seed-fake-branch-alpha',
    branchName: 'Fake Branch Alpha',
    branchLat: 30,
    branchLng: 31,
    geofenceRadius: 300,
    isTrackingEnabled: trackingOn,
    currentStatus: TrackingStatus.insideZone,
    currentDistanceMeters: 10,
    lastLatitude: 30,
    lastLongitude: 31,
    lastUpdated: now,
    checkInTime: now.subtract(const Duration(hours: 1)),
    isMockLocationDetected: mock,
    mockDetectedAt: mock ? now.subtract(const Duration(minutes: 5)) : null,
    statusMismatch: mismatch,
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  const widths = [320.0, 360.0, 700.0, 716.0, 744.0];
  const marks = [(mock: true, mismatch: false), (mock: true, mismatch: true)];
  const actionSets = [true, false];
  const scales = [1.0, 1.3];
  // Default name with tracking on, then a long Arabic name with tracking on
  // and paused (the switch label changes width).
  const people = [
    (longName: false, trackingOn: true),
    (longName: true, trackingOn: true),
    (longName: true, trackingOn: false),
  ];

  for (final width in widths) {
    for (final m in marks) {
      for (final allActions in actionSets) {
        for (final scale in scales) {
          for (final who in people) {
            final name =
                'w=$width mock=${m.mock} mismatch=${m.mismatch} '
                'allActions=$allActions scale=$scale '
                'longName=${who.longName} trackingOn=${who.trackingOn}';
            testWidgets('no overflow, status visible ($name)', (tester) async {
              tester.view.physicalSize = Size(width, 900);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.resetPhysicalSize);
              addTearDown(tester.view.resetDevicePixelRatio);

              final session = _session(
                mock: m.mock,
                mismatch: m.mismatch,
                phone: allActions,
                name: who.longName ? _longName : 'Fake Delegate alpha 1',
                trackingOn: who.trackingOn,
              );
              // The app's own theme (Cairo, Tashil type scale, tap targets),
              // not a hand-built ThemeData (TAS-765, Grok note 1).
              final theme = AppTheme.lightTheme();
              final scheme = theme.colorScheme;
              final title = TrackingGeofenceStatus.resolve(
                session,
                scheme,
                lookupAppLocalizations(const Locale('ar')),
              ).title;

              await tester.pumpWidget(
                MaterialApp(
                  theme: theme,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 900),
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Directionality(
                      textDirection: TextDirection.rtl,
                      child: Scaffold(
                        // Same 16dp side insets as the live map
                        // (tracking_live_map_view.dart, Positioned left/right 16).
                        body: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          // TAS-730: only the app strings in Arabic; the
                          // MaterialApp locale (and its typography) stays
                          // the default one.
                          child: Builder(
                            builder: (context) => Localizations.override(
                              context: context,
                              locale: const Locale('ar'),
                              delegates: const [AppLocalizations.delegate],
                              child: DelegateTrackingCard(
                                session: session,
                                onToggleTracking: (_) {},
                                onRefreshPing: allActions ? () {} : null,
                                onClose: allActions ? () {} : null,
                                onFocusOnMap: allActions ? () {} : null,
                                onClearMockFlag: () {},
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pump();

              expect(tester.takeException(), isNull);
              // One 16dp inset per side, never two (TAS-776, Grok note 5).
              final box = find
                  .descendant(
                    of: find.byType(DelegateTrackingCard),
                    matching: find.byType(DecoratedBox),
                  )
                  .first;
              expect(tester.getSize(box).width, width - 32);
              final status = find.text(title);
              expect(status, findsOneWidget);
              // At least a few letters of the status must stay on screen.
              expect(tester.getSize(status).width, greaterThan(24));
              // The check-in time is shown whole, never cut (Grok note 1).
              final checkIn = DateFormat(
                'hh:mm a',
                'ar',
              ).format(session.checkInTime!);
              final paragraph = tester.renderObject<RenderParagraph>(
                find.text(checkIn),
              );
              expect(
                paragraph.size.width,
                greaterThanOrEqualTo(
                  paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
                ),
              );
              expect(paragraph.didExceedMaxLines, isFalse);
              // The name stays on one line and is cut with an ellipsis, never
              // hidden (TAS-765, Grok note 2).
              final nameParagraph = tester.renderObject<RenderParagraph>(
                find.text(session.delegateName),
              );
              expect(nameParagraph.maxLines, 1);
              expect(nameParagraph.overflow, TextOverflow.ellipsis);
              expect(nameParagraph.size.width, greaterThan(40));
              if (who.longName && width < 700) {
                expect(nameParagraph.didExceedMaxLines, isTrue);
              }
              expect(find.byIcon(Icons.gpp_bad_rounded), findsOneWidget);
              if (m.mismatch) {
                expect(
                  find.byKey(const ValueKey('tracking-mismatch-chip')),
                  findsOneWidget,
                );
              }
            });
          }
        }
      }
    }
  }
}
