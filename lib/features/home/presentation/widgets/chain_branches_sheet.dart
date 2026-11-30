import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// Loads one chain's branches (nested + root, merged). Injected for tests.
typedef ChainBranchesLoad = Future<ChainBranches> Function(String orgId);

/// One entry per chain, keyed by `organizationUID` (two chains can share a
/// name, TAS-416). The open chain is always in the list, first.
@visibleForTesting
List<Delegate> chainsOf(Delegate current, List<Delegate> memberships) {
  final byOrg = <String, Delegate>{};
  final currentOrg = current.organizationUID.trim();
  if (currentOrg.isNotEmpty) byOrg[currentOrg] = current;
  for (final m in memberships) {
    final org = m.organizationUID.trim();
    if (org.isEmpty || byOrg.containsKey(org)) continue;
    byOrg[org] = m;
  }
  final rest =
      byOrg.values.where((d) => d.organizationUID.trim() != currentOrg).toList()
        ..sort((a, b) => a.organizationName.compareTo(b.organizationName));
  return [?byOrg[currentOrg], ...rest];
}

/// The open chain on the home welcome card (TAS-416): one chip with the
/// chain the delegate works in now. It opens the «chains and branches»
/// sheet: the chains first when the delegate is in more than one, or the
/// open chain's branches straight away when in one only.
class HomeChainChip extends StatelessWidget {
  const HomeChainChip({
    super.key,
    required this.current,
    required this.memberships,
    this.loadBranches,
  });

