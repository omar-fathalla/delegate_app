import 'package:delegate_app/core/widgets/organization_selector_sheet.dart';
import 'package:delegate_app/features/auth/presentation/pages/delegate_phone_otp_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Chain the Patrol delegate picks when the login asks «اختر المؤسسة» (TAS-715).
///
/// The gate's seed delegate (`seed-fake-del-alpha-1`) sits in the seed chain
/// «Fake Test Organization» (`ORG_NAME` in `hr-web-fake-accounts-lib.js`) and
/// in an autoLink copy in «فتح الله (تجريبي)», so every login on tashil-dev
/// shows the organization sheet first. Same choice as the Maestro journeys
/// (`TASHIL_MAESTRO_DEV_DELEGATE_ORG`, `maestro/run-dev-user-journeys.sh`).
const String patrolDevDelegateOrganization = String.fromEnvironment(
  'PATROL_DEV_DELEGATE_ORG',
  defaultValue: 'Fake Test Organization',
);

Finder devOrganizationSelectorFinder() =>
    find.byType(OrganizationSelectorSheet);

/// The organization card whose chain name is exactly [organizationName].
Finder devOrganizationCardFinder(String organizationName) => find.ancestor(
  of: find.text(organizationName),
  matching: find.byType(OrganizationCard),
);

/// Chain names on the organization sheet, in display order.
List<String> devVisibleOrganizationNames(WidgetTester tester) => tester
    .widgetList<OrganizationCard>(find.byType(OrganizationCard))
    .map((card) => card.organizationName)
    .toList();

/// One line about what the app shows, for a login that never reached the
/// main menu (TAS-715): the sheet, dialog or OTP step in the way, and the
/// first texts on screen.
String describeDevLoginScreen(WidgetTester tester, {int maxTexts = 12}) {
  final parts = <String>[];
  if (tester.any(devOrganizationSelectorFinder())) {
    parts.add('organization sheet ${devVisibleOrganizationNames(tester)}');
  }
  if (tester.any(find.byType(DelegatePhoneOtpView))) {
    parts.add('delegate phone OTP step');
  }
  if (tester.any(find.byType(Dialog)) || tester.any(find.byType(AlertDialog))) {
    parts.add('dialog open');
  }
  final texts = tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => (t.data ?? t.textSpan?.toPlainText() ?? '').trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .take(maxTexts)
      .toList();
  parts.add('texts $texts');
  return parts.join('; ');
}
