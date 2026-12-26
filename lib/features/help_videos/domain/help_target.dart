import 'package:delegate_app/features/help_videos/domain/help_video.dart';

/// Where «افتح الشاشة» of a guide video goes: a bottom tab of the shell, or
/// one of its menu entries (the same value the menu itself sends).
class HelpTarget {
  const HelpTarget.tab(int this.tab) : menu = null;
  const HelpTarget.menu(String this.menu) : tab = null;

  final int? tab;
  final String? menu;
}

const _delegateTargets = <String, HelpTarget>{
  'attendance': HelpTarget.tab(1),
  'requests': HelpTarget.tab(2),
  'photo_reports': HelpTarget.tab(3),
  'tasks': HelpTarget.menu('tasks'),
  'penalties': HelpTarget.menu('penalties'),
  'profile': HelpTarget.menu('profile'),
  'salary': HelpTarget.menu('salary'),
  'settings': HelpTarget.menu('settings'),
};

const _supervisorTargets = <String, HelpTarget>{
  'delegates': HelpTarget.tab(1),
  'attendance': HelpTarget.tab(2),
  'requests': HelpTarget.tab(3),
  'tasks': HelpTarget.menu('tasks'),
  'penalties': HelpTarget.menu('penalties_management'),
  'subscriptions': HelpTarget.menu('delegate_subscriptions'),
  'payroll': HelpTarget.menu('monthly_payroll'),
  'profile': HelpTarget.menu('profile'),
  'settings': HelpTarget.menu('settings'),
};

/// The screen [video] explains, or null when [viewer] cannot open it: no
/// `targetScreen`, a value this version does not know, or a video made for
/// the other role (a supervisor watching a delegate video).
HelpTarget? helpTargetFor(HelpVideo video, HelpAudience? viewer) {
  if (viewer == null || video.audience != viewer) return null;
  final targets = switch (viewer) {
    HelpAudience.delegate => _delegateTargets,
    HelpAudience.supervisor => _supervisorTargets,
  };
  return targets[video.targetScreen];
}