  final Delegate current;
  final ValueListenable<List<Delegate>> memberships;
  final ChainBranchesLoad? loadBranches;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final label = localizeChainName(current.organizationName, l10n);
    final fg = scheme.onSecondaryContainer;
    return Semantics(
      identifier: 'home_chain_chip',
      button: true,
      label: label,
      hint: l10n.homeChainChipHint,
      excludeSemantics: true,
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(TashilRadius.small),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('home_chain_chip'),
          onTap: () => showChainBranchesSheet(
            context: context,
            current: current,
            memberships: memberships,
            loadBranches: loadBranches,
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: TashilSpacing.sm,
              vertical: TashilSpacing.xs,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.domain_rounded, size: 16, color: fg),
                const SizedBox(width: TashilSpacing.xs),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
                const SizedBox(width: TashilSpacing.xs),
                Icon(Icons.expand_more_rounded, size: 18, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A modal bottom sheet (design-system «long lists»: opens at half the
/// screen, pulls to full screen) to look at the chains and their branches.
/// View only: switching chains stays in «تبديل المنظمة».
Future<void> showChainBranchesSheet({
  required BuildContext context,
  required Delegate current,
  required ValueListenable<List<Delegate>> memberships,
  ChainBranchesLoad? loadBranches,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // The theme's drag handle (tap or drag it) sits above the content.
    showDragHandle: true,
    clipBehavior: Clip.antiAlias,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      minChildSize: 0,
      maxChildSize: 1,
      snap: true,
      snapSizes: const [0.5],
      builder: (c, scroll) => ChainBranchesSheet(
        current: current,
        memberships: memberships,
        loadBranches: loadBranches ?? ChainBranchesLoader().load,
        scrollController: scroll,
      ),
    ),
  );
}

class ChainBranchesSheet extends StatefulWidget {
  const ChainBranchesSheet({
    super.key,
    required this.current,
    required this.memberships,
    required this.loadBranches,
    this.scrollController,
  });

  final Delegate current;
  final ValueListenable<List<Delegate>> memberships;
  final ChainBranchesLoad loadBranches;
  final ScrollController? scrollController;

  @override
  State<ChainBranchesSheet> createState() => _ChainBranchesSheetState();
}

class _ChainBranchesSheetState extends State<ChainBranchesSheet> {
  final _search = TextEditingController();

  /// The chain whose branches are shown, by `organizationUID`; null shows
  /// the chains.
  String? _openOrg;

  /// Branches are read once per chain while the sheet is open.
  final Map<String, Future<ChainBranches>> _branches = {};

  @override
  void initState() {
    super.initState();
    widget.memberships.addListener(_onMemberships);
    if (_chains.length <= 1) _openOrg = widget.current.organizationUID;
  }

  @override
  void dispose() {
    widget.memberships.removeListener(_onMemberships);
    _search.dispose();
    super.dispose();
  }

  List<Delegate> get _chains =>
      chainsOf(widget.current, widget.memberships.value);

  bool get _single => _chains.length <= 1;

  /// The memberships came back from the server while the sheet is open
  /// (cache first, then refresh): the list follows, and an open chain that
  /// is no longer there goes back to the chains.
  void _onMemberships() {
    if (!mounted) return;
    setState(() {
      final open = _openOrg;
      if (open != null &&
          !_chains.any((d) => d.organizationUID.trim() == open.trim())) {
        _openOrg = _single ? widget.current.organizationUID : null;
      }
      if (_openOrg == null && _single) {
        _openOrg = widget.current.organizationUID;
      }
    });
  }

  void _open(String? org) {
    setState(() {
      _openOrg = org;
      _search.clear();
    });
  }

  Future<ChainBranches> _branchesOf(String org) =>
      _branches.putIfAbsent(org, () => widget.loadBranches(org));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final chains = _chains;
    final open = _openOrg;
    final openChain = open == null
        ? null
        : chains.where((d) => d.organizationUID == open).firstOrNull ??
              widget.current;
    final title = openChain == null
        ? l10n.homeChainsSheetTitle
        : l10n.homeChainBranchesTitle(
            localizeChainName(openChain.organizationName, l10n),
          );

    final header = ColoredBox(
      color: scheme.surfaceContainerLow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: TashilSpacing.xs,
              end: TashilSpacing.lg,
            ),
            child: Row(
              children: [
                if (openChain != null && !_single)
                  IconButton(
                    key: const Key('chain_sheet_back'),
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    icon: const BackButtonIcon(),
                    onPressed: () => _open(null),
                  )
                else
                  const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(TashilSpacing.lg),
            child: SearchBar(
              key: const Key('chain_sheet_search'),
              controller: _search,
              hintText: openChain == null
                  ? l10n.homeSearchChains
                  : l10n.homeSearchBranches,
              leading: const Icon(Icons.search_rounded),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );

    final query = _search.text.trim().toLowerCase();
    final List<Widget> body;
    if (openChain == null) {
      final shown = query.isEmpty
          ? chains
          : chains
                .where(
                  (d) =>
                      d.organizationName.toLowerCase().contains(query) ||
                      localizeChainName(
                        d.organizationName,
                        l10n,
                      ).toLowerCase().contains(query),
                )
                .toList();
      body = [
        if (shown.isEmpty) _message(context, l10n.homeNoSearchResults),
        SliverList.builder(
          itemCount: shown.length,
          itemBuilder: (c, i) {
            final d = shown[i];
            final isCurrent =
                d.organizationUID == widget.current.organizationUID;
            return ListTile(
              key: ValueKey('chain_${d.organizationUID}'),
              leading: Icon(
                isCurrent ? Symbols.domain_rounded : Symbols.storefront_rounded,
              ),
              title: Text(localizeChainName(d.organizationName, l10n)),
              subtitle: isCurrent ? Text(l10n.homeCurrentChain) : null,
              trailing: Icon(
                Directionality.of(c) == TextDirection.rtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
              ),
              onTap: () => _open(d.organizationUID),
            );
          },
        ),
      ];
    } else {
      body = [
        FutureBuilder<ChainBranches>(
          future: _branchesOf(openChain.organizationUID),
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(TashilSpacing.xl),
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }
            final result = snap.data;
            if (result == null || result.failed) {
              return _message(c, l10n.homeBranchesLoadFailed);
            }
            final all = result.branches;
            if (all.isEmpty) return _message(c, l10n.homeNoBranches);
            final shown = query.isEmpty
                ? all
                : all
                      .where((b) => b.branchName.toLowerCase().contains(query))
                      .toList();
            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: TashilSpacing.lg,
                    ),
                    child: Text(
                      l10n.homeBranchesCount(all.length),
                      key: const Key('chain_sheet_branch_count'),
                      style: Theme.of(c).textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                if (shown.isEmpty) _message(c, l10n.homeNoSearchResults),
                SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (c, i) => _branchTile(shown[i]),
                ),
              ],
            );
          },
        ),
      ];
    }

    return CustomScrollView(
      controller: widget.scrollController,
      slivers: [
        PinnedHeaderSliver(child: header),
        ...body,
        const SliverToBoxAdapter(child: SizedBox(height: TashilSpacing.lg)),
      ],
    );
  }

  Widget _branchTile(Branch b) => ListTile(
    key: ValueKey('branch_${b.id}'),
    leading: const Icon(Symbols.store_rounded),
    title: Text(b.branchName),
  );

  Widget _message(BuildContext context, String text) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.all(TashilSpacing.xl),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
