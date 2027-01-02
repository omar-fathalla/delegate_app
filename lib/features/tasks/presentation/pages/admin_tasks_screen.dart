import 'package:delegate_app/core/utils/day_label.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_checklist_widgets.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/features/tasks/domain/task_assignee_label.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_image_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/l10n/short_time.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_state.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/features/tasks/presentation/pages/create_task_screen.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:intl/intl.dart';

class AdminTasksScreen extends StatefulWidget {
  final Delegate adminDelegate;

  /// Inside the manager's desktop shell (TAS-1167): no app bar or FAB, the
  /// filter and «إنشاء مهمة» on one toolbar row and the tasks in a table.
  final bool desktop;

  const AdminTasksScreen({
    super.key,
    required this.adminDelegate,
    this.desktop = false,
  });

  @override
  State<AdminTasksScreen> createState() => _AdminTasksScreenState();
}

class _AdminTasksScreenState extends State<AdminTasksScreen> {
  final ScrollController _scrollController = ScrollController();

  /// Kept here: this State is above the provider, so `context.read` in the
  /// scroll listener never found it and no second page was ever read.
  late final AdminTasksBloc _bloc = di.sl<AdminTasksBloc>();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _bloc.close();
    super.dispose();
  }

  void _onScroll() {
    if (_isBottom) _loadMore();
  }

  void _loadMore() => _bloc.add(
    LoadMoreAdminTasksRequested(
      organizationId: widget.adminDelegate.organizationUID,
      companyId: widget.adminDelegate.companyUID,
      adminId: widget.adminDelegate.uid,
      adminRoleName: widget.adminDelegate.role.name,
    ),
  );

  /// End of the list when the next page did not load (TAS-1180).
  Widget _loadMoreRetry() => Padding(
    padding: const EdgeInsets.all(TashilSpacing.lg),
    child: Center(
      child: TextButton.icon(
        onPressed: _loadMore,
        icon: const Icon(Icons.refresh_rounded),
        label: Text(AppLocalizations.of(context)!.retry),
      ),
    ),
  );

  bool get _isBottom {
    if (!_scrollController.hasClients) return false;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.offset;
    return currentScroll >= (maxScroll * 0.9);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _bloc,
      child: Builder(
        builder: (context) {
          if (widget.desktop) return _buildDesktop(context);
          final l10n = AppLocalizations.of(context)!;
          final theme = Theme.of(context);
          // Web HR shell (TAS-155): filters and «إنشاء مهمة» share one
          // toolbar row, and the form opens as an inner page.
          final inShell = HrInnerPageHost.maybeOf(context) != null;
          // TAS-627: inside AdminMainScreen the FAB is drawn on the shell
          // Scaffold, so a snackbar that stays until closed floats above it.
          final Widget? fab = inShell
              ? null
              : FloatingActionButton.extended(
                  heroTag: 'admin_tasks_add_task_fab',
                  tooltip: l10n.createTask,
                  onPressed: () => _openCreateTask(context, inShell: false),
                  icon: const Icon(Icons.add_task_rounded),
                  label: Text(l10n.createTask),
                );
          final shellHosted = ShellFabHost.maybeOf(context) != null;
          final scaffold = Scaffold(
            appBar: inShell
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(64),
                    child: _ShellToolbar(
                      adminDelegate: widget.adminDelegate,
                      onCreate: () => _openCreateTask(context, inShell: true),
                    ),
                  )
                : AppBar(
                    // The shell that hosts it as a tab shows its own title.
                    title: shellHosted
                        ? const SizedBox.shrink()
                        : Text(l10n.adminMenuTasksManagement),
                    bottom: PreferredSize(
                      preferredSize: const Size.fromHeight(64),
                      child: _FilterBar(adminDelegate: widget.adminDelegate),
                    ),
                  ),
            body: BlocBuilder<AdminTasksBloc, AdminTasksState>(
              builder: (context, state) {
                if (state is AdminTasksInitial) {
                  context.read<AdminTasksBloc>().add(
                    LoadAdminTasksRequested(
                      organizationId: widget.adminDelegate.organizationUID,
                      companyId: widget.adminDelegate.companyUID,
                      adminId: widget.adminDelegate.uid,
                      adminRoleName: widget.adminDelegate.role.name,
                    ),
                  );
                  return const Center(child: CircularProgressIndicator());
                }
                if (state is AdminTasksLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state is AdminTasksError) {
                  return Center(child: Text(state.message));
                }
                if (state is AdminTasksLoaded) {
                  if (state.tasks.isEmpty) {
                    return _NoTasksView(theme: theme, l10n: l10n);
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    itemCount: state.hasReachedMax
                        ? state.tasks.length
                        : state.tasks.length + 1,
                    itemBuilder: (context, index) {
                      if (index >= state.tasks.length) {
                        if (state.loadMoreFailed) return _loadMoreRetry();
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16.0),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }

                      final task = state.tasks[index];
                      final prevTask = index > 0
                          ? state.tasks[index - 1]
                          : null;

                      final showHeader =
                          prevTask == null ||
                          !_isSameDay(task.createdAt, prevTask.createdAt);

                      if (showHeader) {
                        return M3StaggeredItem(
                          index: index,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _DateHeader(date: task.createdAt),
                              _TaskCard(
                                task: task,
                                adminDelegate: widget.adminDelegate,
                              ),
                            ],
                          ),
                        );
                      }

                      return M3StaggeredItem(
                        index: index,
                        child: _TaskCard(
                          task: task,
                          adminDelegate: widget.adminDelegate,
                        ),
                      );
                    },
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            floatingActionButton: shellHosted ? null : fab,
          );
          return ShellFab(fab: shellHosted ? fab : null, child: scaffold);
        },
      ),
    );
  }

  /// The list again under [status] (the desktop page keeps its filter).
  void _load(BuildContext context, TaskStatus? status) =>
      _FilterBar.updateFilter(context, widget.adminDelegate, status);

  Future<void> _createOnDesktop(BuildContext context) async {
    final bloc = context.read<AdminTasksBloc>();
    await showDesktopPageDialog<void>(
      context,
      barrierDismissible: false,
      page: CreateTaskScreen(adminDelegate: widget.adminDelegate),
    );
    if (context.mounted) _load(context, bloc.state.statusFilter);
  }

  Future<void> _openOnDesktop(BuildContext context, TaskEntity task) async {
    final bloc = context.read<AdminTasksBloc>();
    await openAdminTaskDetails(context, task, widget.adminDelegate);
    if (context.mounted) _load(context, bloc.state.statusFilter);
  }

  Widget _buildDesktop(BuildContext context) => DesktopContent(
    maxWidth: DesktopContent.tableWidth,
    builder: (context, margin, width) =>
        BlocBuilder<AdminTasksBloc, AdminTasksState>(
          builder: (context, state) {
            final l10n = AppLocalizations.of(context)!;
            if (state is AdminTasksInitial) _load(context, null);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: margin),
                  child: DesktopToolbar(
                    leading: [
                      ButtonGroup<TaskStatus?>(
                        key: const Key('admin_tasks_desktop_filter'),
                        variant: ButtonGroupVariant.connected,
                        expand: false,
                        selected: {state.statusFilter},
                        onSelectionChanged: (v) => _load(context, v.single),
                        items: [
                          ButtonGroupItem(value: null, label: l10n.all),
                          for (final status in TaskStatus.values)
                            ButtonGroupItem(
                              value: status,
                              label: taskStatusName(l10n, status),
                            ),
                        ],
                      ),
                    ],
                    actions: [
                      IconButton(
                        key: const Key('admin_tasks_desktop_refresh'),
                        tooltip: l10n.refreshAction,
                        onPressed: () => _load(context, state.statusFilter),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                      FilledButton.icon(
                        key: const Key('admin_tasks_create_button'),
                        onPressed: () => _createOnDesktop(context),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(l10n.createTask),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _desktopList(context, state, margin, width)),
              ],
            );
          },
        ),
  );

  Widget _desktopList(
    BuildContext context,
    AdminTasksState state,
    double margin,
    double width,
  ) {
    final l10n = AppLocalizations.of(context)!;
    if (state is AdminTasksError) {
      return Center(
        child: EmptyState(
          icon: Icons.error_outline_rounded,
          title: state.message,
          action: FilledButton.tonalIcon(
            onPressed: () => _load(context, state.statusFilter),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l10n.retry),
          ),
        ),
      );
    }
    if (state is! AdminTasksLoaded) {
      return const Center(child: DelayedLoadingIndicator());
    }
    final tasks = state.tasks;
    if (tasks.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.task_alt_rounded,
          title: l10n.noTasksFound,
        ),
      );
    }
    final table = DesktopTable.fits(context, width);
    final columns = _taskColumns(l10n);
    final header = table ? 1 : 0;
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsetsDirectional.fromSTEB(
        margin,
        0,
        margin,
        TashilSpacing.xxl,
      ),
      itemCount: header + tasks.length + (state.hasReachedMax ? 0 : 1),
      itemBuilder: (context, index) {
        final i = index - header;
        if (i < 0) return DesktopTableHeader(columns: columns);
        if (i >= tasks.length) {
          // On a tall window the first page does not scroll.
          if (state.loadMoreFailed) return _loadMoreRetry();
          if (!state.isLoadingMore) _loadMore();
          return const Padding(
            padding: EdgeInsets.all(TashilSpacing.lg),
            child: Center(child: DelayedLoadingIndicator()),
          );
        }
        final task = tasks[i];
        if (table) {
          return _taskRow(context, task, columns, last: i == tasks.length - 1);
        }
        return _TaskCard(
          task: task,
          adminDelegate: widget.adminDelegate,
          onTap: () => _openOnDesktop(context, task),
        );
      },
    );
  }

  static List<DesktopTableColumn> _taskColumns(AppLocalizations l10n) => [
    DesktopTableColumn(l10n.tableTask, flex: 7),
    DesktopTableColumn(l10n.ltColDelegate, flex: 4),
    DesktopTableColumn(l10n.hrTabsColStatus, flex: 3),
    DesktopTableColumn(l10n.helpVideosSteps, flex: 2),
    DesktopTableColumn(l10n.taskCreatedColumn, flex: 3),
    const DesktopTableColumn('', width: 56),
  ];

  Widget _taskRow(
    BuildContext context,
    TaskEntity task,
    List<DesktopTableColumn> columns, {
    required bool last,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return DesktopTableRow(
      key: ValueKey('admin_task_row_${task.uid}'),
      columns: columns,
      last: last,
      onTap: () => _openOnDesktop(context, task),
      cells: [
        DesktopTableText(task.title, detail: task.description, strong: true),
        DesktopTableText(_assignee(l10n, task)),
        TaskStatusLabel(status: task.status),
        if (task.hasChecklist)
          TaskChecklistProgressLabel(
            key: ValueKey('task_checklist_progress_${task.uid}'),
            items: task.checklist,
          )
        else
          DesktopTableText('—', color: muted),
        DesktopTableText(
          dayLabelFormat(context, [task.createdAt]).format(task.createdAt),
          detail: shortTime(context, task.createdAt),
        ),
        Icon(Icons.chevron_right_rounded, color: muted),
      ],
    );
  }

  void _openCreateTask(BuildContext context, {required bool inShell}) {
    final Future<void> opened;
    if (inShell) {
      opened = pushHrInnerPage<void>(
        context,
        title: AppLocalizations.of(context)!.createTask,
        builder: (_, shell) => CreateTaskScreen(
          adminDelegate: widget.adminDelegate,
          showAppBar: !shell,
        ),
      );
    } else if (HrInnerPageTracker.maybeOf(context) != null) {
      // Narrow web HR shell (TAS-189): full screen as before, counted in
      // the URL so the browser back button closes it.
      opened = pushHrInnerPage<void>(
        context,
        title: AppLocalizations.of(context)!.createTask,
        builder: (_, _) =>
            CreateTaskScreen(adminDelegate: widget.adminDelegate),
      );
    } else {
      opened = Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) =>
              CreateTaskScreen(adminDelegate: widget.adminDelegate),
        ),
      );
    }
    opened.then((_) {
      if (!context.mounted) return;
      context.read<AdminTasksBloc>().add(
        LoadAdminTasksRequested(
          organizationId: widget.adminDelegate.organizationUID,
          companyId: widget.adminDelegate.companyUID,
          adminId: widget.adminDelegate.uid,
          adminRoleName: widget.adminDelegate.role.name,
        ),
      );
    });
  }

  bool _isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }
}

