import 'package:delegate_app/core/utils/day_label.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/l10n/full_day_date.dart';
import 'package:delegate_app/features/hr/data/company_currency_cache.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/desktop_home_parts.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_decision.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_done_text.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_visibility.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_list_scope.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission_departments.dart';
import 'package:delegate_app/features/photo_permission/domain/photo_permission_query_scope.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/task_assignee_label.dart';
import 'package:delegate_app/features/tasks/domain/task_chains.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_admin_tasks.dart';
import 'package:delegate_app/features/tasks/presentation/pages/admin_tasks_screen.dart';
import 'package:delegate_app/features/tasks/presentation/pages/create_task_screen.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Home of the branches marketing manager on a desktop browser (TAS-1167):
/// what waits for the manager, as lists. Photo requests are read only (the
/// manager does not review them, TAS-595); penalties of the first approval
/// stage are decided here. The phone keeps `BranchesMarketingHomeScreen`.
class BranchesMarketingHomeDesktop extends StatefulWidget {
  const BranchesMarketingHomeDesktop({
    super.key,
    required this.delegate,
    required this.isActive,
    required this.onOpenPhotos,
    required this.onOpenPenalties,
    required this.onOpenTasks,
    required this.onPenaltyDecided,
    this.currencies,
  });

  final Delegate delegate;

  /// Reloads when the page comes back on screen: the lists change in the
  /// other pages.
  final bool isActive;
  final VoidCallback onOpenPhotos;
  final VoidCallback onOpenPenalties;
  final VoidCallback onOpenTasks;

  /// A penalty was approved or rejected here, so an open penalties tab has an
  /// old list.
  final VoidCallback onPenaltyDecided;

  /// Tests: currencies without Firestore.
  final CompanyCurrencyCache? currencies;

  /// Rows of each card; the rest is in its page.
  static const maxRows = 5;

  @override
  State<BranchesMarketingHomeDesktop> createState() =>
      _BranchesMarketingHomeDesktopState();
}

/// The rows of one card: null until the first answer.
class _Rows<T> {
  List<T>? items;
  bool failed = false;
}

