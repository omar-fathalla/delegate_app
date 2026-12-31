import 'package:delegate_app/features/tasks/presentation/widgets/task_checklist_widgets.dart';
import 'package:delegate_app/core/messages/delegate_message_view.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/core/design/widgets/pull_to_refresh.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_image_widgets.dart';
import 'package:collection/collection.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;

class DelegateTasksScreen extends StatefulWidget {
  final Delegate delegate;

  /// Inside the desktop shell (TAS-1162): no app bar of its own, the filter
  /// on a toolbar and the cards beside each other.
  final bool desktop;

  const DelegateTasksScreen({
    super.key,
    required this.delegate,
    this.desktop = false,
  });

  @override
  State<DelegateTasksScreen> createState() => _DelegateTasksScreenState();
}

/// The list filter (C-06 connected ButtonGroup): open, done or all.
enum _TaskFilter { open, done, all }

/// TAS-498: pull-to-refresh ends with the refresh itself: the first list
/// or load error after the refresh starts loading. A page load or a save
/// that lands first, and a failed save (`fromSave`), do not end it.
@visibleForTesting
Future<DelegateTasksState> waitForTasksRefresh(
  Stream<DelegateTasksState> states,
) {
  return states
      .skipWhile((s) => s is! DelegateTasksLoading)
      .firstWhere(
        (s) =>
            s is DelegateTasksLoaded ||
            (s is DelegateTasksError && !s.fromSave),
      );
}

class _DelegateTasksScreenState extends State<DelegateTasksScreen> {
  final ScrollController _scrollController = ScrollController();
  _TaskFilter _filter = _TaskFilter.open;

  /// Statuses sent and not answered yet, by task: a second press on the same
  /// button must not save (and notify the sender) twice (TAS-1182).
  final Map<String, TaskStatus> _saving = {};

