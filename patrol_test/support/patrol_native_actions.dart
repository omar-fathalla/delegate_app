// ignore_for_file: deprecated_member_use_from_same_package

import 'dart:ui';

import 'package:patrol/patrol.dart';

const Duration patrolSavePasswordPollStep = Duration(milliseconds: 350);
const Duration patrolSavePasswordPollWindow = Duration(seconds: 24);

const List<String> _iosSavePasswordDismissLabels = [
  'Not Now',
  'ليس الآن',
  "Don't Save",
  'Never',
  'Never for This Website',
  'أبداً',
  'عدم الحفظ',
];

Future<void> patrolGrantVisibleOsPermission(PatrolIntegrationTester $) async {
  try {
    await $.native.grantPermissionWhenInUse();
  } catch (_) {}
}

Future<void> patrolBackgroundAndForeground(PatrolIntegrationTester $) async {
  await $.native.pressHome();
  await Future<void>.delayed(const Duration(seconds: 2));
  await $.native.openApp();
}

Future<void> patrolOpenNotificationShade(PatrolIntegrationTester $) async {
  await $.native.openNotifications();
}

/// Dismisses the iOS system Save Password sheet when it covers the Flutter layer.
///
/// TAS-715: [stopWhen] (for example "main menu shown") is checked after a
/// pump before every native tap, so a login that is already through does not
/// spend the whole 24 s window tapping.
Future<void> patrolDismissIosSavePasswordSheet(
  PatrolIntegrationTester $, {
  bool Function()? stopWhen,
}) async {
  Future<bool> done() async {
    if (stopWhen == null) return false;
    await $.tester.pump();
    return stopWhen();
  }

  final end = DateTime.now().add(patrolSavePasswordPollWindow);
  while (DateTime.now().isBefore(end)) {
    for (final label in _iosSavePasswordDismissLabels) {
      if (await done()) return;
      try {
        await $.native.tap(
          Selector(text: label),
          timeout: const Duration(milliseconds: 450),
        );
        await Future<void>.delayed(patrolSavePasswordPollStep);
      } catch (_) {}
    }
    for (final offset in const [
      Offset(120, 660),
      Offset(280, 660),
    ]) {
      if (await done()) return;
      try {
        await $.native.tapAt(offset);
        await Future<void>.delayed(patrolSavePasswordPollStep);
      } catch (_) {}
    }
    await Future<void>.delayed(patrolSavePasswordPollStep);
  }
}
