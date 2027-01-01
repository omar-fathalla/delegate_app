import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_delegate_requests.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/profile/presentation/pages/profile_screen.dart';
import 'package:delegate_app/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_profile_edit_access.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_choice_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/pull_to_refresh.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/admin/data/datasources/delegate_hold_remote.dart';
import 'package:delegate_app/core/security/delegate_status_policy.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_hold_access.dart';
import 'package:delegate_app/features/admin/presentation/utils/delegate_hold_failure_text.dart';
import 'package:delegate_app/features/admin/presentation/utils/force_logout_failure_text.dart';
import 'package:delegate_app/features/admin/presentation/widgets/delete_delegate_request_sheet.dart';
import 'package:delegate_app/features/admin/presentation/pages/edit_delegate_profile_screen.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/supervisor_penalty_sheet.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';

/// TAS-1003: a chain admin sees their own chain only: no chain filter, no
/// «إضافة مندوب» (that form is the company supervisor's), and no read of
/// every `organizations` doc for the filter.
bool adminDelegatesChainScoped(Delegate admin) =>
    admin.role == UserRole.organizationAdmin;

/// The list load for a company admin / supervisor (every chain of their
/// company) or a chain admin (their chain). TAS-642: the caller's chain copy
/// of a delegate wins, so the card shows and acts on that copy.
///
/// TAS-1003: a chain admin always stays in their chain. With a `companyUID`
/// too, only that company of their chain (the same scope as their badges);
/// before, a `companyUID` sent the load to that company in every chain.
LoadCompanyDelegates loadCompanyDelegatesFor(Delegate admin) {
  if (adminDelegatesChainScoped(admin)) {
    return LoadCompanyDelegates(
      organizationUID: admin.organizationUID,
      companyUID: admin.companyUID,
      preferOrganizationUID: admin.organizationUID,
      keepListOnReload: true,
    );
  }
  return LoadCompanyDelegates(
    organizationUID: admin.companyUID.isNotEmpty ? '' : admin.organizationUID,
    companyUID: admin.companyUID,
    preferOrganizationUID: admin.organizationUID,
    keepListOnReload: true,
  );
}

class AdminDelegatesScreen extends StatelessWidget {
  final Delegate adminDelegate;

  const AdminDelegatesScreen({super.key, required this.adminDelegate});

  @override
  Widget build(BuildContext context) {
    // TAS-1003: a chain admin with no chain on the account has no scope; an
    // empty organization would load every chain, so show nothing instead.
    if (adminDelegatesChainScoped(adminDelegate) &&
        adminDelegate.organizationUID.trim().isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.people_outline_rounded,
          title: AppLocalizations.of(context)!.noDelegatesFound,
        ),
      );
    }
    return BlocProvider(
      create: (_) =>
          sl<AdminDelegatesBloc>()..add(loadCompanyDelegatesFor(adminDelegate)),
      child: AdminDelegatesView(adminDelegate: adminDelegate),
    );
  }
}

class AdminDelegatesView extends StatefulWidget {
  final Delegate adminDelegate;
  const AdminDelegatesView({super.key, required this.adminDelegate});

  @override
  State<AdminDelegatesView> createState() => _AdminDelegatesViewState();
}

class _AdminDelegatesViewState extends State<AdminDelegatesView> {
  final TextEditingController _searchController = TextEditingController();
  DelegateStatus? _selectedStatus;
  String? _selectedOrgUID;
  List<Map<String, String>> _availableOrganizations = [];

  bool get _chainScoped => adminDelegatesChainScoped(widget.adminDelegate);

  @override
  void initState() {
    super.initState();
    if (!_chainScoped) _loadOrganizations();
  }