  void _updateStatus(TaskEntity task, TaskStatus newStatus) {
    if (_saving[task.uid] == newStatus) return;
    _saving[task.uid] = newStatus;
    context.read<DelegateTasksBloc>().add(
      UpdateTaskStatusRequested(
        organizationId: widget.delegate.organizationUID,
        taskId: task.uid,
        newStatus: newStatus,
        task: task,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_isBottom) _loadMore();
  }

  void _loadMore() => context.read<DelegateTasksBloc>().add(
    LoadMoreDelegateTasksRequested(
      organizationId: widget.delegate.organizationUID,
      delegateId: widget.delegate.uid,
      companyId: widget.delegate.companyUID,
      delegateRoleName: widget.delegate.role.name,
    ),
  );

  bool get _isBottom {
    if (!_scrollController.hasClients) return false;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.offset;
    return currentScroll >= (maxScroll * 0.9);
  }

  /// TAS-387: always load every status; the filter is local, so «المفتوحة»
  /// can hold pending and in-progress together.
  void _loadTasks() {
    _saving.clear();
    context.read<DelegateTasksBloc>().add(
      LoadDelegateTasksRequested(
        organizationId: widget.delegate.organizationUID,
        delegateId: widget.delegate.uid,
        companyId: widget.delegate.companyUID,
        delegateRoleName: widget.delegate.role.name,
      ),
    );
  }

  Future<void> _refresh() async {
    final bloc = context.read<DelegateTasksBloc>();
    final done = waitForTasksRefresh(bloc.stream);
    _loadTasks();
    try {
      await done.timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Widget _filterGroup(AppLocalizations l10n, {bool expand = true}) =>
      BlocBuilder<DelegateTasksBloc, DelegateTasksState>(
        // A failed save is followed by the list again (bloc); the
        // counter ignores the error in between.
        buildWhen: (previous, current) =>
            !(current is DelegateTasksError && current.fromSave),
        builder: (context, state) {
          final tasks = state is DelegateTasksLoaded
              ? state.tasks
              : const <TaskEntity>[];
          final open = tasks.where(_isOpen).length;
          return ButtonGroup<_TaskFilter>(
            key: const Key('tasks_filter'),
            variant: ButtonGroupVariant.connected,
            expand: expand,
            selected: {_filter},
            onSelectionChanged: (v) => setState(() => _filter = v.first),
            items: [
              ButtonGroupItem(
                key: const Key('tasks_filter_open'),
                value: _TaskFilter.open,
                label: '${l10n.tasksFilterOpen} ${Bidi.ltr('$open')}',
              ),
              ButtonGroupItem(
                key: const Key('tasks_filter_done'),
                value: _TaskFilter.done,
                label: l10n.tasksFilterDone,
              ),
              ButtonGroupItem(
                key: const Key('tasks_filter_all'),
                value: _TaskFilter.all,
                label: l10n.all,
              ),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    if (widget.desktop) {
      return DesktopContent(
        maxWidth: DesktopContent.tableWidth,
        builder: (context, margin, width) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: margin),
              child: DesktopToolbar(
                leading: [_filterGroup(l10n, expand: false)],
                actions: [
                  IconButton(
                    key: const Key('tasks_desktop_refresh'),
                    tooltip: l10n.refreshAction,
                    onPressed: _loadTasks,
                    icon: const Icon(Symbols.refresh_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _buildList(
                l10n,
                margin: margin,
                columns: desktopCardColumns(context, width),
                table: DesktopTable.fits(context, width),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(l10n.tasks),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              TashilSpacing.page,
              0,
              TashilSpacing.page,
              TashilSpacing.sm,
            ),
            child: _filterGroup(l10n),
          ),
        ),
      ),
      body: _buildList(l10n),
    );
  }

  /// The tasks under the filter; [columns] cards beside each other on a
  /// desktop page.
  Widget _buildList(
    AppLocalizations l10n, {
    double margin = TashilSpacing.page,
    int columns = 1,
    bool table = false,
  }) {
    return BlocConsumer<DelegateTasksBloc, DelegateTasksState>(
      // TAS-467 review: a failed save shows its dialog (listener) and
      // keeps the list on screen; it must not replace it with an error.
      buildWhen: (previous, current) =>
          !(current is DelegateTasksError && current.fromSave),
      listener: (context, state) {
        if (state is TaskStatusUpdateSuccess ||
            (state is DelegateTasksError && state.fromSave)) {
          _saving.clear();
        }
        if (state is TaskStatusUpdateSuccess) {
          showTashilSnackBar(
            context,
            state.newStatus == TaskStatus.completed
                ? l10n.taskCompletedConfirmed
                : l10n.taskStarted,
          );
          _loadTasks();
        } else if (state is DelegateTasksError) {
          final problem = state.problem;
          if (problem != null) {
            // TAS-467 (6.3): the delegate's message.
            showDelegateMessage(
              context,
              problem.problem,
              args: problem.args,
              canRetry: false,
            );
          } else {
            showTashilSnackBar(context, state.message);
          }
        }
      },
      builder: (context, state) {
        if (state is DelegateTasksInitial) {
          _loadTasks();
        }
        if (state is DelegateTasksInitial || state is DelegateTasksLoading) {
          return ListView(
            key: const Key('tasks_skeleton'),
            padding: EdgeInsets.symmetric(
              horizontal: margin,
              vertical: TashilSpacing.page,
            ),
            children: const [
              SummaryCardSkeleton(),
              SummaryCardSkeleton(),
              SummaryCardSkeleton(),
            ],
          );
        }
        if (state is DelegateTasksError) {
          return Center(
            child: EmptyState(
              key: const Key('tasks_error'),
              icon: Symbols.error_outline_rounded,
              title: state.message,
              action: FilledButton.tonalIcon(
                onPressed: _loadTasks,
                icon: const Icon(Symbols.refresh_rounded),
                label: Text(l10n.retry),
              ),
            ),
          );
        }
        if (state is! DelegateTasksLoaded) return const SizedBox.shrink();

        final groups = _groupTasks(state.tasks, l10n);
        final items = <Widget>[];
        var index = 0;
        for (final (title, tasks) in groups) {
          items.add(_GroupHeader(title: title, count: tasks.length));
          if (table) {
            final tableColumns = _taskColumns(l10n);
            items.add(DesktopTableHeader(columns: tableColumns));
            for (final t in tasks) {
              items.add(
                _TaskCard(
                  key: ValueKey('task_row_${t.uid}'),
                  task: t,
                  onStatus: _updateStatus,
                  delegate: widget.delegate,
                  organizationId: widget.delegate.organizationUID,
                  tableColumns: tableColumns,
                  lastRow: t == tasks.last,
                ),
              );
            }
            continue;
          }
          for (final row in tasks.slices(columns)) {
            items.add(
              M3StaggeredItem(
                index: index++,
                child: desktopCardRow([
                  for (final t in row)
                    _TaskCard(
                      task: t,
                      onStatus: _updateStatus,
                      delegate: widget.delegate,
                      organizationId: widget.delegate.organizationUID,
                    ),
                ], columns: columns),
              ),
            );
          }
        }

        return PullToRefresh(
          onRefresh: _refresh,
          child: items.isEmpty && state.hasReachedMax
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    const SizedBox(height: TashilSpacing.xxl * 2),
                    EmptyState(
                      key: const Key('tasks_empty'),
                      icon: Symbols.task_alt_rounded,
                      title: l10n.noTasksNow,
                      message: l10n.tasksAppearHere,
                    ),
                  ],
                )
              : ListView.builder(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsetsDirectional.fromSTEB(
                    margin,
                    0,
                    margin,
                    TashilSpacing.xxl,
                  ),
                  itemCount: items.length + (state.hasReachedMax ? 0 : 1),
                  itemBuilder: (context, i) {
                    if (i < items.length) return items[i];
                    // TAS-1175: the filter is local, so a page may add too
                    // few rows (or none) to scroll. Seeing the end loads the
                    // next page by itself.
                    if (state.loadMoreFailed) {
                      return Center(
                        child: TextButton.icon(
                          key: const Key('tasks_more_retry'),
                          onPressed: _loadMore,
                          icon: const Icon(Symbols.refresh_rounded),
                          label: Text(l10n.retry),
                        ),
                      );
                    }
                    if (!state.isLoadingMore) _loadMore();
                    return const Padding(
                      padding: EdgeInsets.all(TashilSpacing.lg),
                      child: Center(child: DelayedLoadingIndicator()),
                    );
                  },
                ),
        );
      },
    );
  }

  /// Overdue first, then the open ones by nearest due date, then the
  /// finished ones newest first (user review 27 Nov 2026).
  List<(String, List<TaskEntity>)> _groupTasks(
    List<TaskEntity> all,
    AppLocalizations l10n,
  ) {
    final overdue = <TaskEntity>[];
    final open = <TaskEntity>[];
    final done = <TaskEntity>[];
    for (final t in all) {
      if (!_isOpen(t)) {
        done.add(t);
      } else if (_overdueDays(t) > 0) {
        overdue.add(t);
      } else {
        open.add(t);
      }
    }
    overdue.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    open.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    done.sort(
      (a, b) =>
          (b.completedAt ?? b.dueDate).compareTo(a.completedAt ?? a.dueDate),
    );
    return [
      if (_filter != _TaskFilter.done && overdue.isNotEmpty)
        (l10n.tasksGroupOverdue, overdue),
      if (_filter != _TaskFilter.done && open.isNotEmpty)
        (l10n.tasksGroupOpen, open),
      if (_filter != _TaskFilter.open && done.isNotEmpty)
        (l10n.tasksGroupDone, done),
    ];
  }
}

bool _isOpen(TaskEntity t) =>
    t.status == TaskStatus.pending || t.status == TaskStatus.inProgress;

/// Days an open task is past its due date (0 when on time).
int _overdueDays(TaskEntity t) {
  if (!_isOpen(t)) return 0;
  final today = DateUtils.dateOnly(DateTime.now());
  final due = DateUtils.dateOnly(t.dueDate);
  return due.isBefore(today) ? today.difference(due).inDays : 0;
}

/// A group title with its count (same style as «آخر النشاط» on home).
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, required this.count});
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        TashilSpacing.xs,
        TashilSpacing.lg,
        TashilSpacing.xs,
        TashilSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(child: Text(title, style: tt.titleSmall)),
          Text(
            Bidi.ltr('$count'),
            style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// The columns of the desktop tasks table (TAS-1166).
List<DesktopTableColumn> _taskColumns(AppLocalizations l10n) => [
  DesktopTableColumn(l10n.tableTask, flex: 6),
  DesktopTableColumn(l10n.hrTabsColStatus, flex: 3),
  DesktopTableColumn(l10n.taskPriority, flex: 2, showFrom: 960),
  DesktopTableColumn(l10n.taskDueDate, flex: 3),
  DesktopTableColumn(l10n.helpVideosSteps, flex: 2, showFrom: 1000),
  DesktopTableColumn(l10n.taskFrom, flex: 3),
  DesktopTableColumn(l10n.ltColActions, width: 176),
];

/// TAS-387: one task as a SummaryCard (P-07). The due date is the value on
/// the end side; status, high priority and «متأخرة» are labels; the photo
/// is a small thumbnail; the next step is in the ⋮ menu (C-24).
class _TaskCard extends StatelessWidget {
  final TaskEntity task;
  final Delegate delegate;
  final String organizationId;

  /// Set on a wide desktop page: the task is one line of a table (TAS-1166).
  final List<DesktopTableColumn>? tableColumns;
  final bool lastRow;
  final void Function(TaskEntity task, TaskStatus newStatus) onStatus;

  const _TaskCard({
    super.key,
    this.tableColumns,
    this.lastRow = false,
    required this.task,
    required this.delegate,
    required this.organizationId,
    required this.onStatus,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final overdue = _overdueDays(task);
    final open = _isOpen(task);

    final today = DateUtils.dateOnly(DateTime.now());
    final dueIn = DateUtils.dateOnly(task.dueDate).difference(today).inDays;
    // The date stays short on the end side; how near it is goes under it
    // (a long word there squeezed the title).
    final day = DateFormat('d MMM', locale);
    final String dueValue = day.format(task.dueDate);
    // TAS-1108: only a real finish time reads «اتنفذت». An old finished task
    // without one, or a cancelled task, shows no date.
    final doneAt = task.status == TaskStatus.completed
        ? task.completedAt
        : null;
    final String dueCaption = overdue > 0
        ? l10n.taskLateBy(overdue)
        : dueIn == 0
        ? l10n.today
        : l10n.taskDueInDays(dueIn);

    final next = switch (task.status) {
      TaskStatus.pending => TaskStatus.inProgress,
      // TAS-1105: no quick «تم» while required steps are left; the details
      // screen says which.
      TaskStatus.inProgress when !task.checklistAllowsDone => null,
      TaskStatus.inProgress => TaskStatus.completed,
      _ => null,
    };

    final thumbnail = task.hasImage
        ? IgnorePointer(
            child: SizedBox.square(
              dimension: 44,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: cs.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Symbols.assignment_rounded,
                      size: 20,
                      color: cs.onPrimary,
                    ),
                  ),
                  TaskImageThumbnail(
                    key: ValueKey('task_thumb_${task.uid}'),
                    imagePath: task.resolvedImagePaths.first,
                    taskId: task.uid,
                    organizationId: organizationId,
                    height: 44,
                  ),
                ],
              ),
            ),
          )
        : null;

    if (tableColumns case final columns?) {
      return DesktopTableRow(
        columns: columns,
        last: lastRow,
        onTap: () => _open(context),
        cells: [
          Row(
            children: [
              if (thumbnail != null) ...[
                thumbnail,
                const SizedBox(width: TashilSpacing.sm),
              ],
              Expanded(
                child: DesktopTableText(
                  task.title,
                  detail: task.description,
                  strong: true,
                ),
              ),
            ],
          ),
          _StatusSmallChip(status: task.status),
          if (task.priority == TaskPriority.high && open)
            SummaryLabel(
              l10n.high,
              container: cs.tertiaryContainer,
              onContainer: cs.onTertiaryContainer,
            )
          else
            DesktopTableText(switch (task.priority) {
              TaskPriority.high => l10n.high,
              TaskPriority.medium => l10n.medium,
              TaskPriority.low => l10n.low,
            }, color: cs.onSurfaceVariant),
          if (overdue > 0)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesktopTableText(dueValue),
                SummaryLabel(
                  key: ValueKey('task_overdue_${task.uid}'),
                  dueCaption,
                  container: cs.errorContainer,
                  onContainer: cs.onErrorContainer,
                ),
              ],
            )
          else if (open)
            DesktopTableText(dueValue, detail: dueCaption)
          else if (doneAt != null)
            DesktopTableText(day.format(doneAt), detail: l10n.taskDoneAt)
          else
            DesktopTableText('—', color: cs.onSurfaceVariant),
          if (task.hasChecklist)
            TaskChecklistProgressLabel(items: task.checklist)
          else
            DesktopTableText('—', color: cs.onSurfaceVariant),
          DesktopTableText(
            task.createdByName.trim().isEmpty ? '—' : task.createdByName.trim(),
          ),
          if (next == null)
            const SizedBox.shrink()
          else
            FilledButton.tonalIcon(
              key: ValueKey('task_quick_${next.name}_${task.uid}'),
              onPressed: () => onStatus(task, next),
              icon: Icon(
                next == TaskStatus.completed
                    ? Symbols.task_alt_rounded
                    : Symbols.play_arrow_rounded,
              ),
              label: Text(
                next == TaskStatus.completed ? l10n.taskFinish : l10n.taskStart,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      );
    }

    return SummaryCard(
      key: ValueKey('task_card_${task.uid}'),
      icon: Symbols.assignment_rounded,
      // The photo as a small thumbnail over the task icon, so the icon
      // still shows when the viewer may not read the photo.
      leading: thumbnail,
      title: task.title,
      subtitle: task.description,
      labels: [
        _StatusSmallChip(status: task.status),
        if (task.hasChecklist)
          TaskChecklistProgressLabel(
            key: ValueKey('task_checklist_progress_${task.uid}'),
            items: task.checklist,
          ),
        if (task.priority == TaskPriority.high && open)
          SummaryLabel(
            l10n.high,
            container: cs.tertiaryContainer,
            onContainer: cs.onTertiaryContainer,
          ),
        if (overdue > 0)
          SummaryLabel(
            key: ValueKey('task_overdue_${task.uid}'),
            l10n.taskOverdueLabel,
            container: cs.errorContainer,
            onContainer: cs.onErrorContainer,
          ),
      ],
      // The date and the sender go across the card under a divider, so the
      // title keeps the width (a big date on the end squeezed it).
      facts: [
        if (open)
          SummaryFact(
            icon: Symbols.event_rounded,
            label: l10n.taskDueDate,
            value: '$dueValue • $dueCaption',
          )
        else if (doneAt != null)
          SummaryFact(
            icon: Symbols.task_alt_rounded,
            label: l10n.taskDoneAt,
            value: day.format(doneAt),
          ),
        if (task.createdByName.trim().isNotEmpty)
          SummaryFact(
            icon: Symbols.person_rounded,
            label: l10n.taskFrom,
            value: task.createdByName.trim(),
          ),
      ],
      action: next == null
          ? null
          : MenuAnchor(
              builder: (context, controller, _) => IconButton(
                key: ValueKey('task_menu_${task.uid}'),
                icon: const Icon(Symbols.more_vert_rounded),
                tooltip: MaterialLocalizations.of(context).showMenuTooltip,
                onPressed: () =>
                    controller.isOpen ? controller.close() : controller.open(),
              ),
              menuChildren: [
                MenuItemButton(
                  key: ValueKey('task_quick_${next.name}_${task.uid}'),
                  leadingIcon: Icon(
                    next == TaskStatus.completed
                        ? Symbols.task_alt_rounded
                        : Symbols.play_arrow_rounded,
                  ),
                  onPressed: () => onStatus(task, next),
                  child: Text(
                    next == TaskStatus.completed
                        ? l10n.taskFinish
                        : l10n.taskStart,
                  ),
                ),
              ],
            ),
      onTap: () => _open(context),
    );
  }

  Future<void> _open(BuildContext context) async {
    await context.push(
      '/task-details',
      extra: {
        'task': task,
        'isAdmin': false,
        'organizationId': organizationId,
        'currentUserId': delegate.uid,
        'currentUserRole': delegate.role.name,
        'currentUserCompanyId': delegate.companyUID,
        'currentUserName': delegate.fullName,
      },
    );
    if (context.mounted) {
      context.read<DelegateTasksBloc>().add(
        LoadDelegateTasksRequested(
          organizationId: organizationId,
          delegateId: delegate.uid,
          companyId: delegate.companyUID,
          delegateRoleName: delegate.role.name,
        ),
      );
    }
  }
}

/// Compact read-only label: a container role with its on colour.
class _TaskLabel extends StatelessWidget {
  const _TaskLabel({
    required this.text,
    required this.container,
    required this.onContainer,
    this.icon,
  });
  final String text;
  final Color container;
  final Color onContainer;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: TashilSpacing.sm,
        vertical: TashilSpacing.xs / 2,
      ),
      decoration: BoxDecoration(
        color: container,
        borderRadius: BorderRadius.circular(TashilRadius.small),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: onContainer),
            const SizedBox(width: TashilSpacing.xs),
          ],
          Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: onContainer),
          ),
        ],
      ),
    );
  }
}

