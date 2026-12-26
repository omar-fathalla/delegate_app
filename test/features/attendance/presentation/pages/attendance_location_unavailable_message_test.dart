import 'package:delegate_app/features/attendance/presentation/attendance_location_fetcher.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:delegate_app/features/attendance/presentation/widgets/location_help_card.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-794: when the zone check cannot read the position, the card line
/// names the cause. Only GPS off says «فعّل GPS».
void main() {
  for (final AppLocalizations l10n in [
    AppLocalizationsAr(),
    AppLocalizationsEn(),
  ]) {
    group(l10n.localeName, () {
      String m(LocationFailureKind? kind, [LocationFetchFailure? f]) =>
          attendanceLocationUnavailableMessage(l10n, kind, f);

      test('GPS off: turn on GPS', () {
        expect(m(LocationFailureKind.serviceOff), l10n.attLocationUnavailable);
      });

      test('permission refused: the permission message, not GPS', () {
        expect(
          m(LocationFailureKind.permissionDenied),
          l10n.locationPermissionDenied2,
        );
        expect(
          m(LocationFailureKind.permissionDeniedForever),
          l10n.locationPermissionDeniedForever,
        );
        expect(
          m(LocationFailureKind.permissionDenied),
          isNot(l10n.attLocationUnavailable),
        );
      });

      test('no fix / weak signal: the fetcher message', () {
        expect(m(LocationFailureKind.noFix), l10n.locationTimeout);
        expect(
          m(
            LocationFailureKind.weakSignal,
            const LocationFetchFailure(LocationFetchFailureReason.weakSignal),
          ),
          l10n.locationWeakSignal,
        );
      });

      // TAS-1082: no GPS consent is not «could not find you».
      test('no GPS consent: the paused-consent message', () {
        expect(
          m(LocationFailureKind.consentMissing),
          l10n.employeeConsentGpsPaused,
        );
        expect(
          m(LocationFailureKind.consentMissing),
          isNot(l10n.attLocationUnknown),
        );
      });

      test('other errors, mock location, web: neutral, no GPS advice', () {
        expect(m(LocationFailureKind.error), l10n.attLocationUnknown);
        expect(m(null), l10n.attLocationUnknown);
        expect(l10n.attLocationUnknown, isNot(contains('GPS')));
      });
    });
  }
}
