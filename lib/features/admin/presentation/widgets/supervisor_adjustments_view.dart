import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_list_parts.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:material_ui/material_ui.dart';

/// TAS-1130: the «سجل التعديلات» tab of the company supervisor's «سجل
/// الحضور». [HRAttendanceAdjustmentsScreen] keeps the log, the filters, the
/// export and the details dialog.
class SupervisorAdjustmentsView extends StatelessWidget {
  const SupervisorAdjustmentsView({super.key, required this.data});

  final HrAdjustmentsViewData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final records = data.records;
    return SupervisorListView(
      header: [
        _Totals(records: data.allRecords),
        SupervisorSearchRow(
          controller: data.searchController,
          // The screen listens to the controller itself.
          onChanged: () {},
          actions: [
            _ReasonFilter(data: data),
            IconButton.filledTonal(
              key: const Key('supervisor_adjustments_export'),
              tooltip: l10n.supervisorExportTooltip,
              icon: const Icon(Icons.file_download_outlined),
              onPressed: data.onExport,
            ),
          ],
        ),
        SupervisorFilterGroup(
          key: const Key('supervisor_adjustments_period'),
          options: {
            'all': l10n.filterAll,
            'today': l10n.today,
            'this_week': l10n.hrLeaveAdjPeriodWeek,
            'this_month': l10n.hrLeaveAdjPeriodMonth,
          },
          selected: data.period,
          onSelected: data.onPeriodChanged,
        ),
      ],
      slivers: [
        if (data.errorMessage != null)
          SupervisorStateSliver(
            key: const Key('hr_adjustments_error'),
            icon: Icons.error_outline_rounded,
            title: l10n.hrLeaveAdjLoadFailed,
            message: data.errorMessage,
            onRetry: data.onRetry,
          )
        else if (data.isLoading)
          const SupervisorStateSliver.loading()
        else if (records.isEmpty)
          SupervisorStateSliver(
            icon: Icons.history_toggle_off_rounded,
            title: l10n.hrLeaveAdjEmptyTitle,
            message: l10n.hrLeaveAdjEmptyBody,
          )
        else
          SupervisorRecordsSliver(
            count: records.length,
            builder: (context, i) => _AdjustmentCard(
              key: ValueKey('supervisor_adjustment_${records[i].id}'),
              record: records[i],
              photoUrl: data.photoUrlOf(records[i]),
              onTap: () => data.onOpen(records[i]),
            ),
          ),
      ],
    );
  }
}

/// Four numbers in one card: all, this month, today, delegates.
class _Totals extends StatelessWidget {
  const _Totals({required this.records});

  final List<AttendanceAdjustmentRecord> records;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final values = [
      (l10n.total, records.length),
      (
        l10n.supervisorThisMonth,
        records.where((r) => DateUtils.isSameMonth(r.adjustedAt, now)).length,
      ),
      (
        l10n.today,
        records.where((r) => DateUtils.isSameDay(r.adjustedAt, now)).length,
      ),
      (l10n.companyDelegates, records.map((r) => r.delegateUID).toSet().length),
    ];
    return Card.filled(
      key: const Key('supervisor_adjustments_totals'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: TashilSpacing.sm,
          vertical: TashilSpacing.md,
        ),
        child: Row(
          children: [
            for (final (label, value) in values)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      Bidi.ltr('$value'),
                      style: text.titleLarge?.copyWith(
                        color: value == 0 ? cs.onSurfaceVariant : null,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: text.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReasonFilter extends StatelessWidget {
  const _ReasonFilter({required this.data});

  final HrAdjustmentsViewData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget item(String value, String label) => MenuItemButton(
      leadingIcon: Icon(
        Icons.check_rounded,
        color: data.reason == value ? null : Colors.transparent,
      ),
      onPressed: () => data.onReasonChanged(value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
    return MenuAnchor(
      menuChildren: [
        item('all', l10n.hrLeaveAdjAllReasons),
        for (final r in data.reasons) item(r, r),
      ],
      builder: (context, menu, _) => SupervisorFilterButton(
        key: const Key('supervisor_adjustments_filter'),
        active: data.reason != 'all',
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _AdjustmentCard extends StatelessWidget {
  const _AdjustmentCard({
    super.key,
    required this.record,
    required this.photoUrl,
    required this.onTap,
  });

  final AttendanceAdjustmentRecord record;
  final String? photoUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sem = TashilSemanticColors.of(context);
    final r = record;
    final diff = r.durationDiffMinutes;
    final (container, onContainer) = diff > 0
        ? (sem.successContainer, sem.onSuccessContainer)
        : diff < 0
        ? (sem.warningContainer, sem.onWarningContainer)
        : (cs.surfaceContainerHighest, cs.onSurfaceVariant);
    String time(DateTime t) => DateFormat('hh:mm a', l10n.localeName).format(t);
    final out = r.newCheckOutTime;
    final day = DateFormat(
      r.sessionDate.year == DateTime.now().year ? 'EEEE d MMMM' : 'd MMMM yyyy',
      l10n.localeName,
    ).format(r.sessionDate);
    return SummaryCard(
      margin: EdgeInsets.zero,
      divided: false,
      onTap: onTap,
      icon: Icons.person_rounded,
      leading: SupervisorAvatar(
        name: r.delegateNameText(l10n),
        photoUrl: photoUrl,
      ),
      title: r.delegateNameText(l10n),
      titleMaxLines: 2,
      subtitle: '${supervisorBranchText(l10n, r.branchName)} · $day',
      subtitleMaxLines: 2,
      status: SummaryLabel(
        r.formattedDurationDiff(l10n),
        container: container,
        onContainer: onContainer,
      ),
      facts: [
        SummaryFact(
          label: l10n.hrLeaveAdjNewCheckIn,
          value: time(r.newCheckInTime),
        ),
        SummaryFact(
          label: l10n.hrLeaveAdjNewCheckOut,
          value: out == null ? l10n.hrLeaveAdjNotRecorded : time(out),
        ),
      ],
      footer: Text(
        '${l10n.hrLeaveReasonLine(r.reason)} · '
        '${l10n.supervisorAdjustedBy(r.adjustedByNameText(l10n))}',
        style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