/// Task status as a compact label. Completed is success, in progress the
/// secondary container, pending and cancelled neutral (cancelled is not an
/// error).
class _StatusSmallChip extends StatelessWidget {
  final TaskStatus status;

  const _StatusSmallChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = Theme.of(context).extension<TashilSemanticColors>();
    final (Color bg, Color fg, IconData icon) = switch (status) {
      // Visible on the card (was surfaceContainerHighest = the card).
      TaskStatus.pending => (
        cs.surface,
        cs.onSurfaceVariant,
        Icons.access_time_rounded,
      ),
      TaskStatus.inProgress => (
        cs.secondaryContainer,
        cs.onSecondaryContainer,
        Icons.sync_rounded,
      ),
      TaskStatus.completed => (
        sem?.successContainer ?? cs.primaryContainer,
        sem?.onSuccessContainer ?? cs.onPrimaryContainer,
        Icons.check_circle_rounded,
      ),
      TaskStatus.cancelled => (
        cs.surface,
        cs.onSurfaceVariant,
        Icons.block_rounded,
      ),
    };
    return _TaskLabel(
      text: _getStatusLabel(context, status),
      container: bg,
      onContainer: fg,
      icon: icon,
    );
  }

  String _getStatusLabel(BuildContext context, TaskStatus status) {
    final l10n = AppLocalizations.of(context)!;
    switch (status) {
      case TaskStatus.pending:
        return l10n.taskPending;
      case TaskStatus.inProgress:
        return l10n.taskInProgress;
      case TaskStatus.completed:
        return l10n.taskCompleted;
      case TaskStatus.cancelled:
        return l10n.taskCancelled;
    }
  }
}
