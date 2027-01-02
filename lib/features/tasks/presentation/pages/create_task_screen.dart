import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:delegate_app/features/tasks/data/services/task_image_storage.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/task_assignee_label.dart';
import 'package:delegate_app/features/tasks/domain/task_chains.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_state.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_checklist_widgets.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_image_widgets.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

class CreateTaskScreen extends StatefulWidget {
  final Delegate adminDelegate;

  /// False inside the web HR shell, where the inner-page breadcrumb carries
  /// the title and the back button (TAS-155).
  final bool showAppBar;

  const CreateTaskScreen({
    super.key,
    required this.adminDelegate,
    this.showAppBar = true,
  });

  @override
  State<CreateTaskScreen> createState() => _CreateTaskScreenState();
}

class _CreateTaskScreenState extends State<CreateTaskScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  TaskPriority _selectedPriority = TaskPriority.medium;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String _selectedAssignedTo = 'all';
  String _selectedAssignedToName = '';
  List<String> _images = [];
  bool _imageUploading = false;

  /// TAS-368: the recipient must attach a proof photo before «تم».
  bool _proofRequired = false;
  bool _createSubmitted = false;

  /// Set on the press itself: the bloc's loading state disables the button
  /// one frame later, so a double press sent two tasks.
  bool _submitting = false;

  /// TAS-1105: steps (only for a task sent to one delegate).
  List<TaskChecklistItem> _checklist = const [];
  bool _requireAllSteps = false;

  @override
  void initState() {
    super.initState();
    if (_isOrgAdmin) {
      _selectedAssignedTo = 'all_branch_marketing';
      _selectedAssignedToName = 'جميع مسؤولين تسويق الفروع';
    }
  }

  /// Assigns to marketing staff and teams, not to field delegates.
  bool get _isOrgAdmin => _assignsMarketingOnly(widget.adminDelegate.role);

  /// TAS-1194: company staff send to their company's delegates in any chain.
  bool get _acrossChains => tasksAcrossChains(
    roleName: widget.adminDelegate.role.name,
    companyId: widget.adminDelegate.companyUID,
  );

  @override
  void dispose() {
    // Abandoning the create form must not leave an unreferenced upload.
    if (!_createSubmitted) {
      for (final path in _images) {
        if (path.isNotEmpty) TaskImageStorage().deleteQuietly(path);
      }
    }
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _selectedDate = picked);
  }

  Future<void> _selectAssignee(List<Delegate> delegates) async {
    // A list to search: the whole screen on a phone, a dialog on a computer.
    final compact = MediaQuery.sizeOf(context).width < TashilSizes.compactMax;
    final picker = _AssigneePicker(
      selectedId: _selectedAssignedTo,
      delegates: delegates,
      userRole: widget.adminDelegate.role,
    );
    final picked = await showTashilDialog<(String, String)>(
      context: context,
      builder: (_) => compact
          ? Dialog.fullscreen(child: picker)
          : Dialog(
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 560,
                  maxHeight: 720,
                ),
                child: picker,
              ),
            ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedAssignedTo = picked.$1;
      _selectedAssignedToName = picked.$2;
    });
  }

  void _submit(BuildContext context) {
    if (_submitting || !_formKey.currentState!.validate()) return;
    _submitting = true;
    final admin = widget.adminDelegate;
    context.read<CreateTaskBloc>().add(
      CreateTaskSubmitted(
        organizationId: admin.organizationUID,
        title: _titleController.text,
        description: _descriptionController.text,
        priority: _selectedPriority,
        dueDate: _selectedDate,
        assignedTo: _selectedAssignedTo,
        // Stored with the task, so always the same words whatever language
        // the sender uses; screens translate a team when they show it.
        assignedToName: _selectedAssignedToName.isEmpty
            ? taskSectorAssigneeLabels['all']!
            : _selectedAssignedToName,
        companyId: admin.companyUID,
        createdBy: admin.uid,
        createdByName: '${admin.firstName} ${admin.lastName}',
        imageUrl: null,
        imagePath: _images.isEmpty ? null : _images.first,
        imagePaths: _images,
        proofRequired: _proofRequired,
        checklist: _checklist,
        requireAllChecklistItems: _requireAllSteps,
        acrossChains: _acrossChains,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return BlocProvider(
      create: (context) => di.sl<CreateTaskBloc>(),
      child: BlocListener<CreateTaskBloc, CreateTaskState>(
        listener: (context, state) {
          if (state is CreateTaskSuccess) {
            _createSubmitted = true;
            showTashilSnackBar(context, l10n.taskCreatedSuccessfully);
            Navigator.pop(context);
          } else if (state is CreateTaskError) {
            _submitting = false;
            showTashilSnackBar(
              context,
              state.delegatesIncomplete
                  ? l10n.taskDelegatesIncomplete
                  : state.message,
            );
          }
        },
        child: Builder(
          builder: (context) {
            // Trigger initial load
            if (context.read<CreateTaskBloc>().state is CreateTaskInitial &&
                context.read<CreateTaskBloc>().state.delegates == null) {
              context.read<CreateTaskBloc>().add(
                LoadDelegatesRequested(
                  organizationId: _acrossChains
                      ? ''
                      : widget.adminDelegate.organizationUID,
                  companyId: widget.adminDelegate.companyUID,
                  preferOrganizationId: _acrossChains
                      ? widget.adminDelegate.organizationUID
                      : '',
                ),
              );
            }
            final loadingBar = PreferredSize(
              preferredSize: const Size.fromHeight(4),
              child: BlocBuilder<CreateTaskBloc, CreateTaskState>(
                builder: (context, state) => state is LoadingDelegates
                    ? const LinearProgressIndicator()
                    : const SizedBox.shrink(),
              ),
            );

            return Scaffold(
              appBar: !widget.showAppBar
                  ? loadingBar
                  : AppBar(
                      leading: desktopDialogClose(context),
                      title: Text(l10n.createTask),
                      bottom: loadingBar,
                    ),
              // TAS-960: the create button is the last item, with no FAB or
              // navigation bar under it; a snackbar that stays (TAS-593)
              // would cover it without the clearance.
              body: SnackBarClearance(
                // TAS-1166: one readable column on a computer.
                builder: (context, clearance) => DesktopContent(
                  maxWidth: DesktopContent.readingWidth,
                  builder: (context, margin, _) => SingleChildScrollView(
                    key: const Key('create_task_scroll'),
                    padding: EdgeInsetsDirectional.fromSTEB(
                      margin,
                      TashilSpacing.lg,
                      margin,
                      TashilSpacing.lg + clearance,
                    ),
                    child: Form(key: _formKey, child: _fields(context, l10n)),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _fields(BuildContext context, AppLocalizations l10n) {
    const gap = SizedBox(height: TashilSpacing.lg);
    String? required(String? v) =>
        v == null || v.isEmpty ? l10n.errorFieldRequired : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TashilTextFormField(
          key: const Key('create_task_title'),
          label: l10n.taskTitle,
          controller: _titleController,
          isRequired: true,
          textInputAction: TextInputAction.next,
          validator: required,
        ),
        gap,
        TashilTextFormField(
          key: const Key('create_task_description'),
          label: l10n.taskDescription,
          controller: _descriptionController,
          isRequired: true,
          lines: TextFieldLines.area,
          validator: required,
        ),
        gap,
        BlocBuilder<CreateTaskBloc, CreateTaskState>(
          builder: (context, state) => _PickField(
            key: const Key('create_task_assignee'),
            icon: TaskCompletions.isShared(_selectedAssignedTo)
                ? Icons.groups_rounded
                : Icons.person_rounded,
            label: l10n.assignTo,
            // «all» is what is sent until one is chosen.
            value: taskAssigneeLabel(
              assignedTo: _selectedAssignedTo,
              assignedToName: _selectedAssignedToName,
              l10n: l10n,
            ),
            trailing: Icons.arrow_drop_down_rounded,
            onTap: () =>
                _selectAssignee((state.delegates ?? const []).cast<Delegate>()),
          ),
        ),
        gap,
        _PickField(
          key: const Key('create_task_due'),
          icon: Icons.event_rounded,
          label: l10n.taskDueDate,
          value: DateFormat.yMMMMd(
            Localizations.localeOf(context).toLanguageTag(),
          ).format(_selectedDate),
          trailing: Icons.edit_calendar_rounded,
          onTap: _selectDate,
        ),
        const SizedBox(height: TashilSpacing.xl),
        Semantics(
          header: true,
          child: Text(
            l10n.taskPriority,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: TashilSpacing.sm),
        ButtonGroup<TaskPriority>(
          variant: ButtonGroupVariant.connected,
          expand: true,
          selected: {_selectedPriority},
          onSelectionChanged: (v) =>
              setState(() => _selectedPriority = v.first),
          items: [
            for (final (value, label) in [
              (TaskPriority.high, l10n.high),
              (TaskPriority.medium, l10n.medium),
              (TaskPriority.low, l10n.low),
            ])
              ButtonGroupItem(value: value, label: label),
          ],
        ),
        const SizedBox(height: TashilSpacing.xl),
        TaskImagePickerList(
          organizationId: widget.adminDelegate.organizationUID,
          companyId: widget.adminDelegate.companyUID,
          onChanged: (paths) => setState(() => _images = paths),
          onUploadingChanged: (v) => setState(() => _imageUploading = v),
        ),
        const SizedBox(height: TashilSpacing.sm),
        SwitchListTile(
          key: const Key('create_task_proof_required'),
          contentPadding: EdgeInsetsDirectional.zero,
          value: _proofRequired,
          onChanged: (v) => setState(() => _proofRequired = v),
          secondary: const Icon(Icons.photo_camera_rounded),
          title: Text(l10n.taskProofRequiredOption),
        ),
        const SizedBox(height: TashilSpacing.sm),
        TaskChecklistEditor(
          key: ValueKey(
            'create_task_checklist_'
            '${TaskCompletions.isShared(_selectedAssignedTo)}',
          ),
          initial: _checklist,
          requireAll: _requireAllSteps,
          enabled: !TaskCompletions.isShared(_selectedAssignedTo),
          onChanged: (items, requireAll) {
            _checklist = items;
            _requireAllSteps = requireAll;
          },
        ),
        const SizedBox(height: TashilSpacing.xl),
        BlocBuilder<CreateTaskBloc, CreateTaskState>(
          builder: (context, state) {
            final saving = state is CreateTaskLoading;
            return FilledButton.icon(
              key: const Key('create_task_submit'),
              onPressed: saving || _imageUploading
                  ? null
                  : () => _submit(context),
              icon: saving
                  ? const TashilLoadingIndicator(size: 24)
                  : const Icon(Icons.add_task_rounded),
              label: Text(l10n.createTask),
            );
          },
        ),
        const SizedBox(height: TashilSpacing.xl),
      ],
    );
  }
}

bool _assignsMarketingOnly(UserRole role) =>
    role == UserRole.organizationAdmin || role == UserRole.marketingPromotion;

/// A form value chosen elsewhere (a date, a person): looks like the text
/// fields around it and opens its picker anywhere on it.
class _PickField extends StatelessWidget {
  const _PickField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final IconData trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TashilRadius.small),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: Icon(trailing),
        ),
        child: Text(value, style: Theme.of(context).textTheme.bodyLarge),
      ),
    ),
  );
}

enum _AssigneeFilter {
  all,
  teams,
  branchMarketing,
  promotionMarketing,
  delegates,
}

class _Assignee {
  const _Assignee({
    required this.id,
    required this.name,
    required this.storedName,
    required this.detail,
    required this.icon,
    this.role,
  });

  final String id;

  /// As shown, in the app language.
  final String name;

  /// As saved with the task.
  final String storedName;
  final String detail;
  final IconData icon;

  /// Null for a team.
  final UserRole? role;
}

/// Search and pick who gets the task. Pops the id and the name to store.
class _AssigneePicker extends StatefulWidget {
  const _AssigneePicker({
    required this.selectedId,
    required this.delegates,
    required this.userRole,
  });

  final String selectedId;
  final List<Delegate> delegates;
  final UserRole userRole;

  @override
  State<_AssigneePicker> createState() => _AssigneePickerState();
}

class _AssigneePickerState extends State<_AssigneePicker> {
  final _search = TextEditingController();
  _AssigneeFilter _filter = _AssigneeFilter.all;

  bool get _marketingOnly => _assignsMarketingOnly(widget.userRole);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Assignee> _options(AppLocalizations l10n) {
    _Assignee team(String id, String detail, IconData icon) => _Assignee(
      id: id,
      name: taskAssigneeLabel(assignedTo: id, assignedToName: '', l10n: l10n),
      storedName: taskSectorAssigneeLabels[id]!,
      detail: detail,
      icon: icon,
    );
    return [
      if (!_marketingOnly)
        team('all', l10n.ctAllDelegatesHint, Icons.groups_rounded),
      if (_marketingOnly || widget.userRole == UserRole.superAdmin) ...[
        team(
          'all_branch_marketing',
          l10n.ctAllStaffHint,
          Icons.campaign_rounded,
        ),
        team(
          'all_marketing_promotion',
          l10n.ctAllStaffHint,
          Icons.photo_library_rounded,
        ),
      ],
      for (final d in widget.delegates)
        // Field delegates are not assigned from the marketing side.
        if (!_marketingOnly ||
            d.role == UserRole.marketing ||
            d.role == UserRole.marketingPromotion)
          _Assignee(
            id: d.uid,
            name: _nameOf(d),
            storedName: _nameOf(d),
            detail: switch (d.role) {
              UserRole.marketing => l10n.ctBranchMarketer,
              UserRole.marketingPromotion => l10n.ctPromotionMarketer,
              _ => l10n.ctFieldDelegate,
            },
            icon: switch (d.role) {
              UserRole.marketing => Icons.campaign_rounded,
              UserRole.marketingPromotion => Icons.photo_library_rounded,
              _ => Icons.person_rounded,
            },
            role: d.role,
          ),
    ];
  }

  static String _nameOf(Delegate d) =>
      d.fullName.isNotEmpty ? d.fullName : '${d.firstName} ${d.lastName}';

  bool _matches(_Assignee a) => switch (_filter) {
    _AssigneeFilter.all => true,
    _AssigneeFilter.teams => a.role == null,
    _AssigneeFilter.branchMarketing =>
      a.id == 'all_branch_marketing' || a.role == UserRole.marketing,
    _AssigneeFilter.promotionMarketing =>
      a.id == 'all_marketing_promotion' ||
          a.role == UserRole.marketingPromotion,
    _AssigneeFilter.delegates => a.id == 'all' || a.role == UserRole.delegate,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final a in _options(l10n))
        if (_matches(a) &&
            (q.isEmpty ||
                a.name.toLowerCase().contains(q) ||
                a.detail.toLowerCase().contains(q)))
          a,
    ];
    final filters = [
      (_AssigneeFilter.all, l10n.all),
      (_AssigneeFilter.teams, l10n.ctTeams),
      (_AssigneeFilter.branchMarketing, l10n.ctBranchMarketing),
      (_AssigneeFilter.promotionMarketing, l10n.ctPromotionMarketing),
      if (!_marketingOnly) (_AssigneeFilter.delegates, l10n.ctDelegates),
    ];
    const side = EdgeInsets.symmetric(horizontal: TashilSpacing.lg);
    return Scaffold(
      backgroundColor: scheme.surfaceContainerHigh,
      appBar: AppBar(
        backgroundColor: scheme.surfaceContainerHigh,
        leading: const CloseButton(),
        title: Text(l10n.ctAssigneeTitle),
      ),
      // One scroll view: with large text and the keyboard open the search
      // and the filters leave no room for a list of its own.
      body: SnackBarClearance(
        builder: (context, clearance) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: side.copyWith(
                top: TashilSpacing.sm,
                bottom: TashilSpacing.sm,
              ),
              sliver: SliverList.list(
                children: [
                  TashilTextField(
                    key: const Key('assignee_search'),
                    label: l10n.ctAssigneeSearch,
                    controller: _search,
                    leadingIcon: Icons.search_rounded,
                    clearable: true,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                  Wrap(
                    spacing: TashilSpacing.sm,
                    children: [
                      for (final (value, label) in filters)
                        FilterChip(
                          label: Text(label),
                          selected: _filter == value,
                          onSelected: (_) => setState(() => _filter = value),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (shown.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: l10n.ctAssigneeEmpty,
                ),
              )
            else
              SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final a = shown[i];
                  final selected = a.id == widget.selectedId;
                  return ListTile(
                    key: ValueKey('assignee_${a.id}'),
                    contentPadding: side,
                    selected: selected,
                    leading: CircleAvatar(
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                      child: Icon(a.icon),
                    ),
                    title: Text(a.name),
                    subtitle: Text(a.detail),
                    trailing: selected ? const Icon(Icons.check_rounded) : null,
                    onTap: () => Navigator.pop(context, (a.id, a.storedName)),
                  );
                },
              ),
            SliverPadding(
              padding: EdgeInsets.only(bottom: TashilSpacing.lg + clearance),
            ),
          ],
        ),
      ),
    );
  }
}