/// Web HR shell toolbar: all status filters in one row, and the primary
/// «إنشاء مهمة» button with its label at the end.
class _ShellToolbar extends StatelessWidget {
  final Delegate adminDelegate;
  final VoidCallback onCreate;

  const _ShellToolbar({required this.adminDelegate, required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: BlocBuilder<AdminTasksBloc, AdminTasksState>(
                builder: (context, state) {
                  final current = state.statusFilter;
                  final options = <(String, TaskStatus?)>[
                    (l10n.all, null),
                    (l10n.taskPending, TaskStatus.pending),
                    (l10n.taskInProgress, TaskStatus.inProgress),
                    (l10n.taskCompleted, TaskStatus.completed),
                    (l10n.taskCancelled, TaskStatus.cancelled),
                  ];
                  return SingleChildScrollView(
                    key: const ValueKey('admin_tasks_shell_filters'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (label, status) in options) ...[
                          FilterChip(
                            label: Text(label),
                            selected: current == status,
                            onSelected: (_) => _FilterBar.updateFilter(
                              context,
                              adminDelegate,
                              status,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              key: const ValueKey('admin_tasks_create_button'),
              onPressed: onCreate,
              icon: const Icon(Icons.add_task_rounded),
              label: Text(l10n.createTask),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  final Delegate adminDelegate;

  const _FilterBar({required this.adminDelegate});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return BlocBuilder<AdminTasksBloc, AdminTasksState>(
      builder: (context, state) {
        final currentFilter = state.statusFilter;

        // TAS-1166: every status in one row, in the order of the work.
        return SingleChildScrollView(
          key: const ValueKey('admin_tasks_filters'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 12),
          child: Row(
            children: [
              for (final (label, status) in <(String, TaskStatus?)>[
                (l10n.all, null),
                (l10n.taskPending, TaskStatus.pending),
                (l10n.taskInProgress, TaskStatus.inProgress),
                (l10n.taskCompleted, TaskStatus.completed),
                (l10n.taskCancelled, TaskStatus.cancelled),
              ]) ...[
                FilterChip(
                  label: Text(label),
                  selected: currentFilter == status,
                  onSelected: (_) => _updateFilter(context, status),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        );
      },
    );
  }

  void _updateFilter(BuildContext context, TaskStatus? status) =>
      updateFilter(context, adminDelegate, status);

  static void updateFilter(
    BuildContext context,
    Delegate adminDelegate,
    TaskStatus? status,
  ) {
    context.read<AdminTasksBloc>().add(
      StatusFilterChanged(
        organizationId: adminDelegate.organizationUID,
        companyId: adminDelegate.companyUID,
        status: status,
        adminId: adminDelegate.uid,
        adminRoleName: adminDelegate.role.name,
      ),
    );
  }
}

class _DateHeader extends StatelessWidget {
  final DateTime date;

  const _DateHeader({required this.date});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    String text;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final checkDate = DateTime(date.year, date.month, date.day);

    if (checkDate == today) {
      text = l10n.today;
    } else if (checkDate == yesterday) {
      text = l10n.yesterday;
    } else {
      text = DateFormat.yMMMMd(
        Localizations.localeOf(context).toLanguageTag(),
      ).format(date);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _NoTasksView extends StatelessWidget {
  final ThemeData theme;
  final AppLocalizations l10n;

  const _NoTasksView({required this.theme, required this.l10n});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.task_alt_rounded,
              size: 48,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.noTasksFound,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.outline,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final TaskEntity task;
  final Delegate adminDelegate;

  /// Instead of opening the task and loading the whole list again.
  final VoidCallback? onTap;

  const _TaskCard({
    required this.task,
    required this.adminDelegate,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap:
            onTap ??
            () async {
              await openAdminTaskDetails(context, task, adminDelegate);
              if (context.mounted) {
                context.read<AdminTasksBloc>().add(
                  LoadAdminTasksRequested(
                    organizationId: adminDelegate.organizationUID,
                    companyId: adminDelegate.companyUID,
                    adminId: adminDelegate.uid,
                    adminRoleName: adminDelegate.role.name,
                  ),
                );
              }
            },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              // Priority indicator bar
              Container(
                width: 4,
                height: 40,
                decoration: BoxDecoration(
                  color: _getPriorityColor(theme, task.priority),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _assignee(l10n, task),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    TaskCardMeta(
                      hasImage: task.hasImage,
                      isEdited: task.isEdited,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _StatusSmallChip(status: task.status),
                  if (task.hasChecklist) ...[
                    const SizedBox(height: 4),
                    TaskChecklistProgressLabel(
                      key: ValueKey('task_checklist_progress_${task.uid}'),
                      items: task.checklist,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    DateFormat.Hm().format(task.createdAt),
                    style: HrFont.labelSmallOf(
                      context,
                    )?.copyWith(color: theme.colorScheme.outline),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getPriorityColor(ThemeData theme, TaskPriority priority) {
    switch (priority) {
      case TaskPriority.high:
        return theme.colorScheme.error;
      case TaskPriority.medium:
        return theme.colorScheme.tertiary;
      case TaskPriority.low:
        return theme.colorScheme.secondary;
    }
  }
}

class _StatusSmallChip extends StatelessWidget {
  final TaskStatus status;

  const _StatusSmallChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Color color;
    IconData icon;

    switch (status) {
      case TaskStatus.pending:
        color = theme.colorScheme.outline;
        icon = Icons.access_time_rounded;
        break;
      case TaskStatus.inProgress:
        color = theme.colorScheme.primary;
        icon = Icons.sync_rounded;
        break;
      case TaskStatus.completed:
        color = TashilSemanticColors.of(context).success;
        icon = Icons.check_circle_outline_rounded;
        break;
      case TaskStatus.cancelled:
        color = theme.colorScheme.error;
        icon = Icons.block_flipped;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 2),
          Text(
            taskStatusName(AppLocalizations.of(context)!, status),
            style: HrFont.labelSmallOf(
              context,
            )?.copyWith(color: color, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

String _assignee(AppLocalizations l10n, TaskEntity task) =>
    task.assignedTo == 'all'
    ? l10n.allDelegates
    : taskAssigneeLabel(
        assignedTo: task.assignedTo,
        assignedToName: task.assignedToName,
        l10n: l10n,
      );

String taskStatusName(AppLocalizations l10n, TaskStatus status) =>
    switch (status) {
      TaskStatus.pending => l10n.taskPending,
      TaskStatus.inProgress => l10n.taskInProgress,
      TaskStatus.completed => l10n.taskCompleted,
      TaskStatus.cancelled => l10n.taskCancelled,
    };

/// Opens a task as the staff member who manages it; completes when the
/// details close.
Future<void> openAdminTaskDetails(
  BuildContext context,
  TaskEntity task,
  Delegate admin,
) => context.push(
  '/task-details',
  extra: {
    'task': task,
    'isAdmin': true,
    // TAS-1194: the chain the task is stored in, not the viewer's.
    'organizationId': task.organizationId.isEmpty
        ? admin.organizationUID
        : task.organizationId,
    'currentUserId': admin.uid,
    'currentUserRole': admin.role.name,
    'currentUserCompanyId': admin.companyUID,
    'currentUserName': admin.fullName,
  },
);

/// A task's status in the desktop lists: the colours of the delegate's tasks.
class TaskStatusLabel extends StatelessWidget {
  const TaskStatusLabel({super.key, required this.status});

  final TaskStatus status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final semantic = TashilSemanticColors.of(context);
    final (container, onContainer) = switch (status) {
      TaskStatus.inProgress => (cs.secondaryContainer, cs.onSecondaryContainer),
      TaskStatus.completed => (
        semantic.successContainer,
        semantic.onSuccessContainer,
      ),
      _ => (cs.surface, cs.onSurfaceVariant),
    };
    return DesktopTableLabel(
      taskStatusName(AppLocalizations.of(context)!, status),
      container: container,
      onContainer: onContainer,
    );
  }
}