class _BranchesMarketingHomeDesktopState
    extends State<BranchesMarketingHomeDesktop> {
  final _photosBloc = di.sl<PhotoPermissionBloc>();
  final _penaltiesBloc = di.sl<PenaltyBloc>();
  late final CompanyCurrencyCache _currencies =
      widget.currencies ?? CompanyCurrencyCache();

  final _photos = _Rows<PhotoPermission>();
  final _penalties = _Rows<PenaltyEntity>();
  final _tasks = _Rows<TaskEntity>();

  /// Only the newest tasks answer is shown.
  int _tasksLoad = 0;

  /// A full page came back, so there are more open tasks than were read.
  bool _moreTasks = false;

  /// The penalty whose decision is being saved: one at a time.
  String? _deciding;

  static const _tasksPage = 50;

  late final _photoScope = PhotoPermissionQueryScope.forRole(
    role: widget.delegate.role,
    organizationUID: widget.delegate.organizationUID,
    companyUID: widget.delegate.companyUID,
  );

  @override
  void initState() {
    super.initState();
    _currencies.addListener(_onCurrencies);
    _load();
  }

  @override
  void didUpdateWidget(BranchesMarketingHomeDesktop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) _load();
  }

  @override
  void dispose() {
    _currencies.removeListener(_onCurrencies);
    if (widget.currencies == null) _currencies.dispose();
    _photosBloc.close();
    _penaltiesBloc.close();
    super.dispose();
  }

  void _onCurrencies() {
    if (mounted) setState(() {});
  }

  void _load() {
    _loadPhotos();
    _loadPenalties();
    _loadTasks();
  }

  void _loadPhotos() {
    if (!_photoScope.shouldQuery) {
      _photos.failed = true;
      return;
    }
    _photosBloc.add(
      LoadPermissionsRequested(
        organizationUID: _photoScope.organizationUID,
        companyUID: _photoScope.companyUID,
      ),
    );
  }

  void _loadPenalties() =>
      _penaltiesBloc.add(penaltyListEventFor(widget.delegate));

  Future<void> _loadTasks() async {
    final load = ++_tasksLoad;
    final delegate = widget.delegate;
    final answers = await Future.wait([
      for (final status in [TaskStatus.inProgress, TaskStatus.pending])
        di.sl<GetAdminTasks>()(
          delegate.organizationUID,
          delegate.companyUID,
          status: status,
          limit: _tasksPage,
          adminId: delegate.uid,
          adminRoleName: delegate.role.name,
        ),
    ]);
    if (!mounted || load != _tasksLoad) return;
    setState(() {
      _tasks.failed = answers.any((a) => a.isLeft());
      if (_tasks.failed) return;
      final pages = [
        for (final a in answers) a.getOrElse(() => const <TaskEntity>[]),
      ];
      _moreTasks = pages.any((p) => p.length == _tasksPage);
      _tasks.items = onePerTask([for (final p in pages) ...p]);
    });
  }

  void _onPhotos(BuildContext context, PhotoPermissionState state) {
    if (state is PhotoPermissionsLoaded) {
      final org = widget.delegate.organizationUID;
      setState(() {
        _photos
          ..failed = false
          ..items = [
            for (final p in state.permissions)
              if (p.status.toLowerCase() == 'pending' &&
                  (org.isEmpty || p.organizationUID == org))
                p,
          ];
      });
    } else if (state is PhotoPermissionError) {
      setState(() => _photos.failed = true);
    }
  }

  void _onPenalties(BuildContext context, PenaltyState state) {
    switch (state) {
      case PenaltyLoadedState():
        setState(() {
          _penalties
            ..failed = false
            ..items = [
              for (final p in state.penalties)
                if (canViewPenalty(p, widget.delegate) &&
                    penaltyDecisionFor(p, widget.delegate) != null)
                  p,
            ];
        });
        _currencies.ensure(_penalties.items!.map((p) => p.companyId));
      case PenaltyActionSuccessState():
        showTashilSnackBar(
          context,
          penaltyDoneText(AppLocalizations.of(context)!, state),
        );
        setState(() {
          _penalties.items?.removeWhere((p) => p.penaltyId == _deciding);
          _deciding = null;
        });
        widget.onPenaltyDecided();
        _loadPenalties();
      // A failed save keeps the list; a failed load says so in the card.
      case PenaltyErrorState(:final message) when _deciding != null:
      case PenaltyActionFailedState(:final message):
        showTashilSnackBar(context, message);
        setState(() => _deciding = null);
      case PenaltyErrorState():
        setState(() => _penalties.failed = true);
    }
  }

  Future<void> _decide(PenaltyEntity penalty, {required bool approve}) async {
    final decision = penaltyDecisionFor(penalty, widget.delegate);
    if (decision == null || _deciding != null) return;
    String? reason;
    if (!approve) {
      reason = await showPenaltyRejectionDialog(context);
      if (reason == null || !mounted || _deciding != null) return;
    }
    setState(() => _deciding = penalty.penaltyId);
    _penaltiesBloc.add(
      UpdatePenaltyStatusEvent(
        penaltyId: penalty.penaltyId,
        status: approve ? decision.approve : decision.reject,
        rejectionReason: reason,
        reviewerName: widget.delegate.fullName,
      ),
    );
  }

  Future<void> _createTask() async {
    await showDesktopPageDialog<void>(
      context,
      barrierDismissible: false,
      page: CreateTaskScreen(adminDelegate: widget.delegate),
    );
    if (mounted) _loadTasks();
  }

  Future<void> _openTask(TaskEntity task) async {
    await openAdminTaskDetails(context, task, widget.delegate);
    if (mounted) _loadTasks();
  }

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<PhotoPermissionBloc, PhotoPermissionState>(
        bloc: _photosBloc,
        listener: _onPhotos,
      ),
      BlocListener<PenaltyBloc, PenaltyState>(
        bloc: _penaltiesBloc,
        listener: _onPenalties,
      ),
    ],
    child: DesktopContent(
      maxWidth: DesktopContent.tableWidth,
      builder: (context, margin, width) {
        const gap = SizedBox(height: TashilSpacing.lg);
        final main = [_photosCard(), gap, _penaltiesCard()];
        final side = [_tasksCard()];
        // Large text needs the room of a narrower window.
        final wide = width >= MediaQuery.textScalerOf(context).scale(840);
        Widget column(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: margin,
            vertical: TashilSpacing.sm,
          ),
          child: column([
            _greeting(),
            gap,
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: TashilSpacing.xl,
                children: [
                  Expanded(flex: 7, child: column(main)),
                  Expanded(flex: 4, child: column(side)),
                ],
              )
            else ...[
              ...main,
              gap,
              ...side,
            ],
          ]),
        );
      },
    ),
  );

  Widget _greeting() {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final delegate = widget.delegate;
    final name = [
      delegate.fullName.trim(),
      delegate.firstName.trim(),
      l10n.roleBranchesMarketingManager,
    ].firstWhere((n) => n.isNotEmpty);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: TashilSpacing.lg,
      runSpacing: TashilSpacing.md,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.sadWelcome(name),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: TashilSpacing.xs),
            Wrap(
              spacing: TashilSpacing.lg,
              runSpacing: TashilSpacing.xs,
              children: [
                DesktopFact(
                  Icons.storefront_rounded,
                  l10n.roleBranchesMarketingManager,
                ),
                if (delegate.organizationName.isNotEmpty)
                  DesktopFact(
                    Icons.corporate_fare_rounded,
                    delegate.organizationName,
                  ),
                DesktopFact(
                  Icons.calendar_today_rounded,
                  fullDayDate(
                    DateTime.now(),
                    Localizations.localeOf(context).languageCode,
                    withYear: false,
                  ),
                ),
              ],
            ),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: TashilSpacing.sm,
          children: [
            IconButton(
              key: const Key('manager_home_refresh'),
              tooltip: l10n.mktRefresh,
              onPressed: () => setState(_load),
              icon: const Icon(Icons.refresh_rounded),
            ),
            FilledButton.icon(
              key: const Key('manager_home_create_task'),
              onPressed: _createTask,
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.createTask),
            ),
          ],
        ),
      ],
    );
  }

  /// One list card: its header, then the first rows, or why there are none.
  Widget _card<T>({
    required Key key,
    required IconData icon,
    required String title,
    required _Rows<T> rows,
    required String Function(int count)? count,
    required String empty,
    required VoidCallback onShowAll,
    required VoidCallback onRetry,
    required Widget Function(T item) row,
  }) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final items = rows.items;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    const side = EdgeInsetsDirectional.symmetric(horizontal: TashilSpacing.lg);

    final List<Widget> content;
    if (rows.failed) {
      content = [
        Padding(
          padding: side,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: TashilSpacing.sm,
            children: [
              Text(l10n.somethingWentWrong, style: muted),
              TextButton(onPressed: onRetry, child: Text(l10n.retry)),
            ],
          ),
        ),
      ];
    } else if (items == null) {
      content = const [Padding(padding: side, child: Skeleton(height: 48))];
    } else if (items.isEmpty) {
      content = [
        Padding(
          padding: side,
          child: Text(empty, style: muted),
        ),
      ];
    } else {
      content = [
        for (final (i, item)
            in items.take(BranchesMarketingHomeDesktop.maxRows).indexed) ...[
          if (i > 0)
            const Divider(
              height: 1,
              indent: TashilSpacing.lg,
              endIndent: TashilSpacing.lg,
            ),
          row(item),
        ],
      ];
    }
    return Card.filled(
      key: key,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: rows.failed || items == null || items.isEmpty
              ? TashilSpacing.lg
              : TashilSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(TashilSpacing.lg),
              child: DesktopCardHeader(
                icon: icon,
                title: title,
                subtitle: items == null || items.isEmpty || rows.failed
                    ? null
                    : count?.call(items.length),
                trailing: TextButton(
                  onPressed: onShowAll,
                  child: Text(l10n.mktShowAll),
                ),
              ),
            ),
            ...content,
          ],
        ),
      ),
    );
  }

  Widget _title(String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(
      context,
    ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
  );

  Widget _detail(List<String> parts) => Text(
    [
      for (final p in parts)
        if (p.trim().isNotEmpty) p.trim(),
    ].join(' · '),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  Widget _photosCard() {
    final l10n = AppLocalizations.of(context)!;
    String range(PhotoPermission p) {
      final (from, to) = dayRangeLabels(context, p.startDate, p.endDate);
      return l10n.tableDateRange(from, to);
    }

    return _card<PhotoPermission>(
      key: const Key('manager_home_photos'),
      icon: Icons.photo_camera_rounded,
      title: l10n.bmmPendingPhotos,
      rows: _photos,
      count: l10n.bmmRequestsCount,
      empty: l10n.mppNoPending,
      onShowAll: widget.onOpenPhotos,
      onRetry: _retry(_photos, _loadPhotos),
      row: (p) => ListTile(
        key: ValueKey('manager_home_photo_${p.uid}'),
        onTap: widget.onOpenPhotos,
        title: _title(p.companyName),
        subtitle: _detail([
          if (p.department case final department? when department.isNotEmpty)
            photoDepartmentLabel(l10n, department),
          p.branchNames.length == 1
              ? p.branchNames.single
              : l10n.photoReqBranchesCount(p.branchNames.length),
          range(p),
        ]),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }

  Widget _penaltiesCard() {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _card<PenaltyEntity>(
      key: const Key('manager_home_penalties'),
      icon: Icons.gavel_rounded,
      title: l10n.bmmPendingPenalties,
      rows: _penalties,
      count: l10n.bmmPenaltiesCount,
      empty: l10n.bmmNoPendingPenalties,
      onShowAll: widget.onOpenPenalties,
      onRetry: _retry(_penalties, _loadPenalties),
      row: (p) => Padding(
        key: ValueKey('manager_home_penalty_${p.penaltyId}'),
        padding: const EdgeInsets.symmetric(
          horizontal: TashilSpacing.lg,
          vertical: TashilSpacing.sm,
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final text = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(p.title),
                _detail([p.targetDelegateName ?? '', p.branchName ?? '']),
              ],
            );
            final actions = Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: TashilSpacing.sm,
              children: [
                Text(
                  Money.formatEgp(
                    p.fineAmount,
                    currency: _currencies.of(p.companyId).label(l10n),
                  ),
                  style: theme.textTheme.titleSmall,
                ),
                FilledButton(
                  key: ValueKey('manager_home_approve_${p.penaltyId}'),
                  onPressed: _deciding == null
                      ? () => _decide(p, approve: true)
                      : null,
                  child: Text(l10n.approveAction),
                ),
                TextButton(
                  key: ValueKey('manager_home_reject_${p.penaltyId}'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: _deciding == null
                      ? () => _decide(p, approve: false)
                      : null,
                  child: Text(l10n.rejectAction),
                ),
              ],
            );
            // The buttons go under the text when it would be squeezed.
            if (c.maxWidth < MediaQuery.textScalerOf(context).scale(520)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [text, actions],
              );
            }
            return Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: TashilSpacing.sm),
                actions,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tasksCard() {
    final l10n = AppLocalizations.of(context)!;
    return _card<TaskEntity>(
      key: const Key('manager_home_tasks'),
      icon: Icons.task_alt_rounded,
      title: l10n.bmmOpenTasks,
      rows: _tasks,
      count: _moreTasks ? null : l10n.bmmTasksCount,
      empty: l10n.bmmNoOpenTasks,
      onShowAll: widget.onOpenTasks,
      onRetry: _retry(_tasks, _loadTasks),
      row: (task) => ListTile(
        key: ValueKey('manager_home_task_${task.uid}'),
        onTap: () => _openTask(task),
        title: _title(task.title),
        subtitle: _detail([
          task.assignedTo == 'all'
              ? l10n.allDelegates
              : taskAssigneeLabel(
                  assignedTo: task.assignedTo,
                  assignedToName: task.assignedToName,
                  l10n: l10n,
                ),
        ]),
        trailing: TaskStatusLabel(status: task.status),
      ),
    );
  }

  VoidCallback _retry(_Rows<Object?> rows, VoidCallback load) => () {
    setState(() {
      rows
        ..failed = false
        ..items = null;
    });
    load();
  };
}
