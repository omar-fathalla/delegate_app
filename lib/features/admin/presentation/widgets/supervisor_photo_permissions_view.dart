import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/sheets.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_list_parts.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission_departments.dart';
import 'package:delegate_app/features/photo_permission/domain/permission_focus.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:material_ui/material_ui.dart';

/// TAS-1130: the «أذونات الصور» tab of the company supervisor's «نظام
/// الصور». [SupervisorPermissionsScreen] keeps the loading and the results
/// of a request.
class SupervisorPhotoPermissionsView extends StatefulWidget {
  const SupervisorPhotoPermissionsView({
    super.key,
    required this.supervisor,
    required this.data,
    required this.onTakePhoto,
    required this.onViewPhotos,
    this.focusPermissionId,
  });

  final Delegate supervisor;
  final PhotoPermissionsViewData data;
  final ValueChanged<PhotoPermission> onTakePhoto;
  final ValueChanged<PhotoPermission> onViewPhotos;

  /// TAS-584: the request a tapped push is about; first and highlighted.
  final String? focusPermissionId;

  @override
  State<SupervisorPhotoPermissionsView> createState() =>
      _SupervisorPhotoPermissionsViewState();
}

class _SupervisorPhotoPermissionsViewState
    extends State<SupervisorPhotoPermissionsView> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = widget.data;
    final now = DateTime.now();
    // What the supervisor can use now comes first, then what waits.
    const order = ['active', 'pending', 'expired'];
    final all = [
      for (final s in order)
        ...data.permissions.where((p) => permissionStatusFilter(p, now) == s),
    ];
    String count(String status) => Bidi.ltr(
      '${all.where((p) => permissionStatusFilter(p, now) == status).length}',
    );
    final shown = focusPermissionFirst(
      _filter == 'all'
          ? all
          : all
                .where((p) => permissionStatusFilter(p, now) == _filter)
                .toList(),
      widget.focusPermissionId,
    );
    return SupervisorListView(
      onRefresh: data.onRefresh,
      bottomPadding: TashilSpacing.xxl * 3,
      header: [
        SupervisorFilterGroup(
          key: const Key('supervisor_permissions_status'),
          options: {
            'all': l10n.filterAllCount(Bidi.ltr('${all.length}')),
            'active': l10n.filterActiveCount(count('active')),
            'pending': l10n.filterWaitingCount(count('pending')),
            'expired': l10n.filterExpiredCount(count('expired')),
          },
          selected: _filter,
          onSelected: (v) => setState(() => _filter = v),
        ),
      ],
      slivers: [
        if (data.isLoading)
          const SupervisorStateSliver.loading()
        else if (data.errorMessage != null)
          SupervisorStateSliver(
            icon: Icons.error_outline_rounded,
            title: data.errorMessage!,
            onRetry: data.onRefresh,
          )
        else if (shown.isEmpty)
          SupervisorStateSliver(
            icon: Icons.no_photography_outlined,
            title: all.isEmpty ? l10n.sppEmptyTitle : l10n.sppNoMatch,
            message: all.isEmpty ? l10n.sppEmptyMessage : null,
          )
        else
          SupervisorRecordsSliver(
            count: shown.length,
            builder: (context, i) {
              final focused = shown[i].uid == widget.focusPermissionId;
              return _PermissionCard(
                key: focused
                    ? const ValueKey('focused_permission_card')
                    : ValueKey('supervisor_permission_${shown[i].uid}'),
                supervisor: widget.supervisor,
                permission: shown[i],
                filter: permissionStatusFilter(shown[i], now),
                focused: focused,
                onTakePhoto: () => widget.onTakePhoto(shown[i]),
                onViewPhotos: () => widget.onViewPhotos(shown[i]),
              );
            },
          ),
      ],
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    super.key,
    required this.supervisor,
    required this.permission,
    required this.filter,
    required this.focused,
    required this.onTakePhoto,
    required this.onViewPhotos,
  });

  final Delegate supervisor;
  final PhotoPermission permission;

  /// `active`, `pending` or `expired` ([permissionStatusFilter]).
  final String filter;
  final bool focused;
  final VoidCallback onTakePhoto;
  final VoidCallback onViewPhotos;

  void _showBranches(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    showAdaptiveSheet<void>(
      context: context,
      title: l10n.supervisorBranchesCount(permission.branchNames.length),
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.35,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final b in permission.branchNames)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: SupervisorBranchNames(
                  builder: (_) => Text(supervisorBranchText(l10n, b)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sem = TashilSemanticColors.of(context);
    final p = permission;
    final raw = p.status.toLowerCase().trim();
    final (label, container, onContainer) = switch (filter) {
      'active' => (l10n.active, sem.successContainer, sem.onSuccessContainer),
      'pending' => (
        l10n.supervisorPermissionWaiting,
        sem.warningContainer,
        sem.onWarningContainer,
      ),
      _ when raw == 'rejected' => (
        l10n.sppStatusRejected,
        cs.errorContainer,
        cs.onErrorContainer,
      ),
      _
          when !p.isSupervisorEnabled &&
              !p.endDate.isBefore(DateUtils.dateOnly(DateTime.now())) =>
        (l10n.sppDisabled, cs.surfaceContainerHighest, cs.onSurfaceVariant),
      _ => (
        l10n.hrTabsExpired,
        cs.surfaceContainerHighest,
        cs.onSurfaceVariant,
      ),
    };
    final thisYear = DateTime.now().year;
    String date(DateTime d) => d.year == thisYear
        ? DateFormat('d MMMM', l10n.localeName).format(d)
        : Bidi.ltr(DateFormat('d/M/yyyy', 'en').format(d));
    final department = p.department?.trim() ?? '';
    final branches = p.branchNames;
    final approver = p.approvedBy?.trim() ?? '';
    final approved = raw == 'approved';
    // Two buttons with icons share the card on a 360dp phone.
    const tight = EdgeInsetsDirectional.symmetric(horizontal: TashilSpacing.md);
    return SummaryCard(
      margin: EdgeInsets.zero,
      divided: false,
      selected: focused,
      icon: Icons.photo_camera_rounded,
      title: department.isEmpty
          ? l10n.sppPermissionTitle
          : photoDepartmentLabel(l10n, department),
      titleMaxLines: 2,
      subtitle: branches.length == 1
          ? supervisorBranchText(l10n, branches.first)
          : l10n.supervisorBranchesCount(branches.length),
      onTap: branches.length > 1 ? () => _showBranches(context) : null,
      status: SummaryLabel(
        label,
        container: container,
        onContainer: onContainer,
      ),
      facts: [
        SummaryFact(label: l10n.fromField, value: date(p.startDate)),
        SummaryFact(label: l10n.toField, value: date(p.endDate)),
        SummaryFact(
          label: l10n.attDurationLabel,
          value: l10n.daysCount(p.endDate.difference(p.startDate).inDays),
        ),
      ],
      footer: approver.isEmpty && !approved
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (approver.isNotEmpty)
                  ApproverNameText(
                    approvedBy: approver,
                    organizationUID: supervisor.organizationUID,
                    companyUID: p.companyUID,
                    currentUserUid: supervisor.uid,
                    currentUserName: supervisor.fullName,
                    prefix: approved ? l10n.supervisorApprovedBy : '',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                if (approver.isNotEmpty && approved)
                  const SizedBox(height: TashilSpacing.md),
                if (approved)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: Key('supervisor_permission_photos_${p.uid}'),
                          style: OutlinedButton.styleFrom(padding: tight),
                          onPressed: onViewPhotos,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: Text(l10n.sppViewPhotos),
                        ),
                      ),
                      if (filter == 'active') ...[
                        const SizedBox(width: TashilSpacing.sm),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            key: Key('supervisor_permission_take_${p.uid}'),
                            style: FilledButton.styleFrom(padding: tight),
                            onPressed: onTakePhoto,
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: Text(l10n.sppTakePhoto),
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
    );
  }
}
