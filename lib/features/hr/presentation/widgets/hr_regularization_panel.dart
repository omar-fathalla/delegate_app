import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart' hide Bidi, TextDirection;

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_list_parts.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/core/widgets/storage_resolved_image.dart';
import 'package:delegate_app/features/hr/data/attendance_regularization.dart';
import 'package:delegate_app/features/hr/presentation/widgets/attendance_regularization_widgets.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_manual_attendance.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-1104: HR's list of attendance correction requests (on top of
/// «تعديلات الحضور»): recorded vs requested times, the delegate's reason and
/// photo, approve / reject. The server checks the role and the company.
class HrRegularizationPanel extends StatefulWidget {
  const HrRegularizationPanel({
    super.key,
    required this.hrDelegate,
    this.api,
    this.canReviewOverride,
    this.showHeader = true,
    this.supervisorLayout = false,
  });

  /// The company supervisor's «طلبات التعديل» tab (TAS-1130): a scrolling
  /// list with search, a connected status filter and one card per request.
  final bool supervisorLayout;

  /// The title and count row; off inside the «طلبات التعديل» tab, whose
  /// label already says it.
  final bool showHeader;

  final Delegate hrDelegate;
  final AttendanceRegularizationApi? api;
  final bool? canReviewOverride;

  /// Approve / reject show for the roles the server allows (HR, company
  /// admin / supervisor, super admin; mayAddManual). Others only read.
  bool get canReview => canReviewOverride ?? mayAddManualAttendance(hrDelegate);

  @override
  State<HrRegularizationPanel> createState() => _HrRegularizationPanelState();
}

class _HrRegularizationPanelState extends State<HrRegularizationPanel> {
  late final AttendanceRegularizationApi _api =
      widget.api ?? FirebaseAttendanceRegularizationApi();
  // Not final: «إعادة المحاولة» listens again (TAS-1110).
  late Stream<List<AttendanceRegularizationRequest>> _stream = _open();

  Stream<List<AttendanceRegularizationRequest>> _open() =>
      _api.watchCompany(widget.hrDelegate.companyUID);
  RegularizationStatus _filter = RegularizationStatus.pending;
  final Set<String> _busy = {};
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _err(AppLocalizations l10n, Object e) =>
      e is RegularizationException && e.message != null
      ? e.message!
      : l10n.regFailed;

  Future<void> _approve(AttendanceRegularizationRequest r) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.regApproveTitle),
        content: Text(l10n.regApproveBody(r.delegateName, r.day)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          TextButton(
            key: const Key('reg_approve_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.regApproveConfirm),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(r, () => _api.review(r.id, approve: true), l10n.regApproved);
  }

  Future<void> _reject(AttendanceRegularizationRequest r) async {
    final l10n = AppLocalizations.of(context)!;
    final note = await showTashilDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(l10n: l10n),
    );
    if (note == null || note.trim().isEmpty) return;
    await _run(
      r,
      () => _api.review(r.id, approve: false, note: note),
      l10n.regRejected,
    );
  }

  Future<void> _run(
    AttendanceRegularizationRequest r,
    Future<void> Function() action,
    String done,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy.add(r.id));
    try {
      await action();
      if (mounted) showTashilSnackBar(context, done);
    } catch (e) {
      if (mounted) showTashilSnackBar(context, _err(l10n, e));
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  void _showAttachment(String path) {
    final l10n = AppLocalizations.of(context)!;
    showTashilDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: SizedBox(
          width: 480,
          child: StorageResolvedImage.wrap(
            pathOrUrl: path,
            builder: (_, url) => Image.network(url, fit: BoxFit.contain),
            error: Text(l10n.regAttachmentFailed),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(MaterialLocalizations.of(ctx).closeButtonLabel),
          ),
        ],
      ),
    );
  }

  Widget _supervisorList(
    BuildContext context,
    AsyncSnapshot<List<AttendanceRegularizationRequest>> snap,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final all = snap.data ?? const <AttendanceRegularizationRequest>[];
    String count(RegularizationStatus s) =>
        Bidi.ltr('${all.where((r) => r.status == s).length}');
    final query = _search.text.trim().toLowerCase();
    final shown = all
        .where(
          (r) =>
              r.status == _filter &&
              (query.isEmpty || r.delegateName.toLowerCase().contains(query)),
        )
        .toList();
    return SupervisorListView(
      key: const Key('hr_regularization_panel'),
      header: [
        SupervisorSearchRow(
          controller: _search,
          onChanged: () => setState(() {}),
        ),
        SupervisorFilterGroup(
          options: {
            RegularizationStatus.pending.name: l10n.filterPendingCount(
              count(RegularizationStatus.pending),
            ),
            RegularizationStatus.approved.name: l10n.filterApprovedCount(
              count(RegularizationStatus.approved),
            ),
            RegularizationStatus.rejected.name: l10n.filterRejectedCount(
              count(RegularizationStatus.rejected),
            ),
          },
          selected: _filter.name,
          onSelected: (v) =>
              setState(() => _filter = RegularizationStatus.values.byName(v)),
        ),
      ],
      slivers: [
        if (snap.hasError)
          SupervisorStateSliver(
            icon: Icons.error_outline_rounded,
            title: l10n.regLoadFailed,
            onRetry: () => setState(() => _stream = _open()),
          )
        else if (!snap.hasData)
          const SupervisorStateSliver.loading()
        else if (shown.isEmpty)
          SupervisorStateSliver(
            icon: Icons.edit_calendar_outlined,
            title: l10n.regHrEmpty,
          )
        else
          SupervisorRecordsSliver(
            count: shown.length,
            builder: (context, i) {
              final r = shown[i];
              return _SupervisorRequestCard(
                key: Key('hr_reg_card_${r.id}'),
                request: r,
                busy: _busy.contains(r.id),
                canReview: widget.canReview,
                onApprove: () => _approve(r),
                onReject: () => _reject(r),
                onAttachment: r.attachmentPath == null
                    ? null
                    : () => _showAttachment(r.attachmentPath!),
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<List<AttendanceRegularizationRequest>>(
      stream: _stream,
      builder: (context, snap) {
        if (widget.supervisorLayout) {
          return SupervisorBranchNames(
            builder: (context) => _supervisorList(context, snap),
          );
        }
        final all = snap.data ?? const <AttendanceRegularizationRequest>[];
        final pending = all.where((r) => r.isPending).length;
        final shown = all.where((r) => r.status == _filter).toList();
        Widget chip(RegularizationStatus s, String label) => FilterChip(
          key: Key('reg_filter_${s.name}'),
          label: Text(label),
          selected: _filter == s,
          onSelected: (_) => setState(() => _filter = s),
        );
        return Column(
          key: const Key('hr_regularization_panel'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showHeader)
              Row(
                children: [
                  Text(l10n.regSection, style: text.titleMedium),
                  if (pending > 0) ...[
                    const SizedBox(width: TashilSpacing.sm),
                    Badge(label: Text('$pending')),
                  ],
                ],
              ),
            if (widget.showHeader) const SizedBox(height: TashilSpacing.sm),
            Wrap(
              spacing: TashilSpacing.sm,
              runSpacing: TashilSpacing.sm,
              children: [
                chip(RegularizationStatus.pending, l10n.regStatusPending),
                chip(RegularizationStatus.approved, l10n.regStatusApproved),
                chip(RegularizationStatus.rejected, l10n.regStatusRejected),
              ],
            ),
            const SizedBox(height: TashilSpacing.md),
            if (snap.hasError)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.regLoadFailed,
                      style: text.bodyMedium?.copyWith(color: cs.error),
                    ),
                  ),
                  FilledButton.tonal(
                    key: const Key('hr_reg_retry'),
                    onPressed: () => setState(() => _stream = _open()),
                    child: Text(l10n.retry),
                  ),
                ],
              )
            else if (shown.isEmpty)
              Text(
                l10n.regHrEmpty,
                style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              )
            else
              for (final r in shown)
                _HrRequestCard(
                  request: r,
                  busy: _busy.contains(r.id),
                  canReview: widget.canReview,
                  onApprove: () => _approve(r),
                  onReject: () => _reject(r),
                  onAttachment: r.attachmentPath == null
                      ? null
                      : () => _showAttachment(r.attachmentPath!),
                ),
          ],
        );
      },
    );
  }
}

