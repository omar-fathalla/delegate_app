import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1105: compact `done/total` label for a task card (list screens).
/// Every step done uses `primary`, otherwise the secondary container.
class TaskChecklistProgressLabel extends StatelessWidget {
  const TaskChecklistProgressLabel({super.key, required this.items});

  final List<TaskChecklistItem> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = checklistProgress(items);
    final full = p.total > 0 && p.done == p.total;
    final bg = full ? cs.primary : cs.secondaryContainer;
    final fg = full ? cs.onPrimary : cs.onSecondaryContainer;
    return Semantics(
      label: AppLocalizations.of(
        context,
      )!.taskChecklistProgressLabel(p.done, p.total),
      excludeSemantics: true,
      child: Container(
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
            Icon(Symbols.checklist_rounded, size: 14, color: fg),
            const SizedBox(width: TashilSpacing.xs),
            Text(
              '${p.done}/${p.total}',
              textDirection: TextDirection.ltr,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// TAS-1105: the steps on the task details screen: count, progress bar, one
/// checkbox per step with the time it was done. [onToggle] is null for
/// viewers who may not tick (the sender, other staff): then read only.
class TaskChecklistCard extends StatelessWidget {
  const TaskChecklistCard({
    super.key,
    required this.items,
    this.onToggle,
    this.busyItemId,
  });

  final List<TaskChecklistItem> items;
  final void Function(TaskChecklistItem item, bool done)? onToggle;

  /// The step whose save is in flight (its checkbox is disabled meanwhile).
  final String? busyItemId;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final p = checklistProgress(items);
    return Card.filled(
      key: const ValueKey('task_checklist_card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(TashilSpacing.sm),
                    child: Icon(Symbols.checklist_rounded, color: cs.onPrimary),
                  ),
                ),
                const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: Text(l10n.taskChecklistTitle, style: tt.titleMedium),
                ),
                Text(
                  '${p.done}/${p.total}',
                  key: const ValueKey('task_checklist_count'),
                  textDirection: TextDirection.ltr,
                  style: tt.titleMedium?.copyWith(color: cs.primary),
                ),
              ],
            ),
            const SizedBox(height: TashilSpacing.md),
            LinearProgressIndicator(
              value: p.total == 0 ? 0 : p.done / p.total,
              borderRadius: BorderRadius.circular(TashilRadius.full),
              semanticsLabel: l10n.taskChecklistProgressLabel(p.done, p.total),
            ),
            const SizedBox(height: TashilSpacing.sm),
            for (final item in items)
              CheckboxListTile(
                key: ValueKey('task_checklist_item_${item.id}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: item.isCompleted,
                onChanged: onToggle == null || busyItemId == item.id
                    ? null
                    : (v) => onToggle!(item, v ?? false),
                title: Text(
                  item.title,
                  style: item.isCompleted
                      ? tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant)
                      : null,
                ),
                subtitle: item.completedAt == null
                    ? null
                    : Row(
                        children: [
                          Icon(
                            Symbols.schedule_rounded,
                            size: 16,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: TashilSpacing.xs),
                          Flexible(
                            child: Text(
                              l10n.taskChecklistDoneAt(
                                DateFormat(
                                  'd MMM • h:mm a',
                                  locale,
                                ).format(item.completedAt!.toLocal()),
                              ),
                              style: tt.bodySmall?.copyWith(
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

/// TAS-1105: «فاضل N خطوات» line over a disabled «تم».
class TaskChecklistBlockedHint extends StatelessWidget {
  const TaskChecklistBlockedHint({super.key, required this.left});

  final int left;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      key: const ValueKey('task_checklist_blocked_hint'),
      padding: const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
      child: Row(
        children: [
          Icon(Symbols.info_rounded, size: 18, color: cs.onSurfaceVariant),
          const SizedBox(width: TashilSpacing.xs),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.taskChecklistStepsLeft(left),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// TAS-1105: the sender's step editor (create and edit task): add, remove,
/// reorder up to [kMaxTaskChecklistItems], and «all steps before تم».
class TaskChecklistEditor extends StatefulWidget {
  const TaskChecklistEditor({
    super.key,
    required this.initial,
    required this.requireAll,
    required this.onChanged,
    this.enabled = true,
    this.initiallyExpanded = false,
  });

  final List<TaskChecklistItem> initial;
  final bool requireAll;

  /// Called with the steps as typed (blank ones included; the caller
  /// normalizes on save) and the switch.
  final void Function(List<TaskChecklistItem> items, bool requireAll) onChanged;

  /// False when the task goes to many delegates: steps are for one delegate.
  final bool enabled;
  final bool initiallyExpanded;

  @override
  State<TaskChecklistEditor> createState() => _TaskChecklistEditorState();
}

class _TaskChecklistEditorState extends State<TaskChecklistEditor> {
  late List<TaskChecklistItem> _items;
  late List<TextEditingController> _controllers;
  late bool _requireAll;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.initial);
    _controllers = [
      for (final i in _items) TextEditingController(text: i.title),
    ];
    _requireAll = widget.requireAll;
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _emit() => widget.onChanged(List.unmodifiable(_items), _requireAll);

  void _add() {
    if (_items.length >= kMaxTaskChecklistItems) return;
    setState(() {
      _items.add(
        TaskChecklistItem(
          id: newChecklistItemId({for (final i in _items) i.id}),
          title: '',
        ),
      );
      _controllers.add(TextEditingController());
    });
    _emit();
  }

  void _remove(int index) {
    setState(() {
      _items.removeAt(index);
      _controllers.removeAt(index).dispose();
    });
    _emit();
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _items.removeAt(oldIndex);
      final c = _controllers.removeAt(oldIndex);
      _items.insert(newIndex, item);
      _controllers.insert(newIndex, c);
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    final count = _items.length;
    return Card.filled(
      key: const ValueKey('task_checklist_editor'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: widget.initiallyExpanded || count > 0,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: DecoratedBox(
          decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(TashilSpacing.sm),
            child: Icon(Symbols.checklist_rounded, color: cs.onPrimary),
          ),
        ),
        title: Text(l10n.taskChecklistTitle),
        subtitle: Text(
          widget.enabled
              ? l10n.taskChecklistCount(count)
              : l10n.taskChecklistSharedHint,
        ),
        childrenPadding: const EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.lg,
          0,
          TashilSpacing.lg,
          TashilSpacing.lg,
        ),
        children: !widget.enabled
            ? const []
            : [
                const SizedBox(height: TashilSpacing.sm),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: count,
                  onReorder: (o, n) => _reorder(o, n > o ? n - 1 : n),
                  itemBuilder: (context, i) => Padding(
                    key: ValueKey('task_checklist_edit_${_items[i].id}'),
                    padding: const EdgeInsetsDirectional.only(
                      bottom: TashilSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: i,
                          child: Tooltip(
                            message: l10n.taskChecklistReorderStep,
                            child: Icon(
                              Symbols.drag_indicator_rounded,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: TashilSpacing.sm),
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: cs.primary,
                          child: Text(
                            '${i + 1}',
                            style: tt.labelMedium?.copyWith(
                              color: cs.onPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: TashilSpacing.sm),
                        Expanded(
                          child: TextField(
                            key: ValueKey('task_checklist_field_$i'),
                            controller: _controllers[i],
                            maxLength: 120,
                            decoration: InputDecoration(
                              isDense: true,
                              counterText: '',
                              labelText: l10n.taskChecklistStepLabel(i + 1),
                            ),
                            onChanged: (v) {
                              _items[i] = _items[i].copyWith(title: v);
                              _emit();
                            },
                          ),
                        ),
                        IconButton(
                          key: ValueKey('task_checklist_remove_$i'),
                          tooltip: l10n.taskChecklistRemoveStep,
                          onPressed: () => _remove(i),
                          icon: const Icon(Symbols.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: count >= kMaxTaskChecklistItems
                      ? Padding(
                          padding: const EdgeInsetsDirectional.all(
                            TashilSpacing.sm,
                          ),
                          child: Text(
                            l10n.taskChecklistMaxReached,
                            style: tt.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        )
                      : TextButton.icon(
                          key: const ValueKey('task_checklist_add'),
                          onPressed: _add,
                          icon: const Icon(Symbols.add_rounded),
                          label: Text(l10n.taskChecklistAddStep),
                        ),
                ),
                const Divider(),
                SwitchListTile(
                  key: const ValueKey('task_checklist_require_all'),
                  contentPadding: EdgeInsets.zero,
                  value: _requireAll,
                  onChanged: (v) {
                    setState(() => _requireAll = v);
                    _emit();
                  },
                  title: Text(l10n.taskChecklistRequireAll),
                  subtitle: Text(l10n.taskChecklistRequireAllHint),
                ),
              ],
      ),
    );
  }
}
