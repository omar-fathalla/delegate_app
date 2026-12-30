import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission_departments.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:material_ui/material_ui.dart';

// The photo permissions dialogs of the branch marketing desktop page
// (TAS-1162, C-27): kit dialogs with text buttons. The phone keeps its sheets.

const _dialogWidth = 480.0;

/// The branches a photo permission covers.
Future<void> showPermissionBranchesDialog(
  BuildContext context, {
  required String companyName,
  required List<String> branchNames,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showTashilDialog<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return AlertDialog(
        key: const Key('permission_branches_dialog'),
        title: Text(l10n.sppApprovedBranches(branchNames.length)),
        content: SizedBox(
          width: _dialogWidth,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  companyName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: TashilSpacing.sm),
                if (branchNames.isEmpty) Text(l10n.mppNoBranches),
                for (final name in branchNames)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.storefront_rounded),
                    title: BranchNameLabel(branchName: name),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.closeAction),
          ),
        ],
      );
    },
  );
}

/// Picks the departments to list and whether they stay as the default.
/// Returns null when dismissed.
Future<({Set<String> departments, bool pinned})?>
showPermissionDepartmentsDialog(
  BuildContext context, {
  required Set<String> selected,
  required bool pinned,
}) {
  final l10n = AppLocalizations.of(context)!;
  final picked = {...selected};
  var pin = pinned;
  return showTashilDialog<({Set<String> departments, bool pinned})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        key: const Key('permission_departments_dialog'),
        title: Text(l10n.mppFilterSheetTitle),
        content: SizedBox(
          width: _dialogWidth,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.mppFilterSheetHint),
                const SizedBox(height: TashilSpacing.lg),
                Wrap(
                  spacing: TashilSpacing.sm,
                  runSpacing: TashilSpacing.sm,
                  children: [
                    FilterChip(
                      label: Text(l10n.mppAllDepartments),
                      selected: picked.isEmpty,
                      onSelected: (_) => setState(picked.clear),
                    ),
                    for (final d in kPhotoPermissionDepartments)
                      FilterChip(
                        label: Text(photoDepartmentLabel(l10n, d)),
                        selected: picked.contains(d),
                        onSelected: (on) => setState(
                          () => on ? picked.add(d) : picked.remove(d),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: TashilSpacing.sm),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.mppPinAsDefault),
                    subtitle: Text(
                      picked.isEmpty
                          ? l10n.mppPinAllHint
                          : l10n.mppPinSaveHint(
                              l10n.departmentsCount(picked.length),
                            ),
                    ),
                    value: pin,
                    onChanged: (on) => setState(() => pin = on),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            key: const Key('permission_departments_apply'),
            onPressed: () =>
                Navigator.pop(context, (departments: picked, pinned: pin)),
            child: Text(
              picked.isEmpty
                  ? l10n.mppShowAllDepartments
                  : l10n.mppApply(l10n.departmentsCount(picked.length)),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Changes the start and end of [permission]. Returns null when dismissed.
Future<({DateTime start, DateTime end})?> showPermissionDatesDialog(
  BuildContext context,
  PhotoPermission permission,
) {
  final l10n = AppLocalizations.of(context)!;
  final format = DateFormat('yyyy-MM-dd');
  final lastDate = DateTime(2035);
  var start = permission.startDate;
  var end = permission.endDate;
  final presets = [
    (30, l10n.mppDaysCount(30)),
    (60, l10n.mppDaysCount(60)),
    (90, l10n.mppDaysCount(90)),
    (180, l10n.mppSixMonths),
    (365, l10n.mppOneYear),
  ];

  return showTashilDialog<({DateTime start, DateTime end})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final theme = Theme.of(context);
        final invalid = end.isBefore(start);

        Widget date(Key key, String label, DateTime value, VoidCallback pick) =>
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                key: key,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_rounded),
                title: Text(label),
                subtitle: Text(Bidi.ltr(format.format(value))),
                trailing: const Icon(Icons.edit_calendar_rounded),
                onTap: pick,
              ),
            );

        return AlertDialog(
          key: const Key('permission_dates_dialog'),
          title: Text(l10n.mppEditDurationTitle),
          content: SizedBox(
            width: _dialogWidth,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.mppCompanyLabel(permission.companyName)),
                  if (permission.department?.isNotEmpty ?? false)
                    Text(
                      l10n.departmentLabel(
                        photoDepartmentLabel(l10n, permission.department!),
                      ),
                    ),
                  const SizedBox(height: TashilSpacing.sm),
                  date(
                    const Key('permission_dates_start'),
                    l10n.mppStartDate,
                    start,
                    () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: start,
                        firstDate: DateTime(2020),
                        lastDate: lastDate,
                      );
                      if (picked == null || !context.mounted) return;
                      setState(() {
                        start = picked;
                        if (end.isBefore(start)) {
                          end = start.add(const Duration(days: 30));
                        }
                      });
                    },
                  ),
                  date(
                    const Key('permission_dates_end'),
                    l10n.mppEndDate,
                    end,
                    () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: invalid ? start : end,
                        firstDate: start,
                        lastDate: lastDate,
                      );
                      if (picked == null || !context.mounted) return;
                      setState(() => end = picked);
                    },
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                  Text(
                    l10n.mppQuickDurations,
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                  Wrap(
                    spacing: TashilSpacing.sm,
                    runSpacing: TashilSpacing.sm,
                    children: [
                      for (final (days, label) in presets)
                        FilterChip(
                          label: Text(label),
                          selected: DateUtils.isSameDay(
                            end,
                            start.add(Duration(days: days)),
                          ),
                          onSelected: (_) => setState(
                            () => end = start.add(Duration(days: days)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: TashilSpacing.lg),
                  Text(
                    invalid
                        ? l10n.mppEndBeforeStart
                        : '${l10n.mppTotalDays} '
                              '${l10n.mppDaysCount(end.difference(start).inDays)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: invalid ? theme.colorScheme.error : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            TextButton(
              key: const Key('permission_dates_save'),
              onPressed: invalid
                  ? null
                  : () => Navigator.pop(context, (start: start, end: end)),
              child: Text(l10n.mppSaveDuration),
            ),
          ],
        );
      },
    ),
  );
}
