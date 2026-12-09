import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'patrol_native_actions.dart';
import 'smoke_dev_credentials.dart';
import 'smoke_login_finders.dart';
import 'smoke_login_screen_probe.dart';
import 'smoke_login_wait.dart';

const Duration smokeLoginFieldTimeout = Duration(seconds: 45);
const Duration smokePostLoginDeadline = Duration(seconds: 180);
const Duration smokePostLoginPumpStep = Duration(milliseconds: 250);

Finder devMainMenuButtonFinder() =>
    find.bySemanticsIdentifier('tashil_main_menu_button');
Finder devProfilePhoneValueFinder() =>
    find.bySemanticsIdentifier('tashil_profile_phone_value');

Future<void> _pumpUntil(
  PatrolIntegrationTester $,
  bool Function() predicate, {
  required Duration deadline,
}) async {
  final end = DateTime.now().add(deadline);
  while (DateTime.now().isBefore(end)) {
    await $.tester.pump(smokePostLoginPumpStep);
    if (predicate()) return;
  }
  expect(predicate(), isTrue, reason: 'Patrol smoke deadline elapsed');
}

/// How often the staff login retries the iOS Save Password dismiss.
const Duration smokeSavePasswordRetryEvery = Duration(seconds: 6);
const int smokeMaxSavePasswordDismissPasses = 8;

/// Waits for the main menu after a login was submitted.
///
/// TAS-715: the main menu is checked on every pump, also while the Save
/// Password dismiss runs (`stopWhen`). [dismissSavePassword] is false for the
/// delegate login, which has no password field, so iOS never offers to save
/// one. When [organizationName] is set and the login asks «اختر المؤسسة», the
/// card of that chain is tapped. If the deadline passes, the failure says
/// what the app shows instead ([describeDevLoginScreen]).
Future<void> awaitDevMainMenuAfterLogin(
  PatrolIntegrationTester $, {
  bool dismissSavePassword = true,
  String? organizationName,
}) async {
  bool mainMenuShown() => $.tester.any(devMainMenuButtonFinder());
  final end = DateTime.now().add(smokePostLoginDeadline);
  var savePasswordDismissPasses = 0;
  DateTime? lastDismiss;
  var organizationPicked = false;
  while (DateTime.now().isBefore(end)) {
    await $.tester.pump(smokePostLoginPumpStep);
    if (mainMenuShown()) {
      await $(devMainMenuButtonFinder()).waitUntilVisible(
        timeout: smokeLoginFieldTimeout,
      );
      return;
    }
    if (organizationName != null &&
        !organizationPicked &&
        $.tester.any(devOrganizationSelectorFinder())) {
      organizationPicked = await _pickDevOrganization($, organizationName);
      continue;
    }
    final now = DateTime.now();
    if (dismissSavePassword &&
        savePasswordDismissPasses < smokeMaxSavePasswordDismissPasses &&
        (lastDismiss == null ||
            now.difference(lastDismiss) >= smokeSavePasswordRetryEvery)) {
      await patrolDismissIosSavePasswordSheet($, stopWhen: mainMenuShown);
      savePasswordDismissPasses++;
      lastDismiss = DateTime.now();
    }
  }
  expect(
    mainMenuShown(),
    isTrue,
    reason:
        'Patrol login deadline elapsed before main menu. '
        'Screen: ${describeDevLoginScreen($.tester)}',
  );
}

/// Taps the «اختر المؤسسة» card named [organizationName] (TAS-715). Fails
/// with the names on the sheet when that chain is not one of them.
Future<bool> _pickDevOrganization(
  PatrolIntegrationTester $,
  String organizationName,
) async {
  // Let the sheet finish its entrance before reading the cards.
  await $.tester.pump(const Duration(milliseconds: 600));
  final card = devOrganizationCardFinder(organizationName);
  expect(
    $.tester.any(card),
    isTrue,
    reason:
        'Organization sheet has no card «$organizationName» '
        '(set PATROL_DEV_DELEGATE_ORG). Cards: '
        '${devVisibleOrganizationNames($.tester)}',
  );
  await $(card.first).scrollTo();
  await $.tester.tap(card.first);
  await $.tester.pump(smokePostLoginPumpStep);
  return true;
}

