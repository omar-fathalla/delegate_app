import 'dart:async';
import 'dart:math' as math;

import 'package:delegate_app/features/tasks/domain/task_assignee_label.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_checklist_widgets.dart';
import 'package:delegate_app/core/services/analytics_events.dart';
import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:delegate_app/core/l10n/full_day_date.dart';
import 'package:delegate_app/core/messages/delegate_message_view.dart';
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/date_time_fields.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/tasks/data/services/task_image_storage.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_proof.dart';
import 'package:delegate_app/features/tasks/domain/task_proof_paths.dart';

import 'package:delegate_app/features/tasks/presentation/widgets/task_image_widgets.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/usecases/delete_task.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/core/security/delegate_identity.dart';
import 'package:delegate_app/features/auth/presentation/go_role_home.dart';

class TaskDetailsScreen extends StatefulWidget {
  final TaskEntity task;
  final bool isAdmin;
  final String organizationId;

  /// Profile id of the signed-in staff member, compared with
  /// [TaskEntity.createdBy] alongside the Firebase Auth uid.
  final String? currentUserId;

  /// Test seam; defaults to the Firebase Auth uid.
  final String? authUidOverride;

  /// Role / company of the signed-in viewer, used for proof-photo access.
  final String? currentUserRole;
  final String? currentUserCompanyId;
  final String? currentUserName;

  /// Test seam for proof-photo reads and writes.
  final TaskRemoteDataSource? proofSource;

  /// App bar leading widget. Null keeps the default back arrow. TAS-527: the
  /// notification loader passes «back to home» when a push opened the page
  /// and nothing is under it, so there is no back arrow.
  final Widget? leading;

  const TaskDetailsScreen({
    super.key,
    required this.task,
    required this.isAdmin,
    required this.organizationId,
    this.currentUserId,
    this.authUidOverride,
    this.currentUserRole,
    this.currentUserCompanyId,
    this.currentUserName,
    this.proofSource,
    this.leading,
  });

  /// Tests swap in a fake Firestore for the completions reads (TAS-368).
  @visibleForTesting
  static TaskCompletions? debugCompletions;

  @override
  State<TaskDetailsScreen> createState() => _TaskDetailsScreenState();
}

class _TaskDetailsScreenState extends State<TaskDetailsScreen> {
  late TaskEntity _task;
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _notesController;
  late TaskStatus _currentStatus;
  late TaskPriority _currentPriority;
  late DateTime _dueDate;
  bool _isEditing = false;
  List<String> _editPaths = [];
  final List<String> _sessionUploads = [];
  bool _imageUploading = false;
  bool _editSaved = false;
  int _imageViewEpoch = 0;
  List<TaskProof> _visibleProofs = const [];
  List<String> _ownProofPaths = [];

  /// TAS-1194: the chain that holds the viewer's own proof, null while there
  /// is none. Someone in two of the task's chains did the work once, so their
  /// photos and progress go on where they started.
  String? _ownProofChain;

  String get _ownOrg => _ownProofChain ?? widget.organizationId;
  List<String> _savedOwnProofPaths = [];
  final List<String> _sessionProofUploads = [];
  bool _proofUploading = false;
  bool _proofSaved = false;
  int _proofViewEpoch = 0;

  /// TAS-368: how many recipients marked a shared task done (staff view).
  int? _completedCount;

  bool get _isShared => TaskCompletions.isShared(_task.assignedTo);

  /// TAS-1194: every chain with a copy of this task.
  List<String> get _chains => _task.chainsOr(widget.organizationId);

  /// TAS-1105: the step whose tick is being saved.
  String? _checklistBusy;

  /// TAS-1105: the sender's steps while editing (null = untouched).
  List<TaskChecklistItem>? _editChecklist;
  bool? _editRequireAll;

  /// TAS-1105: the assigned delegate ticks steps of its own (one-delegate)
  /// task until it is done or cancelled. Staff only read them.
  bool get _canTickChecklist =>
      !widget.isAdmin &&
      !_isShared &&
      _task.hasChecklist &&
      _currentStatus != TaskStatus.completed &&
      _currentStatus != TaskStatus.cancelled &&
      (_viewerId ?? '').isNotEmpty;

  /// TAS-1105: «تم» waits for every step when the sender asked for it.
  bool get _checklistBlocksDone =>
      !widget.isAdmin && !_task.checklistAllowsDone;

  int get _checklistLeft => _task.checklist.where((i) => !i.isCompleted).length;

