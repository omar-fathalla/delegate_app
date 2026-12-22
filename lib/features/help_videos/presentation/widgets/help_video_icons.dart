import 'package:material_ui/material_ui.dart';

/// Topic icon keys a video may carry. A key this version does not know shows
/// the general video icon.
IconData helpVideoIcon(String key) => switch (key) {
  'tasks' => Icons.task_alt_rounded,
  'attendance' => Icons.event_available_rounded,
  'leaves' => Icons.event_note_rounded,
  'photos' => Icons.photo_library_rounded,
  'penalties' => Icons.gavel_rounded,
  'delegates' => Icons.groups_rounded,
  'payments' => Icons.account_balance_wallet_rounded,
  'location' => Icons.location_on_rounded,
  'devices' => Icons.phonelink_lock_rounded,
  'profile' => Icons.person_rounded,
  'settings' => Icons.settings_rounded,
  _ => Icons.smart_display_rounded,
};