/// TAS-1130: one request in [HrRegularizationPanel.supervisorLayout].
class _SupervisorRequestCard extends StatelessWidget {
  const _SupervisorRequestCard({
    super.key,
    required this.request,
    required this.busy,
    required this.canReview,
    required this.onApprove,
    required this.onReject,
    this.onAttachment,
  });

  final AttendanceRegularizationRequest request;
  final bool busy;
  final bool canReview;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback? onAttachment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final r = request;
    final zone = r.zone.isEmpty ? CompanyClock.cairoZone : r.zone;
    final day = DateTime.tryParse(r.day);
    return SummaryCard(
      margin: EdgeInsets.zero,
      divided: false,
      factsStacked: true,
      icon: Icons.person_rounded,
      leading: SupervisorAvatar(name: r.delegateName),
      title: r.delegateName,
      titleMaxLines: 2,
      subtitle: [
        day == null
            ? r.day
            : DateFormat('EEEE d MMMM', l10n.localeName).format(day),
        if (r.branchName.isNotEmpty) supervisorBranchText(l10n, r.branchName),
      ].join(' · '),
      status: RegularizationStatusLabel(r.status),
      facts: [
        SummaryFact(
          label: l10n.regRecorded,
          value: regularizationSpan(
            context,
            r.originalCheckIn,
            r.originalCheckOut,
            zone,
          ),
        ),
        SummaryFact(
          label: l10n.regRequested,
          value: regularizationSpan(
            context,
            r.requestedCheckIn,
            r.requestedCheckOut,
            zone,
          ),
        ),
      ],
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.hrLeaveReasonLine(r.reason),
            style: theme.textTheme.bodyMedium,
          ),
          if (r.status == RegularizationStatus.rejected &&
              r.reviewNote.isNotEmpty)
            Text(l10n.regRejectNote(r.reviewNote), style: muted),
          if (!r.isPending && r.reviewedByName.isNotEmpty)
            Text(l10n.regReviewedBy(r.reviewedByName), style: muted),
          if (onAttachment != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: Key('reg_attachment_${r.id}'),
                onPressed: onAttachment,
                icon: const Icon(Icons.image_outlined),
                label: Text(l10n.regViewAttachment),
              ),
            ),
          if (r.isPending && canReview) ...[
            const SizedBox(height: TashilSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: Key('reg_reject_${r.id}'),
                    onPressed: busy ? null : onReject,
                    child: Text(l10n.regReject),
                  ),
                ),
                const SizedBox(width: TashilSpacing.sm),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: Key('reg_approve_${r.id}'),
                    onPressed: busy ? null : onApprove,
                    child: Text(l10n.chainReqApprove),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HrRequestCard extends StatelessWidget {
  const _HrRequestCard({
    required this.request,
    required this.busy,
    required this.canReview,
    required this.onApprove,
    required this.onReject,
    this.onAttachment,
  });

  final AttendanceRegularizationRequest request;
  final bool busy;
  final bool canReview;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback? onAttachment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final r = request;
    final zone = r.zone.isEmpty ? CompanyClock.cairoZone : r.zone;
    final wide = MediaQuery.sizeOf(context).width >= TashilSizes.mediumMax;

    Widget times(
      String label,
      DateTime? a,
      DateTime? b, {
      bool strong = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: TashilSpacing.xs),
        Text(
          regularizationSpan(context, a, b, zone),
          style: strong
              ? text.titleSmall?.copyWith(color: cs.primary)
              : text.bodyLarge,
        ),
      ],
    );

    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(r.delegateName, style: text.titleMedium),
        Text(
          [r.day, if (r.branchName.isNotEmpty) r.branchName].join(' · '),
          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: TashilSpacing.xs),
        RegularizationStatusLabel(r.status),
        const SizedBox(height: TashilSpacing.sm),
        Text(r.reason, style: text.bodyMedium),
        if (r.status == RegularizationStatus.rejected &&
            r.reviewNote.isNotEmpty)
          Text(
            l10n.regRejectNote(r.reviewNote),
            style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        if (!r.isPending && r.reviewedByName.isNotEmpty)
          Text(
            l10n.regReviewedBy(r.reviewedByName),
            style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        if (onAttachment != null)
          TextButton.icon(
            key: Key('reg_attachment_${r.id}'),
            onPressed: onAttachment,
            icon: const Icon(Icons.image_outlined),
            label: Text(l10n.regViewAttachment),
          ),
      ],
    );
    final compare = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: times(l10n.regRecorded, r.originalCheckIn, r.originalCheckOut),
        ),
        Expanded(
          child: times(
            l10n.regRequested,
            r.requestedCheckIn,
            r.requestedCheckOut,
            strong: true,
          ),
        ),
      ],
    );
    final actions = r.isPending && canReview
        ? Wrap(
            spacing: TashilSpacing.sm,
            runSpacing: TashilSpacing.sm,
            children: [
              FilledButton.icon(
                key: Key('reg_approve_${r.id}'),
                onPressed: busy ? null : onApprove,
                icon: const Icon(Icons.check_rounded),
                label: Text(l10n.regApprove),
              ),
              OutlinedButton.icon(
                key: Key('reg_reject_${r.id}'),
                onPressed: busy ? null : onReject,
                icon: const Icon(Icons.close_rounded),
                label: Text(l10n.regReject),
              ),
            ],
          )
        : const SizedBox.shrink();

    return Card.filled(
      key: Key('hr_reg_card_${r.id}'),
      margin: const EdgeInsetsDirectional.only(bottom: TashilSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.lg),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: who),
                  const SizedBox(width: TashilSpacing.xl),
                  Expanded(flex: 4, child: compare),
                  const SizedBox(width: TashilSpacing.lg),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  who,
                  const SizedBox(height: TashilSpacing.md),
                  compare,
                  const SizedBox(height: TashilSpacing.md),
                  actions,
                ],
              ),
      ),
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.l10n});
  final AppLocalizations l10n;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.regRejectTitle),
      content: SizedBox(
        width: 400,
        child: TextField(
          key: const Key('reg_reject_note'),
          controller: _note,
          maxLines: 3,
          maxLength: 300,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: '${l10n.regRejectField} *',
            alignLabelWithHint: true,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          key: const Key('reg_reject_confirm'),
          onPressed: _note.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, _note.text.trim()),
          child: Text(l10n.regRejectConfirm),
        ),
      ],
    );
  }
}
