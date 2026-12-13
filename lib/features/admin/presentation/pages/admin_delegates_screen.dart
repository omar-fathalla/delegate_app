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
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/pull_to_refresh.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/tokens.dart';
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

/// The list load for a company admin / supervisor (every chain of their
/// company) or a chain admin (their chain). TAS-642: the caller's chain copy
/// of a delegate wins, so the card shows and acts on that copy.
@visibleForTesting
LoadCompanyDelegates loadCompanyDelegatesFor(Delegate admin) =>
    LoadCompanyDelegates(
      organizationUID: admin.companyUID.isNotEmpty ? '' : admin.organizationUID,
      companyUID: admin.companyUID,
      preferOrganizationUID: admin.organizationUID,
    );

class AdminDelegatesScreen extends StatelessWidget {
  final Delegate adminDelegate;

  const AdminDelegatesScreen({super.key, required this.adminDelegate});

  @override
  Widget build(BuildContext context) {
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

  @override
  void initState() {
    super.initState();
    _loadOrganizations();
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
          (selectedOrgKey != null &&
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
        if (state is AdminDelegatesLoading) {
          // TAS-601: skeleton cards while the list loads (P-08).
          return ListView(
            padding: const EdgeInsets.all(TashilSpacing.lg),
            physics: const NeverScrollableScrollPhysics(),
            children: const [
              SummaryCardSkeleton(),
              SummaryCardSkeleton(),
              SummaryCardSkeleton(),
              SummaryCardSkeleton(),
            ],
          );
        } else if (state is AdminDelegatesError) {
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
        } else if (state is AdminDelegatesLoaded) {
          final allDelegates = state.delegates;
          final fetchWarning = state.warning;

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
          final Widget fab = FloatingActionButton.extended(
            onPressed: () async {
              final result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) =>
                      AddDelegateFormScreen(supervisor: widget.adminDelegate),
                ),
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
                        controller: _searchController,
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

                      // ── Dropdown Menus: Organization & Request Status ──
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          // 1. Organization Drop Menu
                          Expanded(
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _selectedOrgUID != null
                                      ? theme.colorScheme.primary.withValues(
                                          alpha: 0.7,
                                        )
                                      : theme.colorScheme.outlineVariant
                                            .withValues(alpha: 0.6),
                                  width: _selectedOrgUID != null ? 1.4 : 1.0,
                                ),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String?>(
                                  value: _selectedOrgUID,
                                  isExpanded: true,
                                  icon: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                    color: _selectedOrgUID != null
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  hint: Row(
                                    children: [
                                      Icon(
                                        Icons.storefront_rounded,
                                        size: 16,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          l10n.allChains,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodyMedium,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  items: [
                                    DropdownMenuItem<String?>(
                                      value: null,
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.storefront_rounded,
                                            size: 16,
                                            color: _selectedOrgUID == null
                                                ? theme.colorScheme.primary
                                                : theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              // TAS-816: the selected value got 1.8px less than it needed.
                                              l10n.supDelAllChainsCount(
                                                allDelegates.length,
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    fontWeight:
                                                        _selectedOrgUID == null
                                                        ? FontWeight.bold
                                                        : FontWeight.normal,
                                                  ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ...orgsMap.entries.map((entry) {
                                      final isSelected =
                                          _selectedOrgUID == entry.key;
                                      final displayName = localizeChainName(
                                        entry.value,
                                        l10n,
                                      );
                                      final entryKey = chainCompareKey(
                                        entry.value,
                                      );
                                      final (_, badgeFg, _) = getOrgBadgeColors(
                                        context,
                                        displayName,
                                      );
                                      final count = allDelegates
                                          .where(
                                            (d) =>
                                                d.organizationUID ==
                                                    entry.key ||
                                                chainCompareKey(
                                                      d.organizationName,
                                                    ) ==
                                                    entryKey ||
                                                d.allOrganizationNames.any(
                                                  (o) =>
                                                      chainCompareKey(o) ==
                                                      entryKey,
                                                ),
                                          )
                                          .length;
                                      return DropdownMenuItem<String?>(
                                        value: entry.key,
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 9,
                                              height: 9,
                                              decoration: BoxDecoration(
                                                color: badgeFg,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                '$displayName ($count)',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight: isSelected
                                                          ? FontWeight.bold
                                                          : FontWeight.normal,
                                                      color: isSelected
                                                          ? theme
                                                                .colorScheme
                                                                .primary
                                                          : null,
                                                    ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  ],
                                  onChanged: (val) {
                                    setState(() => _selectedOrgUID = val);
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // 2. Request / Status Drop Menu
                          Expanded(
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _selectedStatus != null
                                      ? theme.colorScheme.primary.withValues(
                                          alpha: 0.7,
                                        )
                                      : theme.colorScheme.outlineVariant
                                            .withValues(alpha: 0.6),
                                  width: _selectedStatus != null ? 1.4 : 1.0,
                                ),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<DelegateStatus?>(
                                  value: _selectedStatus,
                                  isExpanded: true,
                                  icon: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                    color: _selectedStatus != null
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  hint: Row(
                                    children: [
                                      Icon(
                                        Icons.filter_list_rounded,
                                        size: 16,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          l10n.supDelAllStatusesHint,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodyMedium,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  items: [
                                    DropdownMenuItem<DelegateStatus?>(
                                      value: null,
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.rule_rounded,
                                            size: 16,
                                            color: _selectedStatus == null
                                                ? theme.colorScheme.primary
                                                : theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              // TAS-816: the selected value got 1.8px less than it needed.
                                              l10n.supDelAllStatusesCount(
                                                allDelegates.length,
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    fontWeight:
                                                        _selectedStatus == null
                                                        ? FontWeight.bold
                                                        : FontWeight.normal,
                                                  ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ...DelegateStatus.values.map((status) {
                                      final isSelected =
                                          _selectedStatus == status;
                                      final statusColor = _getStatusColor(
                                        context,
                                        status,
                                      );
                                      final count = allDelegates
                                          .where((d) => d.status == status)
                                          .length;
                                      return DropdownMenuItem<DelegateStatus?>(
                                        value: status,
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 9,
                                              height: 9,
                                              decoration: BoxDecoration(
                                                color: statusColor,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                '${_getStatusLabel(context, status)} ($count)',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight: isSelected
                                                          ? FontWeight.bold
                                                          : FontWeight.normal,
                                                      color: isSelected
                                                          ? theme
                                                                .colorScheme
                                                                .primary
                                                          : null,
                                                    ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  ],
                                  onChanged: (val) {
                                    setState(() => _selectedStatus = val);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      // ── Approvals & Requests Quick Banner ──
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () {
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
                  child: PullToRefresh(
                    onRefresh: () async {
                      AdminDelegatesBloc.clearCache();
                      context.read<AdminDelegatesBloc>().add(
                        loadCompanyDelegatesFor(widget.adminDelegate),
                      );
                      await _loadOrganizations();
                    },
                    child: filteredDelegates.isEmpty
                        ? SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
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
                            physics: const AlwaysScrollableScrollPhysics(),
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
          return ShellFab(
            fab: shellHosted ? fab : null,
            child: scaffold,
          );
        }
        return const SizedBox();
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
}

class _NoResultsView extends StatelessWidget {
  final bool isSearching;
  final bool allEmpty;

  const _NoResultsView({required this.isSearching, required this.allEmpty});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            allEmpty ? Icons.people_outline_rounded : Icons.search_off_rounded,
            size: 64,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 16),
          Text(
            allEmpty ? l10n.noDelegatesFound : l10n.noDelegateSearchResults,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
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
        onRefresh?.call();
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Handle bar
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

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
      return Align(
        alignment: AlignmentDirectional.centerStart,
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
              final result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => EditDelegateProfileScreen(
                    supervisor: adminDelegate!,
                    delegate: delegate,
                  ),
                ),
              );
              if (result == true) onRefresh?.call();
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
              final result = await DeleteDelegateRequestSheet.show(
                context,
                delegate: delegate,
                supervisor: adminDelegate!,
              );
              if (result == true) onRefresh?.call();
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
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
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
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.secondaryContainer
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.35,
                ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── Avatar with Status Dot ──
            AppAvatar(
              imageUrl: photoUrl,
              fallbackText: delegate.firstName,
              radius: 20,
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.onPrimaryContainer,
              badge: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // ── Delegate Info ──
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          delegate.fullName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: _getStatusText(context, delegate.status),
                        child: Icon(
                          _getStatusIcon(delegate.status),
                          size: 14,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  _buildMarketsRow(context),
                ],
              ),
            ),

            const SizedBox(width: 8),

            // ── Action Icons (2x2 Grid) ──
            _buildActionButtons(context, theme, l10n),
          ],
        ),
      ),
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
