import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1129: the connected filter group (C-06) of a requests list, each
/// status with its count. Values are the stored `status` strings, or `all`.
/// Wider than a phone in some languages: put it in a horizontal scroll view.
class StatusCountFilter extends StatelessWidget {
  const StatusCountFilter({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.pending,
    required this.approved,
    required this.rejected,
    required this.all,
  });

  final String selected;
  final ValueChanged<String> onSelected;
  final int pending;
  final int approved;
  final int rejected;
  final int all;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ButtonGroup<String>(
      variant: ButtonGroupVariant.connected,
      selected: {selected},
      onSelectionChanged: (v) => onSelected(v.first),
      items: [
        ButtonGroupItem(
          value: 'pending',
          label: l10n.filterPendingCount(Bidi.ltr('$pending')),
        ),
        ButtonGroupItem(
          value: 'approved',
          label: l10n.filterApprovedCount(Bidi.ltr('$approved')),
        ),
        ButtonGroupItem(
          value: 'rejected',
          label: l10n.filterRejectedCount(Bidi.ltr('$rejected')),
        ),
        ButtonGroupItem(
          value: 'all',
          label: l10n.filterAllCount(Bidi.ltr('$all')),
        ),
      ],
    );
  }
}
