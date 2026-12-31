import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-270: Arabic labels for the sector keys a task can be assigned to.
/// Some tasks carry the raw key (e.g. `all_marketing_promotion`) as their
/// `assignedToName`, which the task list used to show as-is.
const Map<String, String> taskSectorAssigneeLabels = {
  'all': 'جميع المناديب',
  'all_branch_marketing': 'قطاع تسويق الفروع',
  'all_marketing_promotion': 'قطاع تسويق العروض',
  'all_company_supervisors': 'جميع مشرفي الشركة',
};

/// The text to show for a task's assignee: a sector label when the task is
/// assigned to a sector (or its stored name is a raw sector key), otherwise
/// the stored person name. With [l10n] the sector is in the app language.
String taskAssigneeLabel({
  required String assignedTo,
  required String assignedToName,
  AppLocalizations? l10n,
}) {
  final name = assignedToName.trim();
  return _sectorLabel(name, l10n) ??
      _sectorLabel(assignedTo.trim(), l10n) ??
      (name.isNotEmpty ? name : assignedTo.trim());
}

String? _sectorLabel(String key, AppLocalizations? l10n) => l10n == null
    ? taskSectorAssigneeLabels[key]
    : switch (key) {
        'all' => l10n.allDelegates,
        'all_branch_marketing' => l10n.ctTeamBranchMarketing,
        'all_marketing_promotion' => l10n.ctTeamPromotion,
        'all_company_supervisors' => l10n.ctAllSupervisors,
        _ => null,
      };