  Future<void> _toggleChecklistItem(TaskChecklistItem item, bool done) async {
    // The id the rules accept as the caller, as for proofs (TAS-1109).
    final by = _selfWriteId;
    if (by == null || by.isEmpty || _checklistBusy != null) return;
    final before = _task;
    setState(() {
      _checklistBusy = item.id;
      _task = _task.copyWith(
        checklist: [
          for (final i in _task.checklist)
            if (i.id != item.id)
              i
            else if (done)
              i.copyWith(completedAt: DateTime.now(), completedBy: by)
            else
              i.copyWith(clearCompletion: true),
        ],
      );
    });
    try {
      await _proofs.setChecklistItemDone(
        organizationId: widget.organizationId,
        taskId: _task.uid,
        itemId: item.id,
        done: done,
        by: by,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _task = _task.copyWith(checklist: before.checklist));
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.taskChecklistSaveFailed,
      );
    } finally {
      if (mounted) setState(() => _checklistBusy = null);
    }
  }

  TaskCompletions? get _completions {
    final debug = TaskDetailsScreen.debugCompletions;
    if (debug != null) return debug;
    try {
      return TaskCompletions(FirebaseFirestore.instance);
    } catch (_) {
      return null;
    }
  }

  /// Shared task: the staff see how many finished it; a delegate sees its
  /// own progress, not a colleague's.
  Future<void> _loadCompletions() async {
    final comp = _completions;
    if (comp == null || !_isShared) return;
    try {
      if (widget.isAdmin) {
        final n = await comp.completedCountAcross(
          chainIds: _chains,
          taskId: _task.uid,
        );
        if (mounted) setState(() => _completedCount = n);
        return;
      }
      final self = _selfWriteId;
      if (self == null || _task.status == TaskStatus.cancelled) return;
      final mine = await comp.mineAcross(
        chainIds: _chains,
        taskId: _task.uid,
        selfId: self,
      );
      if (!mounted) return;
      setState(() {
        _task = _task.copyWith(
          status: mine?.status ?? TaskStatus.pending,
          notes: mine?.notes ?? '',
          completedAt: mine?.completedAt,
        );
        _currentStatus = _task.status;
        _notesController.text = _task.notes ?? '';
      });
    } catch (_) {
      // Keep what the list showed.
    }
  }

  /// Only the supervisor who sent the task may edit or delete it.
  bool get _isSender {
    if (!widget.isAdmin) return false;
    final createdBy = _task.createdBy;
    if (createdBy.isEmpty) return false;
    if (createdBy == widget.currentUserId) return true;
    final override = widget.authUidOverride;
    if (override != null) return createdBy == override;
    // TAS-28: Auth uid (old equality) or the delegateId claim.
    return DelegateIdentity.selfIds().contains(createdBy);
  }

  String? get _viewerId =>
      widget.currentUserId ??
      widget.authUidOverride ??
      DelegateIdentity.current();

  /// The id the rules accept as the caller (`isSelfId`: the Auth uid or the
  /// `delegateId` claim). Proof docs, proof paths and completions are keyed
  /// by it. A delegate in more than one company has one profile id per
  /// company (`delegateIds`), and [widget.currentUserId] is the profile of
  /// the active company; using it here named the proof doc after an id the
  /// rules refuse, while the photo itself was stored under the claim id
  /// («تعذّر رفع الصورة» on save).
  String? get _selfWriteId =>
      widget.authUidOverride ??
      DelegateIdentity.current() ??
      widget.currentUserId;

  bool get _canViewAllProofs {
    if (_isSender) return true;
    return isCompanySupervisorRole(widget.currentUserRole) &&
        (widget.currentUserCompanyId ?? '') == _task.companyId;
  }

  /// «إرفاق إثبات» only when the signed-in user may write proofs for this
  /// task: its assignee or an intended recipient, same company, not
  /// cancelled (B1; the server rules enforce the same).
  bool get _canEditOwnProofs {
    if (_viewerId == null || _viewerId!.isEmpty) return false;
    if (_isSender) return false;
    return canWriteTaskProof(
      role: widget.currentUserRole,
      viewerIds: [
        widget.currentUserId,
        widget.authUidOverride ?? DelegateIdentity.current(),
        if (widget.authUidOverride == null) ...DelegateIdentity.selfIds(),
      ],
      viewerCompanyId: widget.currentUserCompanyId,
      taskCompanyId: _task.companyId,
      assignedTo: _task.assignedTo,
      cancelled:
          _currentStatus == TaskStatus.cancelled ||
          _task.status == TaskStatus.cancelled,
    );
  }

  bool get _proofsChanged =>
      _ownProofPaths.join('\n') != _savedOwnProofPaths.join('\n');

  TaskRemoteDataSource get _proofs =>
      widget.proofSource ?? di.sl<TaskRemoteDataSource>();

  TaskImageStorage get _proofStorage =>
      TaskImageStorage.proof(organizationId: _ownOrg, taskId: _task.uid);

  TaskImageFetcher get _proofFetcher => TaskImageFetcher.proof();

  @override
  void initState() {
    super.initState();
    AnalyticsService.logEvent(AnalyticsEvents.taskOpened); // TAS-683
    _task = widget.task;
    _titleController = TextEditingController(text: _task.title);
    _descriptionController = TextEditingController(text: _task.description);
    _notesController = TextEditingController(text: _task.notes ?? '');
    _currentStatus = _task.status;
    _currentPriority = _task.priority;
    _dueDate = _task.dueDate;
    _loadProofs();
    _loadCompletions();
  }

  @override
  void dispose() {
    _statusPressed?.cancel();
    // Cancel / abandon must leave already-saved images intact. Only drop
    // uncommitted new uploads from this edit session.
    _discardUncommittedUploads();
    _discardUncommittedProofUploads();
    _titleController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _discardUncommittedUploads() {
    if (_editSaved) return;
    final keep = _task.resolvedImagePaths.toSet();
    for (final path in _sessionUploads) {
      if (path.isNotEmpty && !keep.contains(path)) {
        TaskImageStorage().deleteQuietly(path);
      }
    }
    _sessionUploads.clear();
  }

  void _discardUncommittedProofUploads() {
    if (_proofSaved) return;
    final keep = _savedOwnProofPaths.toSet();
    for (final path in _sessionProofUploads) {
      if (path.isNotEmpty && !keep.contains(path)) {
        _proofStorage.deleteQuietly(path);
      }
    }
    _sessionProofUploads.clear();
  }

  Future<void> _loadProofs() async {
    final uid = _selfWriteId;
    try {
      if (_canViewAllProofs) {
        final all = [
          for (final page in await Future.wait([
            for (final org in _chains)
              org == widget.organizationId
                  ? _proofs.listTaskProofs(org, _task.uid)
                  : nullIfRefused(_proofs.listTaskProofs(org, _task.uid)),
          ]))
            ...?page,
        ];
        if (!mounted) return;
        final own = [
          for (final p in all)
            if (p.uploaderUid == uid) p,
        ];
        final others = [
          for (final p in all)
            if (p.uploaderUid != uid && p.imagePaths.isNotEmpty) p,
        ];
        setState(() {
          _visibleProofs = others;
          _ownProofPaths = own.isEmpty
              ? []
              : List<String>.from(own.first.imagePaths);
          _ownProofChain = own.isEmpty || own.first.organizationId.isEmpty
              ? null
              : own.first.organizationId;
          _savedOwnProofPaths = List<String>.from(_ownProofPaths);
          _proofViewEpoch++;
        });
        return;
      }
      if (uid == null || uid.isEmpty) return;
      final found = await Future.wait([
        for (final org in {widget.organizationId, ..._chains})
          org == widget.organizationId
              ? _proofs.getTaskProof(org, _task.uid, uid)
              : nullIfRefused(_proofs.getTaskProof(org, _task.uid, uid)),
      ]);
      final mine = found.nonNulls.where((p) => !p.isEmpty).firstOrNull;
      if (!mounted) return;
      setState(() {
        _ownProofChain = mine == null || mine.organizationId.isEmpty
            ? null
            : mine.organizationId;
        _visibleProofs = const [];
        _ownProofPaths = List<String>.from(mine?.imagePaths ?? const []);
        _savedOwnProofPaths = List<String>.from(_ownProofPaths);
        _proofViewEpoch++;
      });
    } catch (_) {
      // Hide rather than show a broken-load error.
      if (!mounted) return;
      setState(() {
        _visibleProofs = const [];
      });
    }
  }

  Future<bool> _saveProofs() async {
    if (!_canEditOwnProofs || !_proofsChanged) return true;
    // Awaited like the upload (TaskImageStorage): a cold start has no
    // cached claim yet, and the doc id must match the stored paths.
    final uid =
        widget.authUidOverride ??
        await DelegateIdentity.resolve() ??
        _selfWriteId;
    if (uid == null) return false;
    try {
      await _proofs.saveTaskProof(
        organizationId: _ownOrg,
        taskId: _task.uid,
        uploaderUid: uid,
        imagePaths: List<String>.from(_ownProofPaths),
        companyUID: _task.companyId,
      );
      _savedOwnProofPaths = List<String>.from(_ownProofPaths);
      _sessionProofUploads.clear();
      _proofSaved = true;
      _proofViewEpoch++;
      return true;
    } catch (_) {
      return false;
    }
  }

  void _beginEditing() {
    _editPaths = List<String>.from(_task.resolvedImagePaths);
    _editChecklist = null;
    _editRequireAll = null;
    _sessionUploads.clear();
    _editSaved = false;
    _isEditing = true;
  }

  /// TAS-1182: a press while a save is still preparing (proof photos first)
  /// must not save a second time.
  bool _savePending = false;

  /// Start turns into Finish in the same place at once, so the second tap of
  /// a double press used to finish a task that had only just started. Time
  /// based, not until the save answers: without network that never comes, and
  /// the delegate must still be able to finish.
  static const _doublePress = Duration(seconds: 1);
  Timer? _statusPressed;

  void _pressStatus(BuildContext context, TaskStatus next) {
    if (_savePending || (_statusPressed?.isActive ?? false)) return;
    _statusPressed = Timer(_doublePress, () {});
    setState(() => _currentStatus = next);
    _saveChanges(context);
  }

  Future<void> _saveChanges(BuildContext context) async {
    if (_savePending) return;
    _savePending = true;
    try {
      await _save(context);
    } finally {
      _savePending = false;
    }
  }

  Future<void> _save(BuildContext context) async {
    if (_canEditOwnProofs && _proofsChanged) {
      final ok = await _saveProofs();
      if (!ok) {
        if (context.mounted) {
          showTashilSnackBar(
            context,
            AppLocalizations.of(context)!.taskImageUploadFailed,
          );
        }
        return;
      }
    }
    if (!context.mounted) return;
    // TAS-1105: no «تم» before every step when the sender asked for it
    // (the rules refuse it too). Covers every path that sets the status.
    if (!widget.isAdmin &&
        _currentStatus == TaskStatus.completed &&
        _task.status != TaskStatus.completed &&
        !_task.checklistAllowsDone) {
      setState(() => _currentStatus = _task.status);
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.taskChecklistStepsLeft(_checklistLeft),
      );
      return;
    }
    final original = _task.resolvedImagePaths;
    // Only the sender's edit form (_beginEditing) fills _editPaths. Outside
    // it (a delegate's «ابدأ» / «تم» / notes / proof save) the empty list
    // used to read as «image removed»: the save cleared the sender's image
    // and set editedAt, which the rules refuse for a delegate, so every
    // save on a task with a sender image failed with a problem number
    // (Maha, task «سموحة», JZ7JH6, 2026-12-21).
    final imageChanged =
        _isEditing && _editPaths.join('\n') != original.join('\n');
    final newChecklist = _editChecklist == null
        ? null
        : normalizeChecklist(_editChecklist!);
    final checklistChanged =
        _isSender &&
        ((newChecklist != null && !_sameSteps(newChecklist, _task.checklist)) ||
            (_editRequireAll != null &&
                _editRequireAll != _task.requireAllChecklistItems));
    final contentChanged =
        imageChanged ||
        checklistChanged ||
        _titleController.text != _task.title ||
        _descriptionController.text != _task.description;
    var base = _task;
    if (imageChanged) {
      if (_editPaths.isEmpty) {
        base = base.copyWith(clearImage: true);
      } else {
        base = base.copyWith(
          imagePath: _editPaths.first,
          imagePaths: List<String>.from(_editPaths),
          clearImageUrl: true,
        );
      }
    }
    if (checklistChanged) {
      final steps = newChecklist ?? _task.checklist;
      final done = {for (final i in _task.checklist) i.id: i};
      base = base.copyWith(
        // Keep the delegate's ticks on steps that stay.
        checklist: [
          for (final i in steps)
            done[i.id] == null
                ? i
                : i.copyWith(
                    completedAt: done[i.id]!.completedAt,
                    completedBy: done[i.id]!.completedBy,
                  ),
        ],
        requireAllChecklistItems:
            steps.isNotEmpty &&
            (_editRequireAll ?? _task.requireAllChecklistItems),
      );
    }
    if (contentChanged) base = base.copyWith(editedAt: DateTime.now());
    final updatedTask = base.copyWith(
      title: _titleController.text,
      description: _descriptionController.text,
      status: _currentStatus,
      priority: _currentPriority,
      dueDate: _dueDate,
      notes: _notesController.text,
      // TAS-1108: shown at once; the stored time is the server's
      // (TaskRemoteDataSource.updateTask).
      completedAt:
          _currentStatus == TaskStatus.completed &&
              _task.status != TaskStatus.completed
          ? DateTime.now()
          : null,
      clearCompletion:
          _currentStatus == TaskStatus.pending ||
          _currentStatus == TaskStatus.inProgress,
    );

    if (widget.isAdmin) {
      context.read<AdminTasksBloc>().add(
        UpdateTaskRequested(
          organizationId: widget.organizationId,
          task: updatedTask,
        ),
      );
    } else {
      // TAS-411: the delegate's save is confirmed by the bloc; a refused
      // save puts the task back (see the BlocListener in build).
      _revertTo = _task;
      context.read<DelegateTasksBloc>().add(
        UpdateTaskRequestedDelegate(organizationId: _ownOrg, task: updatedTask),
      );
    }

    setState(() {
      _task = updatedTask;
      _isEditing = false;
      _editSaved = true;
      _sessionUploads.clear();
      _imageViewEpoch++;
    });
    if (widget.isAdmin) {
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.taskUpdatedSuccessfully,
      );
    }
  }

  static bool _sameSteps(List<TaskChecklistItem> a, List<TaskChecklistItem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].title != b[i].title) return false;
    }
    return true;
  }

  /// TAS-411: the task as it was before the delegate's last save, put back
  /// when the save is refused.
  TaskEntity? _revertTo;

  void _onDelegateSaveResult(BuildContext context, DelegateTasksState state) {
    if (state is TaskStatusUpdateSuccess) {
      _revertTo = null;
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.taskUpdatedSuccessfully,
      );
    } else if (state is DelegateTasksError) {
      // Not saved: the next press is a new try, not a double one.
      _statusPressed?.cancel();
      final back = _revertTo;
      _revertTo = null;
      if (back != null) {
        setState(() {
          _task = back;
          _currentStatus = back.status;
        });
      }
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
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (context) => di.sl<AdminTasksBloc>()),
        BlocProvider(create: (context) => di.sl<DelegateTasksBloc>()),
      ],
      child: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context)!;
          final theme = Theme.of(context);

          return BlocListener<DelegateTasksBloc, DelegateTasksState>(
            listener: _onDelegateSaveResult,
            child: Scaffold(
              appBar: AppBar(
                leading: widget.leading,
                centerTitle: true,
                title: Text(
                  _isEditing ? l10n.addTask : l10n.taskDetails,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                actions: [
                  if (_isSender && _isEditing)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: IconButton.filledTonal(
                        tooltip: AppLocalizations.of(context)!.saveChanges,
                        icon: const Icon(Symbols.check_rounded),
                        onPressed: _imageUploading
                            ? null
                            : () => _saveChanges(context),
                      ),
                    )
                  else if (_isSender)
                    PopupMenuButton<String>(
                      key: const Key('task-more-actions'),
                      tooltip: l10n.taskMoreActions,
                      icon: const Icon(Symbols.more_vert_rounded),
                      onSelected: (value) {
                        if (value == 'edit') {
                          setState(_beginEditing);
                        } else if (value == 'delete') {
                          _confirmDelete(context);
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Symbols.edit_rounded),
                            title: Text(l10n.taskEditAction),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Symbols.delete_rounded,
                              color: theme.colorScheme.error,
                            ),
                            title: Text(
                              l10n.taskDeleteAction,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              // TAS-387: the sender's edit form is unchanged; everyone else
              // reads the task as content, not as a form.
              body: _isEditing
                  ? _buildEditForm(context, l10n, theme)
                  : _buildReadView(context, l10n, theme),
            ),
          );
        },
      ),
    );
  }

  /// Days a still-open task is past its due date (0 when on time).
  int get _overdueDays {
    if (_currentStatus == TaskStatus.completed ||
        _currentStatus == TaskStatus.cancelled) {
      return 0;
    }
    final today = DateUtils.dateOnly(DateTime.now());
    final due = DateUtils.dateOnly(_dueDate);
    return due.isBefore(today) ? today.difference(due).inDays : 0;
  }

  /// The delegate's next step (TAS-387): start a pending task, finish one
  /// in progress. Cancelling is the sender's call [UI only; the rules still
  /// accept any status from the assignee, USER-ROLES-LOGIC 5.10].
  TaskStatus? get _nextStatus => switch (_task.status) {
    TaskStatus.pending => TaskStatus.inProgress,
    TaskStatus.inProgress => TaskStatus.completed,
    _ => null,
  };

  bool get _notesChanged => _notesController.text != (_task.notes ?? '');

  /// Read view (TAS-387, user review 27 Nov 2026): the task as content.
  /// Title and labels, the description as text, the images, the facts as a
  /// list (C-23), «إثبات التنفيذ» (proofs + notes), and for the assignee
  /// one button with the next step. An overdue task shows a banner.
  Widget _buildReadView(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final sem = theme.extension<TashilSemanticColors>();
    final locale = Localizations.localeOf(context).toLanguageTag();
    final overdue = _overdueDays;
    final next = widget.isAdmin ? null : _nextStatus;

    Widget label(String text, Color bg, Color fg, IconData icon, {Key? key}) =>
        Container(
          key: key,
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: TashilSpacing.sm,
            vertical: TashilSpacing.xs / 2,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(TashilRadius.small),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: TashilSpacing.xs),
              Text(text, style: tt.labelMedium?.copyWith(color: fg)),
            ],
          ),
        );

    final (Color sBg, Color sFg) = switch (_currentStatus) {
      TaskStatus.pending => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
      TaskStatus.inProgress => (cs.secondaryContainer, cs.onSecondaryContainer),
      TaskStatus.completed => (
        sem?.successContainer ?? cs.primaryContainer,
        sem?.onSuccessContainer ?? cs.onPrimaryContainer,
      ),
      TaskStatus.cancelled => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };

    Widget fact(IconData icon, String title, String value, {Key? key}) =>
        ListTile(
          key: key,
          leading: Icon(icon, color: cs.primary),
          title: Text(value, style: tt.bodyLarge),
          subtitle: Text(
            title,
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        );

    String dueText() {
      final date = fullDayDate(_dueDate, locale, withYear: false);
      final today = DateUtils.dateOnly(DateTime.now());
      final days = DateUtils.dateOnly(_dueDate).difference(today).inDays;
      final rel = days == 0
          ? l10n.today
          : days > 0
          ? l10n.taskDueInDays(days)
          : l10n.taskOverdueLabel;
      return '$date • $rel';
    }

    final facts = <Widget>[
      fact(
        Symbols.event_rounded,
        l10n.taskDueDate,
        dueText(),
        key: const Key('task_due_fact'),
      ),
      if (_task.createdByName.trim().isNotEmpty)
        fact(Symbols.person_rounded, l10n.taskFrom, _task.createdByName.trim()),
      fact(
        Symbols.group_rounded,
        l10n.taskAssignedToLabel,
        _task.assignedTo == 'all'
            ? l10n.taskAssignedAll
            : taskAssigneeLabel(
                assignedTo: _task.assignedTo,
                assignedToName: _task.assignedToName,
                l10n: l10n,
              ),
      ),
      fact(
        Symbols.schedule_send_rounded,
        l10n.taskSentAt,
        DateFormat('d MMMM • h:mm a', locale).format(_task.createdAt),
      ),
      if (_task.completedAt != null)
        fact(
          Symbols.task_alt_rounded,
          l10n.taskDoneAt,
          DateFormat('d MMMM • h:mm a', locale).format(_task.completedAt!),
        ),
      // TAS-368 (message 6.2): a shared task is marked for the delegate only.
      if (_isShared && !widget.isAdmin)
        fact(
          Symbols.group_rounded,
          l10n.taskAssignedAll,
          l10n.taskSharedForYouOnly,
          key: const Key('task_shared_for_you_only'),
        ),
      if (_isShared && widget.isAdmin && _completedCount != null)
        fact(
          Symbols.task_alt_rounded,
          l10n.taskAssignedAll,
          l10n.taskCompletedByCount(_completedCount!),
          key: const Key('task_completed_count'),
        ),
      if (_task.proofRequired)
        fact(
          Symbols.photo_camera_rounded,
          l10n.taskProofRequiredOption,
          l10n.taskProofRequiredMessage,
          key: const Key('task_proof_required_fact'),
        ),
    ];

    final proofs = _buildProofSection(l10n, theme, ownLabel: false);
    final notesEditable =
        !widget.isAdmin && _currentStatus != TaskStatus.cancelled;
    final hasNotes = (_task.notes ?? '').trim().isNotEmpty;

    // TAS-960: the next-step / save / delete buttons end the page, with no
    // FAB or navigation bar under them; a snackbar that stays (TAS-593)
    // would cover them without the clearance.
    return SnackBarClearance(
      // TAS-1166: one readable column on a computer, the phone margin kept.
      builder: (context, clearance) => LayoutBuilder(
        builder: (context, c) {
          final margin = math.max(
            TashilSpacing.page,
            (c.maxWidth - DesktopContent.readingWidth) / 2,
          );
          return ListView(
            key: const Key('task_read_view'),
            padding: EdgeInsetsDirectional.fromSTEB(
              margin,
              TashilSpacing.sm,
              margin,
              TashilSpacing.xxl + clearance,
            ),
            children: [
              if (overdue > 0)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    bottom: TashilSpacing.md,
                  ),
                  child: MaterialBanner(
                    key: const Key('task_overdue_banner'),
                    backgroundColor: cs.errorContainer,
                    leading: Icon(
                      Symbols.alarm_rounded,
                      color: cs.onErrorContainer,
                    ),
                    content: Text(
                      l10n.taskOverdueBanner(overdue),
                      style: tt.bodyMedium?.copyWith(
                        color: cs.onErrorContainer,
                      ),
                    ),
                    actions: const [SizedBox.shrink()],
                  ),
                ),
              Text(
                _task.title,
                key: const Key('task_title'),
                style: tt.titleLarge,
                textDirection: Bidi.hasAnyRtl(_task.title)
                    ? TextDirection.rtl
                    : TextDirection.ltr,
              ),
              const SizedBox(height: TashilSpacing.sm),
              Wrap(
                spacing: TashilSpacing.sm,
                runSpacing: TashilSpacing.xs,
                children: [
                  label(
                    _getStatusName(l10n, _currentStatus),
                    sBg,
                    sFg,
                    _getStatusIcon(_currentStatus).icon!,
                    key: const Key('task_status_label'),
                  ),
                  label(
                    _getPriorityName(l10n, _currentPriority),
                    _currentPriority == TaskPriority.high
                        ? cs.tertiaryContainer
                        : cs.surfaceContainerHighest,
                    _currentPriority == TaskPriority.high
                        ? cs.onTertiaryContainer
                        : cs.onSurfaceVariant,
                    _getPriorityIcon(_currentPriority).icon!,
                  ),
                  if (overdue > 0)
                    label(
                      l10n.taskOverdueLabel,
                      cs.errorContainer,
                      cs.onErrorContainer,
                      Symbols.alarm_rounded,
                      key: const Key('task_overdue_label'),
                    ),
                  if (_task.isEdited) const TaskEditedLabel(),
                ],
              ),
              if (_task.description.trim().isNotEmpty) ...[
                const SizedBox(height: TashilSpacing.lg),
                Text(
                  _task.description,
                  style: tt.bodyLarge,
                  textDirection: Bidi.hasAnyRtl(_task.description)
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                ),
              ],
              if (_task.hasImage) ...[
                const SizedBox(height: TashilSpacing.lg),
                TaskImageGallery(
                  key: ValueKey(
                    'view-$_imageViewEpoch-${_task.resolvedImagePaths.join(",")}',
                  ),
                  imagePaths: _task.resolvedImagePaths,
                  taskId: _task.uid,
                  organizationId: widget.organizationId,
                ),
              ],
              if (_task.hasChecklist) ...[
                const SizedBox(height: TashilSpacing.lg),
                TaskChecklistCard(
                  items: _task.checklist,
                  busyItemId: _checklistBusy,
                  onToggle: _canTickChecklist ? _toggleChecklistItem : null,
                ),
              ],
              const SizedBox(height: TashilSpacing.lg),
              Card.filled(
                key: const Key('task_facts'),
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < facts.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: TashilSpacing.xxl * 2),
                      facts[i],
                    ],
                  ],
                ),
              ),
              if (proofs.isNotEmpty || notesEditable || hasNotes) ...[
                const SizedBox(height: TashilSpacing.xl),
                Row(
                  children: [
                    Icon(
                      Symbols.fact_check_rounded,
                      size: 20,
                      color: cs.primary,
                    ),
                    const SizedBox(width: TashilSpacing.sm),
                    Text(l10n.taskProofSection, style: tt.titleSmall),
                  ],
                ),
                ...proofs,
                const SizedBox(height: TashilSpacing.md),
                if (notesEditable)
                  TextFormField(
                    key: const Key('task_notes_field'),
                    controller: _notesController,
                    minLines: 2,
                    maxLines: null,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      labelText: l10n.notes,
                      hintText: l10n.notesHint,
                    ),
                    keyboardType: TextInputType.multiline,
                  )
                else if (hasNotes)
                  Card.outlined(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: Icon(Symbols.notes_rounded, color: cs.primary),
                      title: Text(_task.notes!.trim(), style: tt.bodyLarge),
                      subtitle: Text(
                        l10n.notes,
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: TashilSpacing.xl),
              if (next == TaskStatus.completed && _checklistBlocksDone)
                TaskChecklistBlockedHint(left: _checklistLeft),
              if (next != null)
                FilledButton.icon(
                  key: Key(
                    next == TaskStatus.completed
                        ? 'taskCompleteButton'
                        : 'taskStartButton',
                  ),
                  onPressed:
                      _proofUploading ||
                          (next == TaskStatus.completed && _checklistBlocksDone)
                      ? null
                      : () {
                          // TAS-368 (message 6.1): proof first when required.
                          if (next == TaskStatus.completed &&
                              _task.proofRequired &&
                              _ownProofPaths.isEmpty) {
                            showTashilSnackBar(
                              context,
                              l10n.taskProofRequiredMessage,
                            );
                            return;
                          }
                          _pressStatus(context, next);
                        },
                  icon: Icon(
                    next == TaskStatus.completed
                        ? Symbols.task_alt_rounded
                        : Symbols.play_arrow_rounded,
                  ),
                  label: Text(
                    next == TaskStatus.completed
                        ? l10n.taskFinish
                        : l10n.taskStart,
                  ),
                ),
              if ((_notesChanged && notesEditable) ||
                  (_canEditOwnProofs &&
                      _proofsChanged &&
                      !_proofUploading)) ...[
                const SizedBox(height: TashilSpacing.sm),
                FilledButton.tonalIcon(
                  key: const Key('task_save_button'),
                  onPressed: () => _saveChanges(context),
                  icon: const Icon(Symbols.save_rounded),
                  label: Text(l10n.saveChanges),
                ),
              ],
              if (_isSender) ...[
                const SizedBox(height: TashilSpacing.lg),
                OutlinedButton.icon(
                  onPressed: () => _confirmDelete(context),
                  icon: const Icon(Symbols.delete_rounded),
                  label: Text(l10n.deleteTask),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// The sender's edit form (TAS-356 layout, unchanged).
  Widget _buildEditForm(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    // TAS-960: same clearance for the sender's edit form (save / delete
    // end it).
    return SnackBarClearance(
      builder: (context, clearance) => SingleChildScrollView(
        key: const Key('task_edit_form'),
        padding: EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.page,
          TashilSpacing.sm,
          TashilSpacing.page,
          TashilSpacing.sm + clearance,
        ),
        // TAS-356: outlined fields, read-only values on Card.filled,
        // priority and status as kit ButtonGroups (C-06), the main
        // action a plain FilledButton (primary), delete a text-button
        // kit dialog. Who can change what is unchanged.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildField(
              label: l10n.taskTitle,
              child: _isEditing
                  ? TextFormField(
                      controller: _titleController,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.title_rounded),
                        hintText: l10n.taskTitle,
                      ),
                      keyboardType: TextInputType.text,
                    )
                  : _readOnly(
                      theme,
                      Text(
                        _task.title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                        textDirection: Bidi.hasAnyRtl(_task.title)
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                      ),
                    ),
            ),
            const SizedBox(height: TashilSpacing.md),
            _buildField(
              label: l10n.taskDescription,
              child: _isEditing
                  ? TextFormField(
                      controller: _descriptionController,
                      minLines: 3,
                      maxLines: null,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        hintText: l10n.taskDescription,
                      ),
                      keyboardType: TextInputType.multiline,
                    )
                  : _readOnly(
                      theme,
                      Text(
                        _task.description,
                        style: theme.textTheme.bodyLarge,
                        textDirection: Bidi.hasAnyRtl(_task.description)
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                      ),
                    ),
            ),
            if (_isEditing && _isSender && !_isShared) ...[
              const SizedBox(height: TashilSpacing.md),
              TaskChecklistEditor(
                initial: _task.checklist,
                requireAll: _task.requireAllChecklistItems,
                onChanged: (items, requireAll) {
                  _editChecklist = items;
                  _editRequireAll = requireAll;
                },
              ),
            ],
            if (_isEditing && _isSender) ...[
              const SizedBox(height: TashilSpacing.md),
              TaskImagePickerList(
                organizationId: widget.organizationId,
                companyId: _task.companyId,
                initialPaths: _editPaths,
                initialTaskId: _task.uid,
                deleteStorageImmediately: false,
                onChanged: (paths) {
                  final previous = _editPaths.toSet();
                  setState(() => _editPaths = paths);
                  for (final path in paths) {
                    if (!previous.contains(path) &&
                        !_task.resolvedImagePaths.contains(path)) {
                      _sessionUploads.add(path);
                    }
                  }
                  // Drop an uncommitted replacement that was swapped
                  // out before Save. Never delete a saved original.
                  final keep = paths.toSet().union(
                    _task.resolvedImagePaths.toSet(),
                  );
                  final leftover = [
                    for (final path in previous)
                      if (!keep.contains(path) &&
                          _sessionUploads.contains(path))
                        path,
                  ];
                  for (final path in leftover) {
                    TaskImageStorage().deleteQuietly(path);
                    _sessionUploads.remove(path);
                  }
                },
                onUploadingChanged: (v) => setState(() => _imageUploading = v),
              ),
            ] else if (_task.hasImage) ...[
              const SizedBox(height: TashilSpacing.md),
              TaskImageGallery(
                key: ValueKey(
                  'view-$_imageViewEpoch-${_task.resolvedImagePaths.join(",")}',
                ),
                imagePaths: _task.resolvedImagePaths,
                taskId: _task.uid,
                organizationId: widget.organizationId,
              ),
            ],
            if (_task.isEdited && !_isEditing) ...[
              const SizedBox(height: TashilSpacing.sm),
              const TaskEditedLabel(),
            ],
            ..._buildProofSection(l10n, theme),
            const SizedBox(height: TashilSpacing.md),
            _buildField(
              label: l10n.taskPriority,
              child: _isEditing
                  ? ButtonGroup<TaskPriority>(
                      key: const Key('taskPriorityGroup'),
                      variant: ButtonGroupVariant.connected,
                      expand: true,
                      selected: {_currentPriority},
                      onSelectionChanged: (v) =>
                          setState(() => _currentPriority = v.first),
                      items: [
                        for (final p in TaskPriority.values)
                          ButtonGroupItem(
                            value: p,
                            label: _getPriorityName(l10n, p),
                          ),
                      ],
                    )
                  : _readOnly(
                      theme,
                      Row(
                        children: [
                          _getPriorityIcon(
                            _currentPriority,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: TashilSpacing.md),
                          Text(
                            _getPriorityName(l10n, _currentPriority),
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: TashilSpacing.md),
            _buildField(
              label: l10n.taskStatus,
              child: _isEditing || !widget.isAdmin
                  ? ButtonGroup<TaskStatus>(
                      key: const Key('taskStatusGroup'),
                      variant: ButtonGroupVariant.connected,
                      expand: true,
                      selected: {_currentStatus},
                      onSelectionChanged: (v) =>
                          setState(() => _currentStatus = v.first),
                      items: [
                        for (final st in TaskStatus.values)
                          ButtonGroupItem(
                            value: st,
                            label: _getStatusName(l10n, st),
                          ),
                      ],
                    )
                  : _readOnly(
                      theme,
                      Row(
                        children: [
                          _getStatusIcon(
                            _currentStatus,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: TashilSpacing.md),
                          Text(
                            _getStatusName(l10n, _currentStatus),
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: TashilSpacing.md),
            _buildField(
              label: l10n.taskDueDate,
              child: _isEditing
                  ? DateField(
                      key: const Key('taskDueDateField'),
                      label: l10n.taskDueDate,
                      value: _dueDate,
                      firstDate: DateUtils.dateOnly(DateTime.now()),
                      lastDate: DateTime(2101),
                      onChanged: (d) {
                        if (d != null) setState(() => _dueDate = d);
                      },
                    )
                  : _readOnly(
                      theme,
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: TashilSpacing.md),
                          Text(
                            DateFormat.yMMMMd(
                              Localizations.localeOf(context).toLanguageTag(),
                            ).format(_dueDate),
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: TashilSpacing.md),
            _buildField(
              label: l10n.notes,
              child: _isEditing || !widget.isAdmin
                  ? TextFormField(
                      controller: _notesController,
                      minLines: 2,
                      maxLines: null,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        hintText: l10n.notesHint,
                      ),
                      keyboardType: TextInputType.multiline,
                    )
                  : _task.notes != null && _task.notes!.isNotEmpty
                  ? _readOnly(
                      theme,
                      Text(
                        _task.notes!,
                        textDirection: Bidi.hasAnyRtl(_task.notes!)
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: TashilSpacing.lg),
            if (!widget.isAdmin)
              if (_currentStatus != _task.status)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => _saveChanges(context),
                    child: Text(l10n.saveChanges),
                  ),
                )
              else if (_currentStatus != TaskStatus.completed &&
                  _currentStatus != TaskStatus.cancelled)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('taskCompleteButton'),
                    onPressed: () {
                      _pressStatus(context, TaskStatus.completed);
                    },
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text(l10n.complete),
                  ),
                ),
            if (_canEditOwnProofs && _proofsChanged && !_proofUploading) ...[
              const SizedBox(height: TashilSpacing.md),
              FilledButton.tonalIcon(
                onPressed: () => _saveChanges(context),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(l10n.taskProofSave),
              ),
            ],
            if (_isSender && !_isEditing) ...[
              const SizedBox(height: TashilSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmDelete(context),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(l10n.deleteTask),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// A read-only value on the screen's one card style (TAS-356).
  Widget _readOnly(ThemeData theme, Widget child) => Card.filled(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(TashilSpacing.lg),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );

  Widget _buildField({required String label, required Widget child}) {
    final theme = Theme.of(context);
    if (label.isEmpty) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: TashilSpacing.xs,
            bottom: TashilSpacing.xs,
          ),
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        child,
      ],
    );
  }

  Icon _getPriorityIcon(TaskPriority priority, {Color? color}) {
    switch (priority) {
      case TaskPriority.high:
        return Icon(Icons.priority_high_rounded, color: color, size: 20);
      case TaskPriority.medium:
        return Icon(Icons.low_priority_rounded, color: color, size: 20);
      case TaskPriority.low:
        return Icon(Icons.arrow_downward_rounded, color: color, size: 20);
    }
  }

  /// [ownLabel]: false under the read view's «إثبات التنفيذ» title.
  List<Widget> _buildProofSection(
    AppLocalizations l10n,
    ThemeData theme, {
    bool ownLabel = true,
  }) {
    final others = [
      for (final proof in _visibleProofs)
        if (proof.imagePaths.isNotEmpty) proof,
    ];
    final showOwnEditor = _canEditOwnProofs;
    final showOwnViewer = !showOwnEditor && _ownProofPaths.isNotEmpty;
    if (others.isEmpty && !showOwnEditor && !showOwnViewer) {
      return const [];
    }
    final children = <Widget>[const SizedBox(height: 16)];
    for (final proof in others) {
      final name = proof.uploadedByName.trim();
      children.add(
        _buildField(
          label: name.isEmpty ? l10n.taskProofTitle : l10n.taskProofBy(name),
          child: TaskImageGallery(
            key: ValueKey(
              'proof-${proof.organizationId}-${proof.uploaderUid}'
              '-$_proofViewEpoch',
            ),
            imagePaths: proof.imagePaths,
            taskId: _task.uid,
            organizationId: proof.organizationId.isEmpty
                ? widget.organizationId
                : proof.organizationId,
            fetcher: _proofFetcher,
          ),
        ),
      );
      children.add(const SizedBox(height: 12));
    }
    if (showOwnEditor) {
      children.add(
        _buildField(
          label: ownLabel ? l10n.taskProofTitle : '',
          child: TaskImagePickerList(
            key: ValueKey('proof-edit-$_proofViewEpoch'),
            organizationId: _ownOrg,
            companyId: _task.companyId,
            initialPaths: _ownProofPaths,
            initialTaskId: _task.uid,
            deleteStorageImmediately: false,
            storage: _proofStorage,
            fetcher: _proofFetcher,
            attachLabel: l10n.taskProofAttach,
            attachAnotherLabel: l10n.taskImageAttachAnother,
            onChanged: (paths) {
              final previous = _ownProofPaths.toSet();
              setState(() => _ownProofPaths = paths);
              for (final path in paths) {
                if (!previous.contains(path) &&
                    !_savedOwnProofPaths.contains(path)) {
                  _sessionProofUploads.add(path);
                }
              }
              final keep = paths.toSet().union(_savedOwnProofPaths.toSet());
              final leftover = [
                for (final path in previous)
                  if (!keep.contains(path) &&
                      _sessionProofUploads.contains(path))
                    path,
              ];
              for (final path in leftover) {
                _proofStorage.deleteQuietly(path);
                _sessionProofUploads.remove(path);
              }
            },
            onUploadingChanged: (v) => setState(() => _proofUploading = v),
          ),
        ),
      );
    } else if (showOwnViewer) {
      children.add(
        _buildField(
          label: l10n.taskProofTitle,
          child: TaskImageGallery(
            key: ValueKey(
              'proof-own-$_proofViewEpoch-${_ownProofPaths.join(",")}',
            ),
            imagePaths: _ownProofPaths,
            taskId: _task.uid,
            organizationId: _ownOrg,
            fetcher: _proofFetcher,
          ),
        ),
      );
    }
    return children;
  }

  Icon _getStatusIcon(TaskStatus status, {Color? color}) {
    switch (status) {
      case TaskStatus.pending:
        return Icon(Icons.pending_actions_rounded, color: color, size: 20);
      case TaskStatus.inProgress:
        return Icon(Icons.autorenew_rounded, color: color, size: 20);
      case TaskStatus.completed:
        return Icon(Icons.check_circle_outline_rounded, color: color, size: 20);
      case TaskStatus.cancelled:
        return Icon(Icons.cancel_outlined, color: color, size: 20);
    }
  }

  String _getPriorityName(AppLocalizations l10n, TaskPriority priority) {
    switch (priority) {
      case TaskPriority.high:
        return l10n.high;
      case TaskPriority.medium:
        return l10n.medium;
      case TaskPriority.low:
        return l10n.low;
    }
  }

  String _getStatusName(AppLocalizations l10n, TaskStatus status) {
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

  // TAS-356 (C-27): one kit dialog on every width, text buttons, the
  // confirm says what happens; the delete itself is unchanged.
  Future<void> _confirmDelete(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    // TAS-527: opened from a push, this page is the only one on the stack.
    // Popping it after the delete would leave nothing; go home instead.
    final isFirstPage = ModalRoute.of(context)?.isFirst ?? false;
    bool isDeleting = false;

    await showTashilDialog<void>(
      context: context,
      builder: (modalContext) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          key: const Key('deleteTaskDialog'),
          title: Text(l10n.deleteTask),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _task.title,
                style: Theme.of(ctx).textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: TashilSpacing.sm),
              Text(l10n.deleteTaskConfirmation),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(modalContext),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: isDeleting
                  ? null
                  : () async {
                      setModalState(() => isDeleting = true);
                      try {
                        final deleteTaskUseCase = di.sl<DeleteTask>();
                        final result = await deleteTaskUseCase(
                          widget.organizationId,
                          _task.uid,
                        );
                        if (!modalContext.mounted) return;
                        result.fold(
                          (failure) {
                            setModalState(() => isDeleting = false);
                            showTashilSnackBar(context, failure.message);
                          },
                          (_) {
                            Navigator.pop(modalContext);
                            if (isFirstPage) {
                              goRoleHome(context);
                            } else {
                              Navigator.pop(context, true);
                            }
                            showTashilSnackBar(context, l10n.taskDeleted);
                          },
                        );
                      } catch (e, st) {
                        if (modalContext.mounted) {
                          setModalState(() => isDeleting = false);
                          showTashilSnackBar(
                            context,
                            l10n.taskDeleteFailed(
                              reportProblemCode(e, st, 'taskDelete'),
                            ),
                          );
                        }
                      }
                    },
              child: isDeleting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.delete),
            ),
          ],
        ),
      ),
    );
  }
}