/// Fills phone + secret on the dev login screen and submits.
Future<void> submitDevDummyLogin(
  PatrolIntegrationTester $,
  SmokeDevPatrolCredentials creds,
) async {
  expect(creds.hasSecret, isTrue, reason: 'Set PATROL_DEV_SECRET via dart-define');

  await waitForDevLoginScreenAfterSplash($);

  await tapDevLoginStaffModeAndWaitForFields($);

  final phoneField = devLoginPhoneFieldFinder();
  final secretField = devLoginStaffPasswordFieldFinder();
  expect(phoneField, findsOneWidget);
  expect(secretField, findsOneWidget);

  await $.tester.tap(phoneField);
  await $.tester.pump(smokePostLoginPumpStep);
  await $.tester.enterText(phoneField, creds.phone);
  await $.tester.pump(smokePostLoginPumpStep);

  await $.tester.tap(secretField);
  await $.tester.pump(smokePostLoginPumpStep);
  await $.tester.enterText(secretField, creds.secret);
  await $.tester.pump(smokePostLoginPumpStep);

  final submit = devLoginSubmitFinder();
  expect($.tester.any(submit), isTrue, reason: 'login_submit must be visible');
  await $(submit).scrollTo();
  await $.tester.tap(submit);
  await $.tester.pump(smokePostLoginPumpStep);

  await awaitDevMainMenuAfterLogin($);
}

/// Delegate (**مندوب**) login — setup only; no post-login journey assertions.
Future<void> submitDevDelegateDummyLogin(
  PatrolIntegrationTester $,
  SmokeDevPatrolCredentials creds,
) async {
  expect(
    creds.hasDelegateNationalId,
    isTrue,
    reason: 'Set PATROL_DEV_NATIONAL_ID for delegate Patrol setup',
  );

  // Waits for the fields of whichever mode is showing. The screen remembers
  // the last account type, so after a staff or marketing test it opens on
  // «موظف إداري» and the national ID field only appears after the switch
  // below (TAS-394).
  await waitForDevLoginScreenAfterSplash($);

  final delegateMode = devLoginDelegateModeFinder();
  if ($.tester.any(delegateMode)) {
    await $.tester.tap(delegateMode);
    await $.tester.pump(smokePostLoginPumpStep);
    await waitForDevLoginFormFieldsReady($);
  }

  final phoneField = devLoginPhoneFieldFinder();
  final nationalIdField = devLoginDelegateNationalIdFieldFinder();
  expect(phoneField, findsOneWidget);
  expect(nationalIdField, findsOneWidget);

  await $.tester.tap(phoneField);
  await $.tester.pump(smokePostLoginPumpStep);
  await $.tester.enterText(phoneField, creds.phone);
  await $.tester.pump(smokePostLoginPumpStep);

  await $.tester.tap(nationalIdField);
  await $.tester.pump(smokePostLoginPumpStep);
  await $.tester.enterText(nationalIdField, creds.nationalId);
  await $.tester.pump(smokePostLoginPumpStep);

  final submit = devLoginSubmitFinder();
  await $(submit).scrollTo();
  await $.tester.tap(submit);
  await $.tester.pump(smokePostLoginPumpStep);

  // TAS-715: no Save Password dismiss (no password field, so no iOS sheet;
  // the dismiss only spent 24 s per call), and the gate's seed delegate is in
  // two chains, so the login asks «اختر المؤسسة» first.
  await awaitDevMainMenuAfterLogin(
    $,
    dismissSavePassword: false,
    organizationName: patrolDevDelegateOrganization,
  );
}

/// Maestro-only journey assertion (profile phone + role). Patrol setup must not call this.
Future<void> verifyDevLoggedInRole(
  PatrolIntegrationTester $,
  SmokeDevPatrolCredentials creds,
) async {
  await $(devMainMenuButtonFinder()).tap();
  await $.tester.pump(smokePostLoginPumpStep);

  final profileEntry = find.text('الملف الشخصي');
  await $(profileEntry).scrollTo();
  await $(profileEntry).waitUntilVisible(timeout: smokeLoginFieldTimeout);
  await $.tester.tap(profileEntry);
  await $.tester.pump(smokePostLoginPumpStep);

  await _pumpUntil(
    $,
    () =>
        $.tester.any(devProfilePhoneValueFinder()) ||
        $.tester.any(find.text(creds.phone)),
    deadline: smokePostLoginDeadline,
  );

  await $(devProfilePhoneValueFinder()).waitUntilVisible(
    timeout: smokeLoginFieldTimeout,
  );
  expect(devProfilePhoneValueFinder(), findsOneWidget);
  expect(find.text(creds.phone), findsWidgets);

  final roleBadge = find.text(creds.expectedRoleLabel);
  await _pumpUntil(
    $,
    () => $.tester.any(roleBadge),
    deadline: smokePostLoginDeadline,
  );
  await $(roleBadge).waitUntilVisible(timeout: smokeLoginFieldTimeout);
  expect(roleBadge, findsOneWidget);
}
