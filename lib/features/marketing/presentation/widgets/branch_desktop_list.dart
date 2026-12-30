import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Which branch is open on a desktop browser (null = the first one).
class DesktopBranchSelection extends ValueNotifier<String?> {
  DesktopBranchSelection() : super(null);

  int _todayRequests = 0;

  /// Grows with each [openToday], also when the branch does not change.
  int get todayRequests => _todayRequests;

  /// Opened from the home, whose numbers are today's: the branches tab goes
  /// back to today and drops its search and filters.
  void openToday(String? branch) {
    _todayRequests++;
    if (branch != null && branch != value) {
      value = branch;
    } else {
      notifyListeners();
    }
  }
}

/// One followed branch in [BranchDesktopList].
class BranchDesktopItem {
  const BranchDesktopItem({
    required this.name,
    required this.summary,
    required this.progress,
    required this.menu,
  });

  final String name;
  final String summary;

  /// Checked delegates out of those who came today, 0 to 1.
  final double progress;
  final Widget menu;
}

/// The followed branches beside the open one on a desktop browser
/// (TAS-1161). Display only; the state is in `BranchHomeScreen`.
class BranchDesktopList extends StatelessWidget {
  const BranchDesktopList({
    super.key,
    required this.items,
    required this.selected,
    required this.status,
    required this.onSelect,
    required this.onAdd,
    required this.onRefresh,
  });

  final List<BranchDesktopItem> items;
  final String selected;

  /// Last sync time, or what is loading now.
  final Widget? status;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: TashilSpacing.sm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        l10n.mktFollowedBranches(items.length),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ?status,
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('branch_desktop_refresh'),
                  tooltip: l10n.mktRefresh,
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                const SizedBox(width: TashilSpacing.xs),
                FilledButton.icon(
                  key: const Key('branch_desktop_add'),
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_location_alt_rounded),
                  label: Text(l10n.marketingAddBranch),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: TashilSpacing.lg),
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: TashilSpacing.sm),
            itemBuilder: (context, i) => _tile(context, items[i]),
          ),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, BranchDesktopItem item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isSelected = item.name == selected;
    final onColor = isSelected ? scheme.onSecondaryContainer : scheme.onSurface;
    return Semantics(
      selected: isSelected,
      child: Card.filled(
        key: ValueKey('branch_desktop_${item.name}'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: isSelected ? scheme.secondaryContainer : null,
        child: InkWell(
          onTap: () => onSelect(item.name),
          child: Padding(
            padding: const EdgeInsets.all(TashilSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(
                          TashilRadius.medium,
                        ),
                      ),
                      child: Icon(
                        Icons.storefront_rounded,
                        color: scheme.onPrimary,
                      ),
                    ),
                    const SizedBox(width: TashilSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: onColor,
                            ),
                          ),
                          Text(
                            item.summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isSelected
                                  ? onColor
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    item.menu,
                  ],
                ),
                const SizedBox(height: TashilSpacing.md),
                LinearProgressIndicator(
                  value: item.progress,
                  backgroundColor: scheme.surface,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
