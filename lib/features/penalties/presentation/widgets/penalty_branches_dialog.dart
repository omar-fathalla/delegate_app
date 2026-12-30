import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Picks the branches whose penalties are listed, on a desktop page
/// (TAS-1162; the phone uses a bottom sheet). [branches] are `{id, name}`.
/// Returns the picked ids (empty = every branch), null when dismissed.
Future<Set<String>?> showPenaltyBranchesDialog(
  BuildContext context, {
  required List<Map<String, String>> branches,
  required Set<String> selected,
}) => showTashilDialog<Set<String>>(
  context: context,
  builder: (_) => _PenaltyBranchesDialog(branches, selected),
);

class _PenaltyBranchesDialog extends StatefulWidget {
  const _PenaltyBranchesDialog(this.branches, this.selected);

  final List<Map<String, String>> branches;
  final Set<String> selected;

  @override
  State<_PenaltyBranchesDialog> createState() => _PenaltyBranchesDialogState();
}

class _PenaltyBranchesDialogState extends State<_PenaltyBranchesDialog> {
  late final Set<String> _picked = {...widget.selected};
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final b in widget.branches)
        if ((b['name'] ?? '').toLowerCase().contains(query)) b,
    ];
    return AlertDialog(
      key: const Key('penalty_branches_dialog'),
      title: Text(l10n.penSelectDisplayBranches),
      content: SizedBox(
        width: 480,
        height: MediaQuery.sizeOf(context).height * 0.5,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.searchBranchName,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.clear,
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
            const SizedBox(height: TashilSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _picked.isEmpty
                        ? l10n.penShowingAllBranches
                        : l10n.penBranchesSelected(_picked.length),
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _picked.isEmpty
                      ? null
                      : () => setState(_picked.clear),
                  child: Text(l10n.clearSelection),
                ),
              ],
            ),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        l10n.noMatchingBranches,
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  // The rows' ink needs a Material inside the dialog's scroll.
                  : Material(
                      type: MaterialType.transparency,
                      child: ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final id = shown[i]['id']!;
                          return CheckboxListTile(
                            key: ValueKey('penalty_branch_$id'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _picked.contains(id),
                            title: Text(shown[i]['name'] ?? ''),
                            subtitle: Text(l10n.codeLabel(Bidi.ltr(id))),
                            onChanged: (on) => setState(
                              () => on == true
                                  ? _picked.add(id)
                                  : _picked.remove(id),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          key: const Key('penalty_branches_apply'),
          onPressed: () => Navigator.pop(context, _picked),
          child: Text(
            _picked.isEmpty
                ? l10n.confirmShowAllBranches
                : l10n.confirmFilterCount(_picked.length),
          ),
        ),
      ],
    );
  }
}
