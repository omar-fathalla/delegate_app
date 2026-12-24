import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/sheets.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_list_parts.dart';
import 'package:delegate_app/features/attendance/domain/attendance_day_logs.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_delegate_attendance_detail_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_attendance_tab.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_table.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:material_ui/material_ui.dart';

enum _RecordAction { month, security, geofence, map, call, whatsApp }

/// TAS-1130: the «الحضور» tab of the company supervisor's «سجل الحضور»: the
/// day, the status filter with counts, search, and one card per delegate.
/// [HRAttendanceTab] keeps the loading, the filters and the exports.
class SupervisorAttendanceView extends StatefulWidget {
  const SupervisorAttendanceView({
    super.key,
    required this.supervisor,
    required this.data,
  });

  final Delegate supervisor;
  final HRAttendanceViewData data;

  @override
  State<SupervisorAttendanceView> createState() =>
      _SupervisorAttendanceViewState();
}

class _SupervisorAttendanceViewState extends State<SupervisorAttendanceView> {
  /// The open filter sheet follows the tab: a new chain narrows its branches.
  late final ValueNotifier<HRAttendanceViewData> _live = ValueNotifier(
    widget.data,
  );

  @override
  void didUpdateWidget(SupervisorAttendanceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _live.value = widget.data;
    });
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  Map<String, String> _statusOptions(AppLocalizations l10n) {
    final all = widget.data.scopedRecords;
    String n(bool Function(HRAttendanceRecord) test) =>
        Bidi.ltr('${all.where(test).length}');
    final onLeave = all.where((r) => r.isOnLeave).length;
    final violations = all
        .where((r) => r.integrityStatus == 'violation')
        .length;
    final selected = widget.data.statusFilter;
    return {
      'all': l10n.filterAllCount(Bidi.ltr('${all.length}')),
      'present': l10n.filterPresentCount(n((r) => r.isPresent)),
      'departed': l10n.filterDepartedCount(n((r) => r.isDeparted)),
      'absent': l10n.filterAbsentCount(n((r) => r.isAbsent && !r.isOnLeave)),
      if (onLeave > 0 || selected == 'leave')
        'leave': l10n.filterLeaveCount(Bidi.ltr('$onLeave')),
      if (violations > 0 || selected == 'violation')
        'violation': l10n.filterViolationCount(Bidi.ltr('$violations')),
    };
  }

  void _openFilters() {
    final l10n = AppLocalizations.of(context)!;
    showAdaptiveSheet<void>(
      context: context,
      title: l10n.supervisorFilterTooltip,
      builder: (context) => ValueListenableBuilder(
        valueListenable: _live,
        builder: (context, data, _) => _FilterSheet(data: data),
      ),
    );
  }

  Future<void> _openRecord(HRAttendanceRecord r) async {
    final l10n = AppLocalizations.of(context)!;
    final data = widget.data;
    final hasPhone = r.delegate.phoneNumber.isNotEmpty;
    final located = r.latitude != null && r.longitude != null;
    final action = await showActionSheet<_RecordAction>(
      context: context,
      title: r.delegate.fullName,
      groups: [
        [
          SheetAction(
            label: l10n.hrAttMonthlyLog,
            value: _RecordAction.month,
            icon: Icons.calendar_month_outlined,
          ),
          if (r.checkInTime != null)
            SheetAction(
              label: l10n.supervisorSecurityCheck,
              value: _RecordAction.security,
              icon: Icons.verified_user_outlined,
            ),
          if (located) ...[
            SheetAction(
              label: l10n.supervisorGeofenceCheck,
              value: _RecordAction.geofence,
              icon: Icons.my_location_rounded,
            ),
            SheetAction(
              label: l10n.hrAttShowCoordsOnMap,
              value: _RecordAction.map,
              icon: Icons.map_outlined,
            ),
          ],
        ],
        if (hasPhone)
          [
            SheetAction(
              label: l10n.hrAttCallDelegate,
              value: _RecordAction.call,
              icon: Icons.call_outlined,
            ),
            SheetAction(
              label: l10n.hrAttWhatsAppMessage,
              value: _RecordAction.whatsApp,
              icon: Icons.chat_outlined,
            ),
          ],
      ],
    );
    if (!mounted) return;
    switch (action) {
      case null:
        return;
      case _RecordAction.month:
        openHrDelegateAttendanceDetail(
          context,
          delegate: r.delegate,
          initialMonth: data.selectedDate,
          branchesByName: data.branchesByName,
          hrDelegate: widget.supervisor,
        );
      case _RecordAction.security:
        data.onSecurityDetails?.call(r);
      case _RecordAction.geofence:
        data.onInspectGeofence?.call(r);
      case _RecordAction.map:
        data.onOpenMap?.call(r);
      case _RecordAction.call:
        data.onCall?.call(r);
      case _RecordAction.whatsApp:
        data.onWhatsApp?.call(r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = widget.data;
    final records = data.records;
    return SupervisorListView(
      onRefresh: data.onRefresh,
      header: [
        _DayBar(data: data),
        SupervisorFilterGroup(
          key: const Key('supervisor_attendance_status'),
          options: _statusOptions(l10n),
          selected: data.statusFilter,
          onSelected: data.onStatusChanged,
        ),
        SupervisorSearchRow(
          controller: data.searchController,
          onChanged: data.onSearchChanged,
          actions: [
            SupervisorFilterButton(
              key: const Key('supervisor_attendance_filter'),
              active:
                  data.selectedChain != 'all' || data.selectedBranch != 'all',
              onPressed: data.chains.isEmpty && data.branches.isEmpty
                  ? null
                  : _openFilters,
            ),
            _ExportButton(data: data),
          ],
        ),
      ],
      slivers: [
        if (data.isLoading)
          const SupervisorStateSliver.loading()
        else if (data.errorMessage != null)
          SupervisorStateSliver(
            icon: Icons.error_outline_rounded,
            title: data.errorMessage!,
            onRetry: data.onReload,
          )
        else if (records.isEmpty)
          SupervisorStateSliver(
            icon: Icons.event_busy_rounded,
            title: l10n.hrAttNoMatchingRecords,
          )
        else
          SupervisorRecordsSliver(
            count: records.length,
            builder: (context, i) => _RecordCard(
              key: ValueKey('supervisor_attendance_${records[i].delegate.uid}'),
              record: records[i],
              day: data.recordsDay ?? data.selectedDate,
              onTap: () => _openRecord(records[i]),
            ),
          ),
      ],
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    super.key,
    required this.record,
    required this.day,
    required this.onTap,
  });

  final HRAttendanceRecord record;
  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final sem = TashilSemanticColors.of(context);
    final r = record;
    final status = hrAttendanceStatus(r, l10n, false);
    final (container, onContainer) = switch (status.tone) {
      HrStatusTone.success => (sem.successContainer, sem.onSuccessContainer),
      HrStatusTone.warning => (sem.warningContainer, sem.onWarningContainer),
      HrStatusTone.info => (cs.secondaryContainer, cs.onSecondaryContainer),
      _ => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
    final checkOut = r.checkOutTime;
    final branch = r.branchName?.trim() ?? '';
    return SummaryCard(
      margin: EdgeInsets.zero,
      divided: false,
      // «من الأمس 08:00 م» and «انصراف غير مسجل» do not fit a third of a row.
      factsStacked:
          r.isMissingCheckOut ||
          (r.checkInTime != null && !DateUtils.isSameDay(r.checkInTime, day)),
      onTap: onTap,
      icon: Icons.person_rounded,
      leading: SupervisorAvatar(
        name: r.delegate.fullName,
        photoUrl: r.delegate.personalPhotoUrl,
      ),
      title: r.delegate.fullName,
      titleMaxLines: 2,
      subtitle: branch.isEmpty && r.isAbsent
          ? null
          : supervisorBranchText(l10n, branch),
      status: SummaryLabel(
        r.isAbsent && !r.isOnLeave ? l10n.hrAttNotAttended : status.label,
        container: container,
        onContainer: onContainer,
      ),
      labels: [
        if (r.integrityStatus == 'violation')
          SummaryLabel(
            l10n.hrAttBadgeViolation(r.trustScore),
            container: cs.errorContainer,
            onContainer: cs.onErrorContainer,
          )
        else if (r.integrityStatus == 'warning')
          SummaryLabel(
            l10n.hrAttBadgeWarning(r.trustScore),
            container: sem.warningContainer,
            onContainer: sem.onWarningContainer,
          ),
      ],
      facts: [
        if (r.checkInTime != null) ...[
          SummaryFact(
            label: l10n.supervisorCheckIn,
            value: checkInLabelForDay(r.checkInTime!, day, l10n),
          ),
          SummaryFact(
            label: l10n.supervisorCheckOut,
            value: checkOut == null
                ? '—'
                : DateFormat('hh:mm a', l10n.localeName).format(checkOut),
          ),
          SummaryFact(
            label: l10n.attDurationLabel,
            value: r.formattedDurationIn(l10n),
          ),
        ],
      ],
    );
  }
}

/// Previous day, the day (opens the calendar), today, next day.
class _DayBar extends StatelessWidget {
  const _DayBar({required this.data});

  final HRAttendanceViewData data;

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: data.selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now().add(const Duration(days: 7)),
    );
    if (picked != null && !DateUtils.isSameDay(picked, data.selectedDate)) {
      data.onDateChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final day = data.selectedDate;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    final label = DateFormat(
      largeText ? 'd MMMM' : 'EEEE d MMMM',
      l10n.localeName,
    ).format(day);
    DateTime shift(int days) => DateTime(day.year, day.month, day.day + days);
    return Material(
      color: cs.surfaceContainer,
      borderRadius: BorderRadius.circular(TashilRadius.full),
      child: Row(
        children: [
          IconButton(
            key: const Key('supervisor_attendance_previous_day'),
            tooltip: l10n.supervisorPreviousDay,
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => data.onDateChanged(shift(-1)),
          ),
          Expanded(
            child: Center(
              child: TextButton.icon(
                key: const Key('supervisor_attendance_day'),
                onPressed: () => _pick(context),
                icon: const Icon(Icons.event_available_outlined),
                label: Tooltip(
                  message: l10n.supervisorPickDay,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
          if (!data.isToday)
            IconButton(
              key: const Key('supervisor_attendance_today'),
              tooltip: l10n.today,
              icon: const Icon(Icons.today_rounded),
              onPressed: () => data.onDateChanged(DateTime.now()),
            ),
          IconButton(
            key: const Key('supervisor_attendance_next_day'),
            tooltip: l10n.supervisorNextDay,
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: data.isToday ? null : () => data.onDateChanged(shift(1)),
          ),
        ],
      ),
    );
  }
}

/// «كشف يومي» or «تقرير شهري».
class _ExportButton extends StatelessWidget {
  const _ExportButton({required this.data});

  final HRAttendanceViewData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          key: const Key('supervisor_attendance_export_daily'),
          leadingIcon: const Icon(Icons.today_rounded),
          onPressed: data.onExportDaily,
          child: Text(l10n.hrAttDailySheet),
        ),
        MenuItemButton(
          key: const Key('supervisor_attendance_export_monthly'),
          leadingIcon: const Icon(Icons.calendar_month_rounded),
          onPressed: data.onExportMonthly,
          child: Text(l10n.hrAttMonthlyReport),
        ),
      ],
      builder: (context, menu, _) => IconButton.filledTonal(
        key: const Key('supervisor_attendance_export'),
        tooltip: l10n.supervisorExportTooltip,
        icon: const Icon(Icons.file_download_outlined),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _FilterSheet extends StatelessWidget {
  const _FilterSheet({required this.data});

  final HRAttendanceViewData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget menu({
      required String name,
      required String label,
      required String allLabel,
      required String value,
      required Iterable<String> options,
      required String Function(String) text,
      required ValueChanged<String> onChanged,
    }) => DropdownMenu<String>(
      key: ValueKey('supervisor_filter_${name}_$value'),
      expandedInsets: EdgeInsets.zero,
      requestFocusOnTap: false,
      menuHeight: 280,
      label: Text(label),
      initialSelection: value,
      onSelected: (v) {
        if (v != null) onChanged(v);
      },
      dropdownMenuEntries: [
        DropdownMenuEntry(value: 'all', label: allLabel),
        for (final o in options) DropdownMenuEntry(value: o, label: text(o)),
      ],
    );
    final filtered =
        data.selectedChain != 'all' || data.selectedBranch != 'all';
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        TashilSpacing.lg,
        TashilSpacing.lg,
        TashilSpacing.lg,
        0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data.chains.isNotEmpty) ...[
            menu(
              name: 'chain',
              label: l10n.attChainLabel,
              allLabel: l10n.hrAttAllChains,
              value: data.selectedChain,
              options: data.chains,
              text: (o) => o,
              onChanged: data.onChainChanged,
            ),
            const SizedBox(height: TashilSpacing.lg),
          ],
          if (data.branches.isNotEmpty) ...[
            menu(
              name: 'branch',
              label: l10n.branchField,
              allLabel: l10n.hrAttAllBranches,
              value: data.selectedBranch,
              options: data.branches,
              text: (o) => supervisorBranchText(l10n, o),
              onChanged: data.onBranchChanged,
            ),
            const SizedBox(height: TashilSpacing.sm),
          ],
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const Key('supervisor_attendance_clear_filters'),
              onPressed: filtered
                  ? () {
                      data.onChainChanged('all');
                      data.onBranchChanged('all');
                    }
                  : null,
              child: Text(l10n.clearFilters),
            ),
          ),
        ],
      ),
    );
  }
}