  Future<void> _loadOrganizations() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('organizations')
          .get();
      final companyUID = widget.adminDelegate.companyUID;
      final List<Map<String, String>> orgs = [];
      if (companyUID.isEmpty) {
        orgs.addAll(
          snap.docs.map((d) {
            // TAS-881: keep the raw name; it is localized when drawn.
            final name = d.data()['name']?.toString() ?? d.id;
            return {'id': d.id, 'name': name};
          }),
        );
      } else {
        final checks = await Future.wait(
          snap.docs.map((d) async {
            try {
              final cDoc = await FirebaseFirestore.instance
                  .collection('organizations')
                  .doc(d.id)
                  .collection('companies')
                  .doc(companyUID)
                  .get();
              if (!cDoc.exists) return null;
              final name = d.data()['name']?.toString() ?? d.id;
              return {'id': d.id, 'name': name};
            } catch (_) {
              return null;
            }
          }),
        );
        orgs.addAll(checks.whereType<Map<String, String>>());
      }
      if (mounted) {
        setState(() => _availableOrganizations = orgs);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Delegate> _filterDelegates(
    List<Delegate> delegates,
    Map<String, String> orgsMap,
  ) {
    final query = _searchController.text.toLowerCase().trim();
    // TAS-881: compare chains by identity, not by display text.
    final selectedOrgRaw = _selectedOrgUID != null
        ? orgsMap[_selectedOrgUID]
        : null;
    final selectedOrgKey = selectedOrgRaw == null
        ? null
        : chainCompareKey(selectedOrgRaw);
    // TAS-922: the menu shows one entry per chain, so the choice covers every
    // org doc of that chain (a delegate may match only by its doc id).
    final selectedGroup = selectedOrgRaw == null
        ? null
        : _chainGroupOf(_selectedOrgUID!, selectedOrgRaw);
    final selectedIds = <String>{
      if (selectedGroup != null)
        for (final e in orgsMap.entries)
          if (_chainGroupOf(e.key, e.value) == selectedGroup) e.key,
    };

    return delegates.where((delegate) {
      final matchesName =
          query.isEmpty ||
          delegate.fullName.toLowerCase().contains(query) ||
          delegate.phoneNumber.contains(query);
      final matchesStatus =
          _selectedStatus == null || delegate.status == _selectedStatus;
      final matchesOrg =
          _selectedOrgUID == null ||
          delegate.organizationUID == _selectedOrgUID ||
          selectedIds.contains(delegate.organizationUID) ||
          (selectedOrgKey != null &&
              selectedOrgKey.isNotEmpty &&
              (chainCompareKey(delegate.organizationName) == selectedOrgKey ||
                  delegate.allOrganizationNames.any(
                    (o) => chainCompareKey(o) == selectedOrgKey,
                  )));
      return matchesName && matchesStatus && matchesOrg;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return BlocBuilder<AdminDelegatesBloc, AdminDelegatesState>(
      builder: (context, state) {
        if (state is AdminDelegatesError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: theme.colorScheme.error,
                  size: 48,
                ),
                const SizedBox(height: 16),
                Text(
                  state.message,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: () {
                    AdminDelegatesBloc.clearCache();
                    context.read<AdminDelegatesBloc>().add(
                      loadCompanyDelegatesFor(widget.adminDelegate),
                    );
                  },
                  child: Text(l10n.retry),
                ),
              ],
            ),
          );
        } else {
          // TAS-894: loading (first open) draws the same Scaffold with the
          // search, filters and FAB, and skeleton cards in place of the list.
          // Opened as its own route (super admin) this Scaffold is the only
          // one, so a snackbar shown meanwhile is not held back until the
          // load ends.
          final loaded = state is AdminDelegatesLoaded ? state : null;
          final isLoading = loaded == null;
          final allDelegates = loaded?.delegates ?? const <Delegate>[];
          final fetchWarning = loaded?.warning;

          // Build dynamic map of organizations from fetched orgs + loaded
          // delegates. TAS-881: values are raw names (localized when drawn).
          final orgsMap = <String, String>{};
          for (final org in _availableOrganizations) {
            orgsMap[org['id']!] = org['name']!;
          }
          for (final d in allDelegates) {
            if (d.organizationUID.isNotEmpty) {
              orgsMap.putIfAbsent(
                d.organizationUID,
                () => d.organizationName.isNotEmpty
                    ? d.organizationName
                    : d.organizationUID,
              );
            }
          }
          final filteredDelegates = _filterDelegates(allDelegates, orgsMap);

          // TAS-627: inside AdminMainScreen the FAB is drawn on the shell
          // Scaffold, so a snackbar that stays until closed floats above it.
          final Widget? fab = _chainScoped
              ? null
              : FloatingActionButton.extended(
                  onPressed: () async {
                    final result = await openAddDelegateChoice(
                      context,
                      widget.adminDelegate,
                    );
                    if (result == true && context.mounted) {
                      AdminDelegatesBloc.clearCache();
                      context.read<AdminDelegatesBloc>().add(
                        loadCompanyDelegatesFor(widget.adminDelegate),
                      );
                    }
                  },
                  icon: const Icon(Icons.person_add_rounded),
                  label: Text(l10n.addDelegate),
                );
          final shellHosted = ShellFabHost.maybeOf(context) != null;
          final scaffold = Scaffold(
            body: Column(
              children: [
                // TAS-894: a reload behind the list (after an edit / suspend).
                if (loaded?.refreshing ?? false)
                  const LinearProgressIndicator(
                    key: Key('admin_delegates_refreshing'),
                  ),
                if (fetchWarning != null && fetchWarning.isNotEmpty)
                  MaterialBanner(
                    content: Text(fetchWarning),
                    actions: [
                      TextButton(
                        onPressed: () {
                          AdminDelegatesBloc.clearCache();
                          context.read<AdminDelegatesBloc>().add(
                            loadCompanyDelegatesFor(widget.adminDelegate),
                          );
                        },
                        child: Text(l10n.retry),
                      ),
                    ],
                  ),
                // ── Search & Filter Bar ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    boxShadow: [
                      BoxShadow(
                        color: theme.colorScheme.shadow.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      SearchBar(
                        key: const ValueKey('admin_delegates_search'),
                        controller: _searchController,
                        // TAS-1139 (as TAS-403, TAS-670): a tap anywhere else
                        // (⋮, a card, a chip) ends the search focus first, or
                        // Flutter gives it back when that route closes and
                        // the keyboard reopens over the bottom tabs.
                        onTapOutside: (_) =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        hintText: l10n.searchDelegates,
                        elevation: WidgetStateProperty.all(0),
                        backgroundColor: WidgetStateProperty.all(
                          theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.4,
                          ),
                        ),
                        leading: const Icon(Icons.search_rounded),
                        trailing: _searchController.text.isNotEmpty
                            ? [
                                IconButton(
                                  tooltip: MaterialLocalizations.of(
                                    context,
                                  ).clearButtonTooltip,
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                ),
                              ]
                            : null,
                        padding: WidgetStateProperty.all(
                          const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),

                      // ── Filters (TAS-640): chain menu across the width,
                      // status chips under it. Side by side they were half
                      // wide and cut the text (TAS-388 / TAS-815 / TAS-816).
                      if (!_chainScoped) ...[
                        const SizedBox(height: TashilSpacing.sm),
                        _ChainFilterMenu(
                          selectedOrgUID: _selectedOrgUID,
                          orgsMap: orgsMap,
                          allDelegates: allDelegates,
                          onSelected: (uid) =>
                              setState(() => _selectedOrgUID = uid),
                        ),
                      ],
                      const SizedBox(height: TashilSpacing.sm),
                      _StatusFilterChips(
                        selected: _selectedStatus,
                        allDelegates: allDelegates,
                        labelOf: (s) => _getStatusLabel(context, s),
                        onSelected: (s) => setState(() => _selectedStatus = s),
                      ),

                      // ── Approvals & Requests Quick Banner ──
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () {
                          // TAS-1129: the supervisor's tab of «الطلبات».
                          final requests = SupervisorRequestsScope.maybeOf(
                            context,
                          );
                          if (requests != null) {
                            requests.openSubscriptions();
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DelegateSubscriptionRequestsPage(
                                currentAdmin: widget.adminDelegate,
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(
                          TashilRadius.medium,
                        ),
                        // TAS-601: a plain kit row (primary icon, theme text)
                        // instead of the hand-picked gold banner.
                        child: Ink(
                          key: const Key('admin_delegates_requests_link'),
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: TashilSpacing.md,
                            vertical: TashilSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(
                              TashilRadius.medium,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.how_to_reg_rounded,
                                size: 20,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: TashilSpacing.sm),
                              Expanded(
                                child: Text(
                                  l10n.supDelFollowUpRequests,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_left_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Compact Delegate List ──
                Expanded(
                  // TAS-601: the kit's pull to refresh (P-09).
                  child: isLoading
                      // TAS-601: skeleton cards while the list loads (P-08).
                      ? ListView(
                          key: const Key('admin_delegates_skeleton'),
                          padding: const EdgeInsets.all(TashilSpacing.lg),
                          physics: const NeverScrollableScrollPhysics(),
                          children: const [
                            SummaryCardSkeleton(),
                            SummaryCardSkeleton(),
                            SummaryCardSkeleton(),
                            SummaryCardSkeleton(),
                          ],
                        )
                      : PullToRefresh(
                          onRefresh: () async {
                            AdminDelegatesBloc.clearCache();
                            context.read<AdminDelegatesBloc>().add(
                              loadCompanyDelegatesFor(widget.adminDelegate),
                            );
                            await _loadOrganizations();
                          },
                          child: filteredDelegates.isEmpty
                              ? SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  child: SizedBox(
                                    height:
                                        MediaQuery.of(context).size.height *
                                        0.5,
                                    child: _NoResultsView(
                                      isSearching:
                                          _searchController.text.isNotEmpty ||
                                          _selectedStatus != null ||
                                          _selectedOrgUID != null,
                                      allEmpty: allDelegates.isEmpty,
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.only(
                                    left: 14,
                                    right: 14,
                                    top: 8,
                                    bottom: 88,
                                  ),
                                  itemCount: filteredDelegates.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(height: 6),
                                  itemBuilder: (context, index) {
                                    final delegate = filteredDelegates[index];
                                    return _CompactDelegateTile(
                                      delegate: delegate,
                                      adminDelegate: widget.adminDelegate,
                                      onRefresh: () {
                                        AdminDelegatesBloc.clearCache();
                                        context.read<AdminDelegatesBloc>().add(
                                          loadCompanyDelegatesFor(
                                            widget.adminDelegate,
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                        ),
                ),
              ],
            ),
            floatingActionButton: shellHosted ? null : fab,
          );
          return ShellFab(fab: shellHosted ? fab : null, child: scaffold);
        }
      },
    );
  }

  String _getStatusLabel(BuildContext context, DelegateStatus status) {
    final l10n = AppLocalizations.of(context)!;
    switch (status) {
      case DelegateStatus.active:
        return l10n.active;
      case DelegateStatus.approved:
        return l10n.approvedStatus;
      case DelegateStatus.suspended:
        return l10n.suspended;
      case DelegateStatus.rejected:
        return l10n.rejectedStatus;
      case DelegateStatus.pending:
        return l10n.pendingStatus;
    }
  }
}

/// TAS-922: the chain an org doc belongs to in the chain filter. A doc with
/// a blank name has no chain, so it stays on its own entry.
String _chainGroupOf(String docId, String raw) {
  final key = chainCompareKey(raw);
  return key.isEmpty ? 'doc:$docId' : key;
}

/// Value of the «all chains» entry in [_ChainFilterMenu]. A fixed value
/// instead of `null`, because `DropdownMenu.onSelected(null)` also comes
/// when the typed filter text matches nothing (TAS-640, same as the
/// attendance chain menu).
const _kAllChains = 'all';

/// Chain filter (C-10 `DropdownMenu`, TAS-640) across the full width, from
/// the theme. Each entry shows its delegate count.
class _ChainFilterMenu extends StatelessWidget {
  const _ChainFilterMenu({
    required this.selectedOrgUID,
    required this.orgsMap,
    required this.allDelegates,
    required this.onSelected,
  });

  final String? selectedOrgUID;
  final Map<String, String> orgsMap;
  final List<Delegate> allDelegates;
  final ValueChanged<String?> onSelected;

  // TAS-881: compare chains by identity (chainCompareKey), not by the
  // display text, which follows the app language. TAS-922: [groupIds] are
  // all the org docs of that chain.
  int _countFor(String chainKey, Set<String> groupIds) {
    return allDelegates
        .where(
          (d) =>
              groupIds.contains(d.organizationUID) ||
              (chainKey.isNotEmpty &&
                  (chainCompareKey(d.organizationName) == chainKey ||
                      d.allOrganizationNames.any(
                        (o) => chainCompareKey(o) == chainKey,
                      ))),
        )
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // TAS-922: one entry per chain. Two org docs of one chain (e.g.
    // «فتح الله (تجريبي)» and «فتح الله ماركت (تجريبي)») showed as two
    // identical entries with the same count, although the count and the
    // filter already treat them as one chain. The first doc is the value.
    final firstIdOfChain = <String, String>{};
    final idsOfChain = <String, Set<String>>{};
    for (final entry in orgsMap.entries) {
      final group = _chainGroupOf(entry.key, entry.value);
      firstIdOfChain.putIfAbsent(group, () => entry.key);
      idsOfChain.putIfAbsent(group, () => <String>{}).add(entry.key);
    }
    var selection = selectedOrgUID ?? _kAllChains;
    final selectedRaw = orgsMap[selection];
    if (selectedRaw != null) {
      selection =
          firstIdOfChain[_chainGroupOf(selection, selectedRaw)] ?? selection;
    }
    final entries = [
      DropdownMenuEntry(
        value: _kAllChains,
        label: l10n.supDelAllChainsCount(allDelegates.length),
      ),
      for (final MapEntry(key: group, value: id) in firstIdOfChain.entries)
        DropdownMenuEntry(
          value: id,
          label:
              '${localizeChainName(orgsMap[id]!, l10n)} '
              '(${_countFor(chainCompareKey(orgsMap[id]!), idsOfChain[group]!)})',
        ),
    ];
    final selectedLabel = entries
        .firstWhere((e) => e.value == selection, orElse: () => entries.first)
        .label;
    return DropdownMenu<String>(
      // A new key when the counts or the choice change, so the text in the
      // field follows a refresh (DropdownMenu keeps its own text).
      key: ValueKey(
        'admin_delegates_chain_menu_${selection}_${selectedLabel}_${orgsMap.length}',
      ),
      initialSelection: selection,
      expandedInsets: EdgeInsets.zero,
      enableFilter: firstIdOfChain.length > 6,
      requestFocusOnTap: firstIdOfChain.length > 6,
      leadingIcon: const Icon(Icons.storefront_rounded),
      label: Text(l10n.attChainLabel),
      dropdownMenuEntries: entries,
      onSelected: (v) {
        if (v == null || v == selection) return;
        onSelected(v == _kAllChains ? null : v);
      },
    );
  }
}

/// Status filter (C-12 `FilterChip`, TAS-640): one status at a time, each
/// chip with its count. Tapping the selected chip again shows every status.
class _StatusFilterChips extends StatelessWidget {
  const _StatusFilterChips({
    required this.selected,
    required this.allDelegates,
    required this.labelOf,
    required this.onSelected,
  });

  final DelegateStatus? selected;
  final List<Delegate> allDelegates;
  final String Function(DelegateStatus) labelOf;
  final ValueChanged<DelegateStatus?> onSelected;

  @override
  Widget build(BuildContext context) {
    // One scrolling row, so the header above the list does not grow with
    // large text or in landscape (TAS-640 self review).
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: TashilSpacing.sm,
        children: [
          for (final status in DelegateStatus.values)
            FilterChip(
              key: ValueKey('admin_delegates_status_chip_${status.name}'),
              label: Text(
                '${labelOf(status)} (${allDelegates.where((d) => d.status == status).length})',
              ),
              selected: selected == status,
              onSelected: (on) => onSelected(on ? status : null),
            ),
        ],
      ),
    );
  }
}

/// Empty list (P-06 `EmptyState`, TAS-640): no delegates at all, or none
/// matching the search and filters.
class _NoResultsView extends StatelessWidget {
  final bool isSearching;
  final bool allEmpty;

  const _NoResultsView({required this.isSearching, required this.allEmpty});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // EmptyState sizes to its content; Center keeps it in the middle of the
    // half-screen box the list gives it.
    return Center(
      child: EmptyState(
        icon: allEmpty
            ? Icons.people_outline_rounded
            : Icons.search_off_rounded,
        title: allEmpty ? l10n.noDelegatesFound : l10n.noDelegateSearchResults,
      ),
    );
  }
}

/// The actions in a delegate card's ⋮ menu (TAS-601).
enum DelegateCardAction { edit, penalty, hold, forceLogout, deleteRequest }

/// Which ⋮ actions [viewer] gets on [delegate], in menu order. Same
/// conditions the card's pills used before TAS-601; pure so it is tested
/// per role. [showHold] is the card's hold rule (`delegateHoldShowsReactivate`).
List<DelegateCardAction> delegateCardActions({
  required Delegate? viewer,
  required Delegate delegate,
  required bool showHold,
}) {
  final isSuperAdmin = viewer?.role == UserRole.superAdmin;
  // TAS-434: the role decides; a delegate account is never a supervisor,
  // whatever its position.
  final isSupervisor =
      viewer?.role == UserRole.admin ||
      (viewer?.role != UserRole.delegate &&
          viewer?.position == DelegatePosition.supervisor);
  // TAS-802 (user decision 2026-12-09): every delegate of the company, the
  // Fathalla chain's and those linked to it included. Still only a request;
  // the approvers delete.
  final canRequestDelete = isSupervisor;
  final canEditProfile =
      viewer != null &&
      canShowEditDelegateProfile(
        role: viewer.role,
        callerCompanyUID: viewer.companyUID,
        targetCompanyUID: delegate.companyUID,
        targetEditableStatus: isEditableDelegateProfileStatus(delegate.status),
      );
  // TAS-320 / TAS-424: the company supervisor adds a penalty on a delegate
  // of its company.
  final canAddPenalty = SupervisorPenaltySheet.canAdd(
    viewer: viewer,
    target: delegate,
  );
  return [
    if (canEditProfile) DelegateCardAction.edit,
    if (canAddPenalty) DelegateCardAction.penalty,
    if (showHold) DelegateCardAction.hold,
    if (isSuperAdmin) DelegateCardAction.forceLogout,
    if (canRequestDelete) DelegateCardAction.deleteRequest,
  ];
}

/// One item of a delegate card's ⋮ menu.
@immutable
class DelegateMenuEntry {
  const DelegateMenuEntry({
    required this.key,
    required this.icon,
    required this.label,
    required this.supportingText,
    required this.onSelected,
  });

  final Key key;
  final IconData icon;
  final String label;

  /// What happens, under the label (e.g. the penalty is deducted).
  final String supportingText;
  final VoidCallback onSelected;
}

/// The ⋮ button on a delegate card (TAS-601). A [PopupMenuButton]: its menu
/// is a route of its own, so the items reach the platform accessibility tree
/// (TalkBack, Maestro). A MenuAnchor menu did not on Android (TAS-601
/// review). The Maestro id sits on the button through
/// [tashilMaestroDevSemantics] (a container node, dev builds only).
class DelegateActionsMenuButton extends StatelessWidget {
  const DelegateActionsMenuButton({super.key, required this.entries});

  static const String semanticsId = 'delegate_actions_menu';

  final List<DelegateMenuEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tooltip = AppLocalizations.of(context)!.supDelActionsTooltip;
    return tashilMaestroDevSemantics(
      identifier: semanticsId,
      label: tooltip,
      button: true,
      child: PopupMenuButton<int>(
        key: const Key('delegate_actions_menu'),
        tooltip: tooltip,
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (i) => entries[i].onSelected(),
        itemBuilder: (context) => [
          for (final (i, e) in entries.indexed)
            PopupMenuItem<int>(
              key: e.key,
              value: i,
              child: Row(
                children: [
                  Icon(e.icon, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: TashilSpacing.md),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(e.label, style: theme.textTheme.labelLarge),
                        Text(
                          e.supportingText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Colours for a chain (organisation) label. TAS-601: chains are read-only
/// values, so every chain uses the same neutral roles from the scheme (no
/// hand-picked colour per chain, TAS-384 / F-01). Kept as a function so the
/// existing call sites (here and the attendance sheet on the home) follow.
(Color bg, Color fg, Color border) getOrgBadgeColors(
  BuildContext context,
  String orgName,
) {
  final cs = Theme.of(context).colorScheme;
  return (cs.surfaceContainerHigh, cs.onSurfaceVariant, cs.outlineVariant);
}

/// A compact, high-density delegate row tile that minimizes vertical space.
/// Replaces large buttons with compact icon buttons and text badges with status dots.
class _CompactDelegateTile extends StatelessWidget {
  final Delegate delegate;
  final Delegate? adminDelegate;
  final VoidCallback? onRefresh;

  const _CompactDelegateTile({
    required this.delegate,
    this.adminDelegate,
    this.onRefresh,
  });

  bool get _canSetHold =>
      adminDelegate != null &&
      canSetDelegateHold(
        role: adminDelegate!.role,
        callerOrganizationUID: adminDelegate!.organizationUID,
        callerCompanyUID: adminDelegate!.companyUID,
        targetOrganizationUID: delegate.organizationUID,
        targetCompanyUID: delegate.companyUID,
      );

  bool get _showHoldControl => delegateHoldShowsReactivate(
    canSetHold: _canSetHold,
    delegateSuspended: _isVisiblySuspended,
    viewerRole: adminDelegate?.role,
    statusReason: delegate.statusReason,
  );

  bool get _isVisiblySuspended => delegate.status == DelegateStatus.suspended;

  Future<void> _confirmSetHold(
    BuildContext context, {
    required bool suspend,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text(
            suspend ? l10n.supDelSuspendTitle : l10n.supDelReactivateTitle,
          ),
          content: Text(
            suspend
                ? l10n.supDelSuspendBody(delegate.fullName)
                : l10n.supDelReactivateBody(delegate.fullName),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: suspend
                    ? colorScheme.error
                    : colorScheme.primary,
                foregroundColor: suspend
                    ? colorScheme.onError
                    : colorScheme.onPrimary,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                suspend
                    ? l10n.supDelConfirmSuspend
                    : l10n.supDelConfirmReactivate,
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;
    final op = delegateHoldOpFor(
      callerRole: adminDelegate?.role,
      suspend: suspend,
    );
    if (op == null) {
      AppSnackBar.showError(context, l10n.supDelHoldNotAllowed);
      return;
    }
    final payload = buildDelegateHoldPayload(
      callerRole: adminDelegate?.role,
      callerOrganizationUID: adminDelegate?.organizationUID ?? '',
      callerCompanyUID: adminDelegate?.companyUID ?? '',
      uid: delegate.uid,
      organizationUID: delegate.organizationUID,
      companyUID: delegate.companyUID,
      op: op,
    );
    if (payload == null) {
      AppSnackBar.showError(context, l10n.supDelOutOfScope);
      return;
    }
    try {
      final result = await DelegateHoldRemote().setDelegateHold(
        uid: payload['uid'] as String,
        organizationUID: payload['orgId'] as String,
        companyUID: payload['companyId'] as String,
        op: payload['op'] as String,
        hold: payload['hold'] as String,
      );
      if (!context.mounted) return;
      final reason = result['reason']?.toString();
      final derived = result['derivedStatus']?.toString();
      if (reason == 'hold_not_present') {
        AppSnackBar.showSuccess(
          context,
          derived == 'suspended'
              ? l10n.supDelHoldMissingStillSuspended
              : l10n.supDelHoldMissing,
        );
      } else if (suspend) {
        AppSnackBar.showSuccess(context, l10n.supDelSuspendedDone);
      } else if (derived == 'suspended') {
        AppSnackBar.showSuccess(
          context,
          l10n.supDelAdminHoldLiftedStillSuspended,
        );
      } else {
        AppSnackBar.showSuccess(context, l10n.supDelReactivatedDone);
      }
      onRefresh?.call();
    } on DelegateHoldException catch (e) {
      if (context.mounted) {
        AppSnackBar.showError(context, delegateHoldFailureText(l10n, e.reason));
      }
    }
  }

  Future<void> _confirmForceLogout(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.logout_rounded, color: colorScheme.error),
              const SizedBox(width: 8),
              Text(l10n.supDelForceLogoutTitle),
            ],
          ),
          content: Text(
            l10n.supDelForceLogoutBody(delegate.fullName),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(l10n.supDelForceLogoutConfirm),
            ),
          ],
        );
      },
    );

    if (confirmed == true && context.mounted) {
      // TAS-807: the server signs the person out of every chain.
      final ForceLogoutPersonResult result;
      try {
        result = await SessionManagementService.forceLogoutDelegatePerson(
          delegateUid: delegate.uid,
          organizationUID: delegate.organizationUID,
          companyUID: delegate.companyUID,
          reason: 'إعادة التحقق من الشركة عبر الإدارة',
        );
      } catch (e) {
        // TAS-871: say why it failed.
        if (context.mounted) {
          showTashilSnackBar(
            context,
            forceLogoutFailureText(l10n, forceLogoutFailureOf(e)),
          );
        }
        return;
      }

      if (context.mounted) {
        showTashilSnackBar(
          context,
          result.singleCopyOnly
              ? l10n.supDelForceLogoutSingleCopy(delegate.fullName)
              : l10n.supDelForceLogoutDone(delegate.fullName),
        );
        // TAS-894: no reload here. The card shows neither requireReLogin
        // nor forceLogoutAt, so a reload of every chain changed nothing.
      }
    }
  }

  Widget _buildOrgBadge(
    BuildContext context,
    String orgName, {
    double? maxWidth,
  }) {
    // TAS-881: [orgName] is raw; localize it in the app language.
    final displayOrg = localizeChainName(orgName, AppLocalizations.of(context));
    if (displayOrg.isEmpty) return const SizedBox.shrink();
    // TAS-601: a read-only chain is an icon + text label, not a chip.
    final cs = Theme.of(context).colorScheme;
    Widget badge = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.storefront_rounded, size: 14, color: cs.onSurfaceVariant),
        const SizedBox(width: TashilSpacing.xs),
        Flexible(
          child: Text(
            displayOrg,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    if (maxWidth != null) {
      badge = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: badge,
      );
    }
    return badge;
  }

  Widget _buildMoreBadge(BuildContext context, int count, VoidCallback onTap) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: isDark
              ? theme.colorScheme.secondaryContainer.withValues(alpha: 0.5)
              : theme.colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: theme.colorScheme.secondary.withValues(alpha: 0.35),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '+$count',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 13,
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ],
        ),
      ),
    );
  }

  void _showAllOrgsSheet(BuildContext context, List<String> allOrgs) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            // TAS-625: the drag handle comes from the sheet theme.
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Title row
                Row(
                  children: [
                    AppAvatar(
                      imageUrl: delegate.personalPhotoUrl,
                      fallbackText: delegate.firstName,
                      radius: 20,
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            delegate.fullName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            AppLocalizations.of(
                              context,
                            )!.supDelLinkedChainsCount(allOrgs.length),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 12),

                // List of organizations
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: allOrgs.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final name = localizeChainName(
                          entry.value,
                          AppLocalizations.of(context),
                        );
                        final isPrimary =
                            (idx == 0 &&
                            chainCompareKey(delegate.organizationName) ==
                                chainCompareKey(entry.value));
                        final (bg, fg, border) = getOrgBadgeColors(
                          context,
                          name,
                        );

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: bg.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: border, width: 1),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: bg,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: border),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${idx + 1}',
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: fg,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  name,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              if (isPrimary) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    AppLocalizations.of(
                                      context,
                                    )!.supDelPrimaryChip,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: colorScheme.onPrimaryContainer,
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMarketsRow(BuildContext context) {
    final rawList = delegate.allOrganizationNames.isNotEmpty
        ? delegate.allOrganizationNames
        : (delegate.organizationName.isNotEmpty
              ? [delegate.organizationName]
              : <String>[]);
    // TAS-881: dedupe by chain identity («كارفور» and «Carrefour» are one
    // chain), keep the raw name, localize when drawn.
    final seen = <String>{};
    final allOrgs = <String>[];
    for (final raw in rawList) {
      final key = chainCompareKey(raw);
      if (key.isEmpty || !seen.add(key)) continue;
      allOrgs.add(raw.trim());
    }

    if (allOrgs.isEmpty) {
      return const SizedBox.shrink();
    }

    if (allOrgs.length == 1) {
      // widthFactor 1: inside SummaryCard's labels Wrap a full-width Align
      // would push the chain to its own line (TAS-640).
      return Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        child: _buildOrgBadge(context, allOrgs.first, maxWidth: 170),
      );
    }

    final int visibleCount = allOrgs.length > 2 ? 1 : 2;
    final int remainingCount = allOrgs.length - visibleCount;

    return InkWell(
      onTap: () => _showAllOrgsSheet(context, allOrgs),
      borderRadius: BorderRadius.circular(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < visibleCount; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Flexible(
              child: _buildOrgBadge(
                context,
                allOrgs[i],
                maxWidth: visibleCount == 1 ? 120 : 90,
              ),
            ),
          ],
          if (remainingCount > 0) ...[
            const SizedBox(width: 4),
            _buildMoreBadge(
              context,
              remainingCount,
              () => _showAllOrgsSheet(context, allOrgs),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    ThemeData theme,
    AppLocalizations l10n,
  ) {
    // TAS-254: no per-delegate chain link. Chains are added to the company
    // («إضافة سلاسل للشركة») and every delegate is linked automatically.
    final actions = delegateCardActions(
      viewer: adminDelegate,
      delegate: delegate,
      showHold: _showHoldControl,
    );
    if (actions.isEmpty) return const SizedBox.shrink();

    DelegateMenuEntry option(DelegateCardAction action) {
      switch (action) {
        case DelegateCardAction.edit:
          return DelegateMenuEntry(
            key: const Key('delegate_action_edit'),
            icon: Icons.edit_rounded,
            label: l10n.supDelMenuEdit,
            supportingText: l10n.supDelMenuEditHint,
            onSelected: () async {
              // TAS-1191: a delegate with papers at the base chain is edited there.
              final result = await openDelegateRequest(
                context,
                supervisor: adminDelegate!,
                delegateUid: delegate.uid,
                action: FathallaAction.update,
                general: () => Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => EditDelegateProfileScreen(
                      supervisor: adminDelegate!,
                      delegate: delegate,
                    ),
                  ),
                ),
              );
              if (result) onRefresh?.call();
            },
          );
        case DelegateCardAction.penalty:
          return DelegateMenuEntry(
            key: const Key('delegate_action_penalty'),
            icon: Icons.gavel_rounded,
            label: l10n.supDelMenuPenalty,
            supportingText: l10n.supDelMenuPenaltyHint,
            onSelected: () async {
              final result = await SupervisorPenaltySheet.show(
                context,
                delegate: delegate,
                supervisor: adminDelegate!,
              );
              if (result == true) onRefresh?.call();
            },
          );
        case DelegateCardAction.hold:
          return DelegateMenuEntry(
            key: const Key('delegate_action_hold'),
            icon: _isVisiblySuspended
                ? Icons.play_circle_outline_rounded
                : Icons.pause_circle_outline_rounded,
            label: _isVisiblySuspended
                ? l10n.supDelMenuReactivate
                : l10n.supDelMenuSuspend,
            supportingText: _isVisiblySuspended
                ? l10n.supDelMenuReactivateHint
                : l10n.supDelMenuSuspendHint,
            onSelected: () =>
                _confirmSetHold(context, suspend: !_isVisiblySuspended),
          );
        case DelegateCardAction.forceLogout:
          return DelegateMenuEntry(
            key: const Key('delegate_action_force_logout'),
            icon: Icons.logout_rounded,
            label: l10n.supDelMenuForceLogout,
            supportingText: l10n.supDelMenuForceLogoutHint,
            onSelected: () => _confirmForceLogout(context),
          );
        case DelegateCardAction.deleteRequest:
          return DelegateMenuEntry(
            key: const Key('delegate_action_delete_request'),
            icon: Icons.person_remove_rounded,
            label: l10n.supDelMenuDeleteRequest,
            supportingText: l10n.supDelMenuDeleteRequestHint,
            onSelected: () async {
              final result = await openDelegateRequest(
                context,
                supervisor: adminDelegate!,
                delegateUid: delegate.uid,
                action: FathallaAction.delete,
                general: () => DeleteDelegateRequestSheet.show(
                  context,
                  delegate: delegate,
                  supervisor: adminDelegate!,
                ),
              );
              if (result) onRefresh?.call();
            },
          );
      }
    }

    return DelegateActionsMenuButton(
      entries: [for (final a in actions) option(a)],
    );
  }

  Color _getStatusColor(BuildContext context, DelegateStatus status) {
    final colorScheme = Theme.of(context).colorScheme;
    switch (status) {
      case DelegateStatus.active:
      case DelegateStatus.approved:
        return colorScheme.primary;
      case DelegateStatus.suspended:
      case DelegateStatus.rejected:
        return colorScheme.error;
      case DelegateStatus.pending:
        return colorScheme.secondary;
    }
  }

  IconData _getStatusIcon(DelegateStatus status) {
    switch (status) {
      case DelegateStatus.active:
      case DelegateStatus.approved:
        return Icons.check_circle_rounded;
      case DelegateStatus.suspended:
      case DelegateStatus.rejected:
        return Icons.cancel_rounded;
      case DelegateStatus.pending:
        return Icons.schedule_rounded;
    }
  }

  String _getStatusText(BuildContext context, DelegateStatus status) {
    final l10n = AppLocalizations.of(context)!;
    switch (status) {
      case DelegateStatus.active:
        return l10n.active;
      case DelegateStatus.approved:
        return l10n.approvedStatus;
      case DelegateStatus.suspended:
        return l10n.suspended;
      case DelegateStatus.rejected:
        return l10n.rejectedStatus;
      case DelegateStatus.pending:
        return l10n.pendingStatus;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final statusColor = _getStatusColor(context, delegate.status);
    final photoUrl = delegate.personalPhotoUrl;

    final selection = AdminDelegateSelectionScope.maybeOf(context);
    final isSelected =
        selection != null && selection.selectedUid == delegate.uid;
    Future<void> open() async {
      // Desktop list-detail: select instead of pushing the full page.
      if (selection != null) {
        selection.onSelect(delegate);
        return;
      }
      final result = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => BlocProvider(
            create: (_) => sl<ProfileBloc>(),
            child: ProfileScreen(delegate: delegate, showBackButton: true),
          ),
        ),
      );
      if (result == true) {
        onRefresh?.call();
      }
    }

    // TAS-640: the kit's SummaryCard (P-07) instead of a hand-made
    // Container with alpha colours; the selected card uses the card's own
    // `selected` state (secondaryContainer).
    return SummaryCard(
      key: ValueKey('admin_delegate_card_${delegate.uid}'),
      icon: Icons.person_rounded,
      title: delegate.fullName,
      selected: isSelected,
      margin: EdgeInsets.zero,
      onTap: open,
      // ── Avatar with status dot ──
      leading: AppAvatar(
        imageUrl: photoUrl,
        fallbackText: delegate.firstName,
        radius: 20,
        // TAS-384: icon circles on a card are primary / onPrimary.
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
        badge: Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: statusColor,
            shape: BoxShape.circle,
            // Ring in the card's own fill, so no halo shows around the dot.
            border: Border.all(
              color: isSelected
                  ? theme.colorScheme.secondaryContainer
                  : theme.colorScheme.surfaceContainerHighest,
              width: 2,
            ),
          ),
        ),
      ),
      // Status icon (a second cue besides the dot colour) and the chains row.
      labels: [
        Tooltip(
          message: _getStatusText(context, delegate.status),
          child: Icon(
            _getStatusIcon(delegate.status),
            size: 16,
            color: statusColor,
          ),
        ),
        _buildMarketsRow(context),
      ],
      action: _buildActionButtons(context, theme, l10n),
    );
  }
}

/// Optional selection hook for a list-detail layout (used by the web-only
/// desktop shell). When absent (mobile), tapping a delegate pushes the full
/// profile page exactly as before.
class AdminDelegateSelectionScope extends InheritedWidget {
  final String? selectedUid;
  final ValueChanged<Delegate> onSelect;

  const AdminDelegateSelectionScope({
    super.key,
    required this.selectedUid,
    required this.onSelect,
    required super.child,
  });

  static AdminDelegateSelectionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AdminDelegateSelectionScope>();

  @override
  bool updateShouldNotify(AdminDelegateSelectionScope oldWidget) =>
      oldWidget.selectedUid != selectedUid || oldWidget.onSelect != onSelect;
}

/// Public detail view for one delegate: the same profile page the mobile
/// list pushes, embedded (no back button).
class AdminDelegateDetailView extends StatelessWidget {
  final Delegate delegate;

  const AdminDelegateDetailView({super.key, required this.delegate});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      key: ValueKey(delegate.uid),
      create: (_) => sl<ProfileBloc>(),
      child: ProfileScreen(delegate: delegate, showBackButton: false),
    );
  }
}
