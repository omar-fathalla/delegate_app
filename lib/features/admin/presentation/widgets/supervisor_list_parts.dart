import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/pull_to_refresh.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1130: pieces shared by the tabs of the company supervisor's «سجل
/// الحضور» and «نظام الصور». One 16dp margin and one 16dp gap everywhere.

/// A list tab: filters and records scroll together, so nothing is squeezed
/// on a short phone, with large text or with the keyboard open.
class SupervisorListView extends StatelessWidget {
  const SupervisorListView({
    super.key,
    required this.header,
    required this.slivers,
    this.onRefresh,
    this.bottomPadding = TashilSpacing.lg,
  });

  /// The rows above the list, each followed by a 16dp gap. A row draws its
  /// own side margin only when it scrolls sideways ([SupervisorFilterGroup]).
  final List<Widget> header;
  final List<Widget> slivers;
  final Future<void> Function()? onRefresh;

  /// Room for a FAB under the last record.
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final view = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverList.list(
          children: [
            const SizedBox(height: TashilSpacing.lg),
            for (final row in header) ...[
              if (row is SupervisorFilterGroup)
                row
              else
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: TashilSpacing.lg,
                  ),
                  child: row,
                ),
              const SizedBox(height: TashilSpacing.lg),
            ],
          ],
        ),
        ...slivers,
        SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
      ],
    );
    final refresh = onRefresh;
    return refresh == null
        ? view
        : PullToRefresh(onRefresh: refresh, child: view);
  }
}

/// The records of a [SupervisorListView]: 16dp margins, 16dp apart.
class SupervisorRecordsSliver extends StatelessWidget {
  const SupervisorRecordsSliver({
    super.key,
    required this.count,
    required this.builder,
  });

  final int count;
  final IndexedWidgetBuilder builder;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsetsDirectional.symmetric(
      horizontal: TashilSpacing.lg,
    ),
    sliver: SliverList.separated(
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(height: TashilSpacing.lg),
      itemBuilder: builder,
    ),
  );
}

/// Loading, empty or failed: centred in what is left of the screen.
class SupervisorStateSliver extends StatelessWidget {
  /// Card-shaped placeholders; [cards] false (a photo grid) shows the
  /// loading indicator.
  const SupervisorStateSliver.loading({super.key, this.cards = true})
    : icon = null,
      title = '',
      message = null,
      actionLabel = null,
      onRetry = null;

  const SupervisorStateSliver({
    super.key,
    required IconData this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onRetry,
  }) : cards = false;

  final bool cards;
  final IconData? icon;
  final String title;
  final String? message;

  /// The button's text; «إعادة المحاولة» when null.
  final String? actionLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    if (icon == null && cards) {
      return SupervisorRecordsSliver(
        count: 4,
        builder: (_, _) => const SummaryCardSkeleton(
          facts: 3,
          margin: EdgeInsetsDirectional.zero,
        ),
      );
    }
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: icon == null
            ? const Padding(
                padding: EdgeInsets.all(TashilSpacing.xl),
                child: TashilLoadingIndicator(),
              )
            : EmptyState(
                icon: icon,
                title: title,
                message: message,
                action: onRetry == null
                    ? null
                    : FilledButton.tonal(
                        onPressed: onRetry,
                        child: Text(
                          actionLabel ?? AppLocalizations.of(context)!.retry,
                        ),
                      ),
              ),
      ),
    );
  }
}

/// The connected filter group (C-06) across the screen's width; scrolls
/// sideways when the labels are wider than the phone.
class SupervisorFilterGroup extends StatelessWidget {
  const SupervisorFilterGroup({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  /// Value to label, in order.
  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsetsDirectional.symmetric(
      horizontal: TashilSpacing.lg,
    ),
    child: ButtonGroup<String>(
      variant: ButtonGroupVariant.connected,
      dense: true,
      selected: {selected},
      onSelectionChanged: (v) => onSelected(v.first),
      items: [
        for (final e in options.entries)
          ButtonGroupItem(
            key: Key('supervisor_filter_${e.key}'),
            value: e.key,
            label: e.value,
          ),
      ],
    ),
  );
}

/// Search by delegate, with up to two tonal icon buttons after it.
class SupervisorSearchRow extends StatelessWidget {
  const SupervisorSearchRow({
    super.key,
    required this.controller,
    required this.onChanged,
    this.actions = const [],
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => SearchBar(
              controller: controller,
              hintText: l10n.supervisorSearchDelegate,
              elevation: const WidgetStatePropertyAll(0),
              constraints: const BoxConstraints(
                minHeight: TashilSizes.minTouch,
              ),
              padding: const WidgetStatePropertyAll(
                EdgeInsetsDirectional.only(
                  start: TashilSpacing.lg,
                  end: TashilSpacing.xs,
                ),
              ),
              leading: const Icon(Icons.search_rounded),
              trailing: [
                if (controller.text.isNotEmpty)
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).clearButtonTooltip,
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () {
                      controller.clear();
                      onChanged();
                    },
                  ),
              ],
              onChanged: (_) => onChanged(),
            ),
          ),
        ),
        for (final a in actions) ...[
          const SizedBox(width: TashilSpacing.sm),
          a,
        ],
      ],
    );
  }
}

/// «تصفية»: a dot while a filter is on, so a short list is never a surprise.
class SupervisorFilterButton extends StatelessWidget {
  const SupervisorFilterButton({
    super.key,
    required this.active,
    required this.onPressed,
  });

  final bool active;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: AppLocalizations.of(context)!.supervisorFilterTooltip,
    onPressed: onPressed,
    icon: Badge(isLabelVisible: active, child: const Icon(Icons.tune_rounded)),
  );
}

/// The delegate's photo or initial, the size of a card's icon.
class SupervisorAvatar extends StatelessWidget {
  const SupervisorAvatar({super.key, required this.name, this.photoUrl});

  final String name;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AppAvatar(
      imageUrl: photoUrl,
      fallbackText: name,
      radius: 22,
      backgroundColor: cs.primary,
      foregroundColor: cs.onPrimary,
    );
  }
}

/// Builds again once the branches finish loading, so every
/// [supervisorBranchText] inside turns into its Arabic name.
class SupervisorBranchNames extends StatelessWidget {
  const SupervisorBranchNames({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: BranchDisplayCache.instance.version,
    builder: (context, _, _) => builder(context),
  );
}

/// A branch as the person knows it (its Arabic name), in the app language
/// when it is not recorded. Use under a [SupervisorBranchNames].
String supervisorBranchText(AppLocalizations l10n, String? branch) =>
    BranchDisplayCache.instance.displayName(branchDisplayText(l10n, branch));
