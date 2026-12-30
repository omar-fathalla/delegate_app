import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:collection/collection.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_branches_dialog.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/pull_to_refresh.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/widgets/storage_resolved_image.dart';
import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:delegate_app/features/penalties/domain/policies/penalty_catalog_policy.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide Bidi;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_evidence_viewer.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_response_panel.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_creator_helper.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_list_scope.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_money.dart';
import 'package:delegate_app/features/hr/data/company_currency_cache.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_create_penalty_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_catalog_page.dart';

class CompanyPenaltiesSettingsPage extends StatefulWidget {
  final Delegate delegate;

  /// إظهار AppBar المخصص للصفحة (false عند الاستخدام داخل AdminMainScreen)
  final bool showAppBar;

  /// Inside the branch marketing desktop shell (TAS-1162): filters and
  /// actions on a toolbar, no FAB, and the penalties beside each other.
  final bool desktop;

  const CompanyPenaltiesSettingsPage({
    super.key,
    required this.delegate,
    this.showAppBar = false,
    this.desktop = false,
  });

  @override
  State<CompanyPenaltiesSettingsPage> createState() =>
      _CompanyPenaltiesSettingsPageState();
}

class _CompanyPenaltiesSettingsPageState
    extends State<CompanyPenaltiesSettingsPage> {
  String _selectedCompanyFilter = 'all';
  Set<String> _selectedBranchIds = {};
  Set<String> _pinnedBranchIds = {};
  List<Map<String, String>> _availableBranches = [];
  bool _isLoadingBranches = true;

  /// Desktop: companies opened or closed by hand (one company starts open).
  final Set<String> _toggledCompanies = {};

  /// TAS-755: each penalty's amount in its company's currency.
  final _currencies = CompanyCurrencyCache();

  @override
  void initState() {
    super.initState();
    _currencies.addListener(_onCurrencies);
    _currencies.ensure([widget.delegate.companyUID]);
    _loadData();
    _loadBranchesAndPinned();
  }

  void _onCurrencies() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _currencies.removeListener(_onCurrencies);
    _currencies.dispose();
    super.dispose();
  }

  /// Refresh button (TAS-959): reload the list and the branches, keep the
  /// branches the user picked if they still exist.
  void _refresh() {
    setState(() => _isLoadingBranches = true);
    _loadData();
    _loadBranchesAndPinned(keepSelection: true);
  }

  Future<void> _loadBranchesAndPinned({bool keepSelection = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keyMulti = 'pinned_penalty_branch_ids_${widget.delegate.uid}';
      final keySingle = 'pinned_penalty_branch_id_${widget.delegate.uid}';

      List<String>? savedList = prefs.getStringList(keyMulti);
      if (savedList == null || savedList.isEmpty) {
        final single = prefs.getString(keySingle);
        if (single != null && single.isNotEmpty && single != 'all') {
          savedList = [single];
        }
      }

      final snapshot = await FirebaseFirestore.instance
          .collection('branches')
          .get();
      if (!mounted) return;

      final list = snapshot.docs.map((doc) {
        final data = doc.data();
        final name =
            (data['branchName'] as String?) ??
            (data['name'] as String?) ??
            (data['title'] as String?) ??
            doc.id;
        return {'id': doc.id, 'name': name};
      }).toList();
      list.sort((a, b) => (a['name'] ?? '').compareTo(b['name'] ?? ''));

      final pinnedSet = <String>{};
      if (savedList != null) {
        for (final id in savedList) {
          if (list.any((b) => b['id'] == id)) {
            pinnedSet.add(id);
          }
        }
      }

      setState(() {
        _availableBranches = list;
        _pinnedBranchIds = pinnedSet;
        final kept = keepSelection
            ? _selectedBranchIds
                  .where((id) => list.any((b) => b['id'] == id))
                  .toSet()
            : <String>{};
        if (kept.isNotEmpty) {
          _selectedBranchIds = kept;
        } else if (pinnedSet.isNotEmpty) {
          _selectedBranchIds = Set.from(pinnedSet);
        } else {
          _selectedBranchIds = {};
        }
        _isLoadingBranches = false;
      });
    } catch (e, st) {
      debugPrint('CompanyPenalties: _loadBranchesAndPinned failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _isLoadingBranches = false;
      });
    }
  }

  bool get _isCurrentSelectionPinned {
    if (_selectedBranchIds.isEmpty) return false;
    return _selectedBranchIds.length == _pinnedBranchIds.length &&
        _selectedBranchIds.containsAll(_pinnedBranchIds);
  }

  Future<void> _togglePinCurrentBranches() async {
    if (_selectedBranchIds.isEmpty) {
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.penSelectBranchesFirst,
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final keyMulti = 'pinned_penalty_branch_ids_${widget.delegate.uid}';
    final keySingle = 'pinned_penalty_branch_id_${widget.delegate.uid}';

    if (_isCurrentSelectionPinned) {
      // Unpin
      await prefs.remove(keyMulti);
      await prefs.remove(keySingle);
      if (!mounted) return;
      setState(() {
        _pinnedBranchIds.clear();
      });
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.penDefaultUnpinned,
      );
    } else {
      // Pin
      final listToSave = _selectedBranchIds.toList();
      await prefs.setStringList(keyMulti, listToSave);
      if (listToSave.isNotEmpty) {
        await prefs.setString(keySingle, listToSave.first);
      }
      if (!mounted) return;
      setState(() {
        _pinnedBranchIds = Set.from(_selectedBranchIds);
      });

      final count = _selectedBranchIds.length;
      final msg = count == 1
          ? AppLocalizations.of(context)!.penBranchPinned
          : AppLocalizations.of(context)!.penBranchesPinned(count);

      showTashilSnackBar(context, msg);
    }
  }

  void _openMultiBranchPickerSheet() {
    final tempSelection = Set<String>.from(_selectedBranchIds);
    final searchController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final theme = Theme.of(context);
            final colorScheme = theme.colorScheme;
            final query = searchController.text.trim().toLowerCase();

            final filteredBranches = _availableBranches.where((b) {
              if (query.isEmpty) return true;
              return (b['name'] ?? '').toLowerCase().contains(query);
            }).toList();

            final selectedCount = tempSelection.length;
            final isAllSelected =
                tempSelection.isEmpty ||
                (tempSelection.length == _availableBranches.length &&
                    _availableBranches.isNotEmpty);

            // TAS-625: colour, shape and drag handle come from the sheet theme.
            return Material(
              type: MaterialType.transparency,
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.78,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: TashilSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.hub_rounded,
                            color: colorScheme.primary,
                            size: 24,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.penSelectDisplayBranches,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  selectedCount == 0
                                      ? AppLocalizations.of(
                                          context,
                                        )!.penShowingAllBranches
                                      : AppLocalizations.of(
                                          context,
                                        )!.penBranchesSelected(selectedCount),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          if (selectedCount > 0)
                            TextButton.icon(
                              onPressed: () {
                                setSheetState(() {
                                  tempSelection.clear();
                                });
                              },
                              icon: const Icon(
                                Icons.clear_all_rounded,
                                size: 18,
                              ),
                              label: Text(
                                AppLocalizations.of(context)!.clearSelection,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        TashilSpacing.lg,
                        TashilSpacing.md,
                        TashilSpacing.lg,
                        TashilSpacing.sm,
                      ),
                      child: Column(
                        children: [
                          TextField(
                            controller: searchController,
                            onChanged: (_) => setSheetState(() {}),
                            style: Theme.of(context).textTheme.bodyMedium,
                            decoration: InputDecoration(
                              hintText: AppLocalizations.of(
                                context,
                              )!.searchBranchName,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                              ),
                              suffixIcon: searchController.text.isNotEmpty
                                  ? IconButton(
                                      key: const ValueKey(
                                        'branch_search_clear',
                                      ),
                                      tooltip: AppLocalizations.of(
                                        context,
                                      )!.clear,
                                      icon: const Icon(
                                        Icons.clear_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        searchController.clear();
                                        setSheetState(() {});
                                      },
                                    )
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: TashilSpacing.md,
                                vertical: TashilSpacing.sm,
                              ),
                              filled: true,
                              fillColor: colorScheme.surfaceContainerHighest,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  TashilRadius.medium,
                                ),
                                borderSide: BorderSide(
                                  color: colorScheme.outlineVariant,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: TashilSpacing.sm),
                          Row(
                            children: [
                              ActionChip(
                                avatar: Icon(
                                  isAllSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 16,
                                  color: isAllSelected
                                      ? colorScheme.primary
                                      : null,
                                ),
                                label: Text(
                                  AppLocalizations.of(context)!.allBranchesAll,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                backgroundColor: isAllSelected
                                    ? colorScheme.primaryContainer
                                    : colorScheme.surfaceContainerHigh,
                                onPressed: () {
                                  setSheetState(() {
                                    tempSelection.clear();
                                  });
                                },
                              ),
                              const SizedBox(width: TashilSpacing.sm),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.select_all_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  AppLocalizations.of(context)!.selectAll,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                onPressed: () {
                                  setSheetState(() {
                                    tempSelection.clear();
                                    for (final b in _availableBranches) {
                                      tempSelection.add(b['id']!);
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filteredBranches.isEmpty
                          ? Center(
                              child: Text(
                                AppLocalizations.of(
                                  context,
                                )!.noMatchingBranches,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filteredBranches.length,
                              itemBuilder: (context, index) {
                                final b = filteredBranches[index];
                                final branchId = b['id']!;
                                final branchName = b['name'] ?? '';
                                final isChecked = tempSelection.contains(
                                  branchId,
                                );
                                final isPinned = _pinnedBranchIds.contains(
                                  branchId,
                                );

                                return CheckboxListTile(
                                  value: isChecked,
                                  activeColor: colorScheme.primary,
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          branchName,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: isChecked
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                              ),
                                        ),
                                      ),
                                      if (isPinned)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme.primary,
                                            borderRadius: BorderRadius.circular(
                                              TashilRadius.small,
                                            ),
                                          ),
                                          child: Text(
                                            AppLocalizations.of(
                                              context,
                                            )!.inDefault,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color: colorScheme.primary,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    AppLocalizations.of(
                                      context,
                                    )!.codeLabel(branchId),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                  onChanged: (val) {
                                    setSheetState(() {
                                      if (val == true) {
                                        tempSelection.add(branchId);
                                      } else {
                                        tempSelection.remove(branchId);
                                      }
                                    });
                                  },
                                );
                              },
                            ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        TashilSpacing.lg,
                        TashilSpacing.md,
                        TashilSpacing.lg,
                        TashilSpacing.xl,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        border: Border(
                          top: BorderSide(color: colorScheme.outlineVariant),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: TashilSpacing.md,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    TashilRadius.extraLarge,
                                  ),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                setState(() {
                                  _selectedBranchIds = Set.from(tempSelection);
                                  _selectedCompanyFilter = 'all';
                                });
                              },
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: Text(
                                tempSelection.isEmpty
                                    ? AppLocalizations.of(
                                        context,
                                      )!.confirmShowAllBranches
                                    : AppLocalizations.of(
                                        context,
                                      )!.confirmFilterCount(
                                        tempSelection.length,
                                      ),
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
          },
        );
      },
    );
  }

  Future<void> _openCreate() async {
    final page = BlocProvider.value(
      value: context.read<PenaltyBloc>(),
      child: AdminCreatePenaltyPage(adminDelegate: widget.delegate),
    );
    final res = widget.desktop
        ? await showDesktopPageDialog<Object?>(
            context,
            page: page,
            barrierDismissible: false,
          )
        : await Navigator.of(
            context,
          ).push<Object?>(MaterialPageRoute(builder: (_) => page));
    if (res == true && mounted) {
      _loadData();
      _loadBranchesAndPinned();
    }
  }

  String _branchLabel(AppLocalizations l10n) {
    final count = _selectedBranchIds.length;
    if (count == 0) return l10n.allBranchesOverview;
    if (count > 1) return l10n.selectedGroupCount(count);
    final id = _selectedBranchIds.first;
    final match = _availableBranches.firstWhere(
      (b) => b['id'] == id,
      orElse: () => {'name': id},
    );
    return match['name'] ?? id;
  }

  Future<void> _pickBranchesDesktop() async {
    final picked = await showPenaltyBranchesDialog(
      context,
      branches: _availableBranches,
      selected: _selectedBranchIds,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedBranchIds = picked;
      _selectedCompanyFilter = 'all';
    });
  }

  /// One row: the branch filter with its pin at the start, the policy and
  /// the main action at the end.
  Widget _desktopToolbar(AppLocalizations l10n, {required bool canCreate}) {
    final pinned = _isCurrentSelectionPinned;
    return DesktopToolbar(
      leading: [
        FilterChip(
          key: const Key('penalties_branch_filter'),
          avatar: const Icon(Icons.storefront_rounded),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Text(
                  _branchLabel(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_drop_down_rounded),
            ],
          ),
          selected: _selectedBranchIds.isNotEmpty,
          showCheckmark: false,
          onSelected: _isLoadingBranches ? null : (_) => _pickBranchesDesktop(),
        ),
        IconButton(
          isSelected: pinned,
          tooltip: pinned ? l10n.unpinDefaultGroup : l10n.pinSelectedAsDefault,
          icon: const Icon(Icons.push_pin_outlined),
          selectedIcon: const Icon(Icons.push_pin_rounded),
          onPressed: _togglePinCurrentBranches,
        ),
        IconButton(
          tooltip: l10n.refreshFinesData,
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _refresh,
        ),
      ],
      actions: [
        if (canViewPenaltyCatalog(widget.delegate.role))
          OutlinedButton.icon(
            key: const Key('penalties_rules_link'),
            onPressed: () => showDesktopPageDialog<void>(
              context,
              page: PenaltyRulesCatalogPage(currentDelegate: widget.delegate),
            ),
            icon: const Icon(Icons.menu_book_rounded),
            label: Text(l10n.violationsPolicy),
          ),
        if (canCreate)
          FilledButton.icon(
            key: const Key('penalties_create'),
            onPressed: _openCreate,
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.recordViolation),
          ),
      ],
    );
  }

  /// The totals, then each company with its penalties under it.
  Widget _desktopList(
    AppLocalizations l10n, {
    required double margin,
    required int columns,
    required bool table,
    required int count,
    required String total,
    required String deducted,
    required bool hasDeducted,
    required PayrollCurrency currency,
    required List<MapEntry<String, List<PenaltyEntity>>> companies,
  }) {
    if (count == 0) {
      return Center(
        child: EmptyState(
          icon: Icons.verified_user_rounded,
          title: l10n.noViolationsThisCompany,
        ),
      );
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return CustomScrollView(
      key: const Key('penalties_desktop_list'),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          sliver: SliverToBoxAdapter(
            child: Card.filled(
              key: const Key('penalties_desktop_summary'),
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(TashilSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _selectedBranchIds.isEmpty
                          ? l10n.finesSummary
                          : l10n.finesSummaryOf(_branchLabel(l10n)),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: TashilSpacing.md),
                    PenaltySummaryStats(
                      stats: [
                        PenaltySummaryStat(
                          label: l10n.violationsCountLabel,
                          value: Bidi.ltr('$count'),
                          color: scheme.onSurface,
                        ),
                        PenaltySummaryStat(
                          label: l10n.totalFines,
                          value: total,
                          color: scheme.onSurface,
                        ),
                        PenaltySummaryStat(
                          label: l10n.deducted,
                          value: deducted,
                          // Zero is neutral (F-04).
                          color: hasDeducted
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        for (final MapEntry(key: name, value: penalties) in companies)
          ..._desktopCompany(
            l10n,
            name: name,
            penalties: penalties,
            open: (companies.length == 1) != _toggledCompanies.contains(name),
            margin: margin,
            columns: columns,
            table: table,
            currency: currency,
          ),
        const SliverPadding(
          padding: EdgeInsetsDirectional.only(bottom: TashilSpacing.xl),
        ),
      ],
    );
  }

  List<Widget> _desktopCompany(
    AppLocalizations l10n, {
    required String name,
    required List<PenaltyEntity> penalties,
    required bool open,
    required double margin,
    required int columns,
    required bool table,
    required PayrollCurrency currency,
  }) {
    void toggle() => setState(
      () => _toggledCompanies.contains(name)
          ? _toggledCompanies.remove(name)
          : _toggledCompanies.add(name),
    );
    String total(Iterable<PenaltyEntity> of) =>
        penaltyTotalLabel(of, _currencies.of, l10n, fallback: currency);
    final deducted = penalties.where((p) => p.status == PenaltyStatus.deducted);
    final rows = penalties.slices(columns).toList();
    final tableColumns = _penaltyColumns(
      l10n,
      decides: penalties.any((p) => _decisionFor(p, widget.delegate) != null),
    );
    final material = MaterialLocalizations.of(context);
    return [
      SliverPadding(
        padding: EdgeInsetsDirectional.fromSTEB(
          margin,
          TashilSpacing.lg,
          margin,
          TashilSpacing.sm,
        ),
        sliver: SliverToBoxAdapter(
          child: SummaryCard(
            key: ValueKey('penalties_company_$name'),
            icon: Icons.business_rounded,
            title: name,
            // Values, not states: plain text, no coloured pills (TAS-384).
            subtitle: [
              l10n.violationsWithCount(penalties.length),
              l10n.totalWithValue(
                total(
                  penalties.where((p) => p.status != PenaltyStatus.cancelled),
                ),
              ),
              if (deducted.isNotEmpty) l10n.deductedWithValue(total(deducted)),
            ].join(' · '),
            subtitleMaxLines: 2,
            margin: EdgeInsets.zero,
            onTap: toggle,
            action: IconButton(
              tooltip: open
                  ? material.expandedIconTapHint
                  : material.collapsedIconTapHint,
              onPressed: toggle,
              icon: Icon(
                open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              ),
            ),
          ),
        ),
      ),
      if (open && table)
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          sliver: SliverList.builder(
            itemCount: penalties.length + 1,
            itemBuilder: (context, i) => i == 0
                ? DesktopTableHeader(columns: tableColumns)
                : _PenaltyCard(
                    key: ValueKey(penalties[i - 1].penaltyId),
                    penalty: penalties[i - 1],
                    currentDelegate: widget.delegate,
                    currency: _currencies.of(penalties[i - 1].companyId),
                    tableColumns: tableColumns,
                    lastRow: i == penalties.length,
                  ),
          ),
        )
      else if (open)
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => desktopCardRow([
              for (final p in rows[i])
                _PenaltyCard(
                  key: ValueKey(p.penaltyId),
                  penalty: p,
                  currentDelegate: widget.delegate,
                  currency: _currencies.of(p.companyId),
                  outlined: false,
                ),
            ], columns: columns),
          ),
        ),
    ];
  }

  bool _isPenaltyForDelegate(PenaltyEntity p, Delegate delegate) {
    if (p.targetDelegateId != null && p.targetDelegateId!.trim().isNotEmpty) {
      final tid = p.targetDelegateId!.trim();
      if (tid == delegate.uid) return true;
      if (delegate.delegatePublicId.isNotEmpty &&
          tid == delegate.delegatePublicId) {
        return true;
      }

      final cleanTid = tid.replaceAll(RegExp(r'\D'), '');
      final cleanDelPhone = delegate.phoneNumber.replaceAll(RegExp(r'\D'), '');
      if (cleanTid.isNotEmpty && cleanDelPhone.isNotEmpty) {
        if (cleanTid == cleanDelPhone ||
            cleanTid.endsWith(cleanDelPhone) ||
            cleanDelPhone.endsWith(cleanTid)) {
          return true;
        }
      }
    }

    if (p.targetDelegateName != null &&
        p.targetDelegateName!.trim().isNotEmpty) {
      final tName = p.targetDelegateName!.trim().toLowerCase();
      final delName = delegate.fullName.trim().toLowerCase();
      if (tName == delName) return true;

      final combined = '${delegate.firstName} ${delegate.lastName}'
          .trim()
          .toLowerCase();
      if (combined.isNotEmpty && tName == combined) return true;
    }

    return false;
  }

  bool _canUserViewConfidentialPenalty(PenaltyEntity p, Delegate user) {
    // 1. Super Admin, Technical Support, Organization Admin
    if (user.role == UserRole.superAdmin ||
        user.role == UserRole.technicalSupport ||
        user.role == UserRole.organizationAdmin) {
      return true;
    }

    // 2. The Target Delegate himself
    if (user.role == UserRole.delegate) {
      return _isPenaltyForDelegate(p, user);
    }

    // 3. The Company Supervisor of that company
    if (user.role == UserRole.admin) {
      final compId = user.companyUID.isNotEmpty
          ? user.companyUID
          : user.organizationUID;
      if (compId.isNotEmpty &&
          (compId == p.companyId ||
              compId.toLowerCase() == p.companyName.toLowerCase())) {
        return true;
      }
    }

    // Strictly hidden from all other roles (Branches Marketing Manager, Marketing, other supervisors, etc.)
    return false;
  }

  void _loadData() {
    if (widget.delegate.role == UserRole.marketingPromotion) return;
    if (widget.delegate.role == UserRole.delegate) {
      context.read<PenaltyBloc>().add(
        LoadDelegatePenaltiesEvent(widget.delegate),
      );
      return;
    }
    // Org-admin cannot list the whole penalties collection; rules require orgScoped.
    if (widget.delegate.role == UserRole.organizationAdmin) {
      final companyId = widget.delegate.companyUID;
      context.read<PenaltyBloc>().add(
        LoadCompanyPenaltiesEvent(
          companyId,
          organizationId: widget.delegate.organizationUID,
        ),
      );
      return;
    }
    // TAS-73: global staff list everything; company staff their company;
    // org-scoped staff their organization (an org id is never a company id).
    context.read<PenaltyBloc>().add(penaltyListEventFor(widget.delegate));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (widget.delegate.role == UserRole.marketingPromotion) {
      return Scaffold(
        backgroundColor: colorScheme.surfaceContainerLowest,
        appBar: widget.showAppBar
            ? AppBar(
                title: Text(AppLocalizations.of(context)!.finesSection),
                backgroundColor: colorScheme.surfaceContainer,
                elevation: 0,
                shape: Border(
                  bottom: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 1,
                  ),
                ),
              )
            : null,
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(TashilSpacing.lg),
            child: Text(
              AppLocalizations.of(context)!.promoNoFinesAccess,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      );
    }

    final isDelegate = widget.delegate.role == UserRole.delegate;
    final canCreatePenalty =
        widget.delegate.role == UserRole.organizationAdmin ||
        widget.delegate.role == UserRole.superAdmin ||
        widget.delegate.role == UserRole.technicalSupport ||
        widget.delegate.role == UserRole.marketing;
    final isOrgAdmin =
        widget.delegate.role == UserRole.organizationAdmin ||
        widget.delegate.role == UserRole.superAdmin ||
        widget.delegate.role == UserRole.technicalSupport;

    if (widget.desktop) {
      return DesktopContent(
        maxWidth: DesktopContent.tableWidth,
        builder: (context, margin, width) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: margin),
              child: _desktopToolbar(
                AppLocalizations.of(context)!,
                canCreate: canCreatePenalty,
              ),
            ),
            Expanded(
              child: _buildBody(
                isDelegate: isDelegate,
                isOrgAdmin: isOrgAdmin,
                desktopMargin: margin,
                desktopColumns: desktopCardColumns(context, width),
                desktopTable: DesktopTable.fits(context, width),
              ),
            ),
          ],
        ),
      );
    }

    // TAS-627: inside AdminMainScreen the FAB is drawn on the shell
    // Scaffold, so a snackbar that stays until closed floats above it.
    final Widget? fab = canCreatePenalty
        ? FloatingActionButton.extended(
            onPressed: _openCreate,
            icon: const Icon(Icons.add_rounded),
            label: Text(AppLocalizations.of(context)!.recordViolation),
          )
        : null;
    final shellHosted = ShellFabHost.maybeOf(context) != null;
    final scaffold = Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: widget.showAppBar
          ? AppBar(
              backgroundColor: colorScheme.surfaceContainer,
              elevation: 0,
              shape: Border(
                bottom: BorderSide(color: colorScheme.outlineVariant, width: 1),
              ),
              title: Text(
                isDelegate
                    ? AppLocalizations.of(context)!.myViolationsTitle
                    : AppLocalizations.of(context)!.violationsRecord,
              ),
              leading: Navigator.canPop(context)
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: AppLocalizations.of(context)!.backAction,
                      onPressed: () => Navigator.of(context).pop(),
                    )
                  : null,
              actions: [
                if (canViewPenaltyCatalog(widget.delegate.role))
                  IconButton(
                    icon: const Icon(Icons.menu_book_rounded),
                    tooltip: AppLocalizations.of(context)!.violationsPolicy,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PenaltyRulesCatalogPage(
                            currentDelegate: widget.delegate,
                          ),
                        ),
                      );
                    },
                  ),
                // TAS-50: only a super-admin edits the shared catalog.
                if (widget.delegate.role == UserRole.superAdmin)
                  IconButton(
                    icon: const Icon(Icons.tune_rounded),
                    tooltip: AppLocalizations.of(context)!.finesSettings,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PenaltyRulesSettingsPage(
                            adminDelegate: widget.delegate,
                          ),
                        ),
                      );
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: AppLocalizations.of(context)!.refreshPolicy,
                  onPressed: () {
                    _loadData();
                    _loadBranchesAndPinned();
                  },
                ),
              ],
            )
          : null,
      floatingActionButton: shellHosted ? null : fab,
      body: _buildBody(isDelegate: isDelegate, isOrgAdmin: isOrgAdmin),
    );
    return ShellFab(fab: shellHosted ? fab : null, child: scaffold);
  }

  Widget _buildBody({
    required bool isDelegate,
    required bool isOrgAdmin,
    double? desktopMargin,
    int desktopColumns = 1,
    bool desktopTable = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // TAS-266: approve / reject emit PenaltyActionSuccessState. The page
    // had no case for it and went blank without reloading. Keep the list
    // on screen, confirm, and reload.
    return BlocConsumer<PenaltyBloc, PenaltyState>(
      listenWhen: (_, state) =>
          state is PenaltyActionSuccessState ||
          state is PenaltyActionFailedState,
      listener: (context, state) {
        if (state is PenaltyActionSuccessState) {
          showTashilSnackBar(context, state.message);
          _loadData();
        } else if (state is PenaltyActionFailedState) {
          // TAS-365: keep the list, say why (e.g. the window closed).
          showTashilSnackBar(context, state.message);
        }
      },
      buildWhen: (_, state) =>
          state is! PenaltyActionSuccessState &&
          state is! PenaltyActionFailedState,
      builder: (context, state) {
        if (state is PenaltyLoadingState) {
          return Center(
            child: desktopMargin != null
                ? const DelayedLoadingIndicator()
                : const TashilLoadingIndicator(),
          );
        }

        if (state is PenaltyErrorState) {
          if (desktopMargin != null) {
            return Center(
              child: EmptyState(
                icon: Icons.error_outline_rounded,
                title: state.message,
                action: FilledButton.tonalIcon(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(AppLocalizations.of(context)!.retry),
                ),
              ),
            );
          }
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 54,
                  color: colorScheme.error,
                ),
                const SizedBox(height: TashilSpacing.md),
                Text(
                  state.message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: colorScheme.error),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: TashilSpacing.lg),
                // TAS-357 (C-01): retry is a tonal button, not Elevated.
                FilledButton.tonalIcon(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(AppLocalizations.of(context)!.retry),
                ),
              ],
            ),
          );
        }

        if (state is PenaltyLoadedState) {
          var penalties = state.penalties;

          // Strict personal isolation for delegate role
          if (isDelegate) {
            penalties = penalties
                .where((p) => _isPenaltyForDelegate(p, widget.delegate))
                .toList();
          }

          // Confidentiality filter: strictly isolated to the 4 permitted roles
          penalties = penalties.where((p) {
            if (!p.isConfidential) return true;
            return _canUserViewConfidentialPenalty(p, widget.delegate);
          }).toList();

          // Multi-Branch Filter
          if (_selectedBranchIds.isNotEmpty &&
              !_selectedBranchIds.contains('all')) {
            penalties = penalties
                .where(
                  (p) =>
                      (p.branchId != null &&
                          _selectedBranchIds.contains(p.branchId)) ||
                      (p.branchName != null &&
                          _availableBranches.any(
                            (b) =>
                                _selectedBranchIds.contains(b['id']) &&
                                b['name'] == p.branchName,
                          )),
                )
                .toList();
          }

          _currencies.ensure(penalties.map((p) => p.companyId));
          final l10n = AppLocalizations.of(context)!;
          final viewerCurrency = _currencies.of(widget.delegate.companyUID);
          // TAS-1163: a cancelled fine is not owed, so the summary leaves it
          // out of the amount like each company's own total does.
          final owed = penalties.where(
            (p) => p.status != PenaltyStatus.cancelled,
          );
          final totalLabel = penaltyTotalLabel(
            owed,
            _currencies.of,
            l10n,
            fallback: viewerCurrency,
          );
          final deductedLabel = penaltyTotalLabel(
            penalties.where((p) => p.status == PenaltyStatus.deducted),
            _currencies.of,
            l10n,
            fallback: viewerCurrency,
          );

          // Group penalties by company name
          final Map<String, List<PenaltyEntity>> groupedByCompany = {};
          for (var p in penalties) {
            final compName = p.companyName.isNotEmpty
                ? p.companyName
                : AppLocalizations.of(context)!.unknownCompany;
            groupedByCompany.putIfAbsent(compName, () => []).add(p);
          }

          // Recalculate totals for the filtered subset
          final filteredTotalFines = owed.fold<double>(
            0.0,
            (total, p) => total + p.fineAmount,
          );
          final filteredDeducted = penalties
              .where((p) => p.status == PenaltyStatus.deducted)
              .fold<double>(0.0, (total, p) => total + p.fineAmount);

          // Filtered entries according to selection chip
          final entriesToDisplay = _selectedCompanyFilter == 'all'
              ? groupedByCompany.entries.toList()
              : groupedByCompany.entries
                    .where((e) => e.key == _selectedCompanyFilter)
                    .toList();

          final isPinned = _isCurrentSelectionPinned;
          final branchLabel = _branchLabel(l10n);

          if (desktopMargin != null) {
            return _desktopList(
              l10n,
              margin: desktopMargin,
              columns: desktopColumns,
              table: desktopTable,
              count: penalties.length,
              total: totalLabel,
              deducted: deductedLabel,
              hasDeducted: filteredDeducted > 0,
              currency: viewerCurrency,
              companies: groupedByCompany.entries.toList(),
            );
          }

          return PullToRefresh(
            onRefresh: () async {
              _loadData();
              await _loadBranchesAndPinned();
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                // Official rules catalog link (TAS-392: kit SummaryCard).
                if (canViewPenaltyCatalog(widget.delegate.role))
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        TashilSpacing.lg,
                        TashilSpacing.md,
                        TashilSpacing.lg,
                        TashilSpacing.xs,
                      ),
                      child: SummaryCard(
                        key: const Key('penalties_rules_link'),
                        icon: Icons.menu_book_rounded,
                        title: AppLocalizations.of(context)!.violationsPolicy,
                        subtitle: AppLocalizations.of(
                          context,
                        )!.finesPolicyCardSubtitle,
                        margin: EdgeInsets.zero,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PenaltyRulesCatalogPage(
                                currentDelegate: widget.delegate,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                // 0. Multi-Branch Selector & Pin Bar (Reserved for Supervisors & Admins)
                if (!isDelegate)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        TashilSpacing.lg,
                        TashilSpacing.md,
                        TashilSpacing.lg,
                        0,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.large,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.storefront_rounded,
                                  color: colorScheme.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: TashilSpacing.sm),
                                Expanded(
                                  child: Text(
                                    AppLocalizations.of(
                                      context,
                                    )!.showViolationsFor,
                                    key: const ValueKey(
                                      'penalties_show_violations_for',
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  isSelected: isPinned,
                                  tooltip: isPinned
                                      ? AppLocalizations.of(
                                          context,
                                        )!.unpinDefaultGroup
                                      : AppLocalizations.of(
                                          context,
                                        )!.pinSelectedAsDefault,
                                  icon: const Icon(Icons.push_pin_outlined),
                                  selectedIcon: const Icon(
                                    Icons.push_pin_rounded,
                                  ),
                                  onPressed: _togglePinCurrentBranches,
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: AppLocalizations.of(
                                    context,
                                  )!.refreshFinesData,
                                  icon: const Icon(Icons.refresh_rounded),
                                  // TAS-959: no "refreshed" snackbar: it showed before the load
                                  // finished. The spinner and the error view show the result.
                                  onPressed: _refresh,
                                ),
                              ],
                            ),
                            const SizedBox(height: TashilSpacing.sm),
                            _isLoadingBranches
                                ? const LinearProgressIndicator()
                                : InkWell(
                                    onTap: _openMultiBranchPickerSheet,
                                    borderRadius: BorderRadius.circular(
                                      TashilRadius.medium,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: TashilSpacing.md,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.surface,
                                        borderRadius: BorderRadius.circular(
                                          TashilRadius.medium,
                                        ),
                                        border: Border.all(
                                          color: isPinned
                                              ? colorScheme.primary
                                              : colorScheme.outlineVariant,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  branchLabel,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                                if (isPinned)
                                                  Text(
                                                    AppLocalizations.of(
                                                      context,
                                                    )!.pinnedDefaultGroup,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: colorScheme
                                                              .primary,
                                                        ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          Icon(
                                            Icons.arrow_drop_down_rounded,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                            if (_selectedBranchIds.isNotEmpty) ...[
                              const SizedBox(height: TashilSpacing.sm),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    ..._selectedBranchIds.map((branchId) {
                                      final bObj = _availableBranches
                                          .firstWhere(
                                            (b) => b['id'] == branchId,
                                            orElse: () => {'name': branchId},
                                          );
                                      return Padding(
                                        padding:
                                            const EdgeInsetsDirectional.only(
                                              start: 6,
                                            ),
                                        child: Chip(
                                          avatar: Icon(
                                            Icons.location_on_rounded,
                                            size: 13,
                                            color: colorScheme.primary,
                                          ),
                                          label: Text(
                                            bObj['name'] ?? branchId,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          deleteIcon: const Icon(
                                            Icons.close_rounded,
                                            size: 14,
                                          ),
                                          onDeleted: () {
                                            setState(() {
                                              _selectedBranchIds.remove(
                                                branchId,
                                              );
                                            });
                                          },
                                          visualDensity: VisualDensity.compact,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: TashilSpacing.xs,
                                            vertical: 0,
                                          ),
                                          backgroundColor: colorScheme.surface,
                                        ),
                                      );
                                    }),
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        start: 6,
                                      ),
                                      child: ActionChip(
                                        label: Text(
                                          AppLocalizations.of(context)!.showAll,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelMedium,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        onPressed: () {
                                          setState(() {
                                            _selectedBranchIds.clear();
                                          });
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),

                // 1. Overall Summary Card
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(TashilSpacing.lg),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      // TAS-357 (F-04): the summary is a filled surface card,
                      // not an error gradient; totals are not errors.
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(
                          TashilRadius.extraLarge,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                isDelegate
                                    ? (filteredTotalFines > 0
                                          ? Icons.warning_amber_rounded
                                          : Icons.verified_user_rounded)
                                    : Icons.warning_amber_rounded,
                                // F-04: penalties are not errors.
                                color: isDelegate && filteredTotalFines == 0
                                    ? _kSuccess(context)
                                    : colorScheme.onSurfaceVariant,
                                size: 28,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  isDelegate
                                      ? AppLocalizations.of(context)!.mySummary
                                      : (_selectedBranchIds.isNotEmpty
                                            ? AppLocalizations.of(
                                                context,
                                              )!.finesSummaryOf(branchLabel)
                                            : (isOrgAdmin
                                                  ? AppLocalizations.of(
                                                      context,
                                                    )!.companiesFinesSummary
                                                  : AppLocalizations.of(
                                                      context,
                                                    )!.finesSummary)),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onSurface,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: TashilSpacing.lg),
                          // TAS-1085: one widget for the stats, so on a
                          // narrow card with large text they stack and
                          // the amounts stay on one line.
                          PenaltySummaryStats(
                            stats: [
                              PenaltySummaryStat(
                                label: isDelegate
                                    ? AppLocalizations.of(context)!.myTotalFines
                                    : AppLocalizations.of(context)!.totalFines,
                                value: totalLabel,
                                // Zero is neutral (F-04).
                                color: filteredTotalFines > 0
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant,
                              ),
                              PenaltySummaryStat(
                                label: isDelegate
                                    ? AppLocalizations.of(
                                        context,
                                      )!.deductedFromMe
                                    : AppLocalizations.of(context)!.deducted,
                                value: deductedLabel,
                                color: filteredDeducted > 0
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant,
                              ),
                              if (isDelegate)
                                PenaltySummaryStat(
                                  label: AppLocalizations.of(
                                    context,
                                  )!.violationsCountLabel,
                                  value: '${penalties.length}',
                                  color: colorScheme.primary,
                                )
                              else if (isOrgAdmin)
                                // TAS-1063: the label already says
                                // «Companies»: the value is the number.
                                PenaltySummaryStat(
                                  label: AppLocalizations.of(
                                    context,
                                  )!.companiesCount,
                                  value: '${groupedByCompany.keys.length}',
                                  color: colorScheme.primary,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 2. Filter Chips Row by Company
                if (isOrgAdmin && groupedByCompany.length > 1)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TashilSpacing.lg,
                        vertical: TashilSpacing.xs,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocalizations.of(context)!.filterByCompany,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: TashilSpacing.sm),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilterChip(
                                  label: Text(
                                    AppLocalizations.of(
                                      context,
                                    )!.allCompaniesCount(penalties.length),
                                  ),
                                  selected: _selectedCompanyFilter == 'all',
                                  onSelected: (val) {
                                    if (val) {
                                      setState(
                                        () => _selectedCompanyFilter = 'all',
                                      );
                                    }
                                  },
                                ),
                                ...groupedByCompany.entries.map((entry) {
                                  final compName = entry.key;
                                  final count = entry.value.length;
                                  final isSelected =
                                      _selectedCompanyFilter == compName;
                                  return Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: TashilSpacing.sm,
                                    ),
                                    child: FilterChip(
                                      label: Text('$compName ($count)'),
                                      selected: isSelected,
                                      onSelected: (val) {
                                        if (val) {
                                          setState(
                                            () => _selectedCompanyFilter =
                                                compName,
                                          );
                                        }
                                      },
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                          const SizedBox(height: TashilSpacing.md),
                        ],
                      ),
                    ),
                  ),

                // 3. Company Breakdown Cards, Direct Delegate List, or Empty State
                if (penalties.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: EmptyState(
                        icon: Icons.verified_user_rounded,
                        title: isDelegate
                            ? AppLocalizations.of(context)!.recordClean
                            : (isOrgAdmin
                                  ? AppLocalizations.of(
                                      context,
                                    )!.noViolationsAnyCompany
                                  : AppLocalizations.of(
                                      context,
                                    )!.noViolationsThisCompany),
                        message: isDelegate
                            ? AppLocalizations.of(context)!.noViolationsRecorded
                            : null,
                      ),
                    ),
                  )
                else if (isDelegate)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      TashilSpacing.lg,
                      0,
                      TashilSpacing.lg,
                      80,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        return _PenaltyCard(
                          penalty: penalties[index],
                          currentDelegate: widget.delegate,
                          currency: _currencies.of(penalties[index].companyId),
                        );
                      }, childCount: penalties.length),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      TashilSpacing.lg,
                      0,
                      TashilSpacing.lg,
                      80,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final entry = entriesToDisplay[index];
                        return _CompanyPenaltiesGroupCard(
                          companyName: entry.key,
                          penalties: entry.value,
                          currentDelegate: widget.delegate,
                          currencyOf: _currencies.of,
                        );
                      }, childCount: entriesToDisplay.length),
                    ),
                  ),
              ],
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }
}

/// One number in the penalties summary card (TAS-1085).
class PenaltySummaryStat {
  const PenaltySummaryStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;
}

/// The summary card's numbers (total, deducted, count). Side by side with a
/// divider between them; on a card too narrow for the text size (360dp with
/// large text) they stack, each label above its value. Values
/// stay on one line, scaled down whole if they must (TAS-1085: «78,376.00
/// EGP» broke inside the number, and «Companies» broke mid-word at 200%).
@visibleForTesting
class PenaltySummaryStats extends StatelessWidget {
  const PenaltySummaryStats({super.key, required this.stats});

  final List<PenaltySummaryStat> stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    TextStyle? valueStyle(PenaltySummaryStat s) => theme.textTheme.titleLarge
        ?.copyWith(fontWeight: FontWeight.bold, color: s.color);
    double widthOf(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    // A column needs its whole value and its longest label word.
    final needed = [
      for (final s in stats)
        [
          widthOf(s.value, valueStyle(s)),
          for (final word in s.label.split(' ')) widthOf(word, labelStyle),
        ].reduce((a, b) => a > b ? a : b),
    ];
    Widget value(PenaltySummaryStat s, AlignmentGeometry alignment) =>
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: Text(s.value, maxLines: 1, style: valueStyle(s)),
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Each column: its share after the dividers (1 + 12 between).
        final column =
            (constraints.maxWidth - (stats.length - 1) * 13) / stats.length;
        if (needed.any((w) => w > column)) {
          return Column(
            key: const Key('penalty_summary_stats_stacked'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) const SizedBox(height: TashilSpacing.sm),
                Text(stats[i].label, style: labelStyle),
                const SizedBox(height: TashilSpacing.xs / 2),
                value(stats[i], AlignmentDirectional.centerStart),
              ],
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) ...[
                Container(
                  width: 1,
                  height: 40,
                  color: colorScheme.outlineVariant,
                ),
                const SizedBox(width: TashilSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stats[i].label, style: labelStyle),
                    const SizedBox(height: TashilSpacing.xs),
                    value(stats[i], AlignmentDirectional.centerStart),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// The least width the status label and badges keep beside the amount on
/// one header line (TAS-1085).
const double _kPenaltyHeaderMinLabelsWidth = 120;

/// TAS-1085: whether the penalty card header needs two lines: the amount
/// and the arrow (22 + 4) beside the labels would leave them less than
/// [_kPenaltyHeaderMinLabelsWidth] (English at 360dp with 200% text left
/// the amount 88px too wide).
@visibleForTesting
bool penaltyHeaderNeedsTwoLines(
  BuildContext context, {
  required double maxWidth,
  required String amountText,
  required TextStyle? amountStyle,
}) {
  final painter = TextPainter(
    text: TextSpan(text: amountText, style: amountStyle),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final amountWidth = painter.width;
  painter.dispose();
  return maxWidth - amountWidth - 22 - 4 - TashilSpacing.sm <
      _kPenaltyHeaderMinLabelsWidth;
}

/// The columns of the desktop penalties table (TAS-1166). [decides]: the
/// person approves or rejects some of them, so the actions need more room.
List<DesktopTableColumn> _penaltyColumns(
  AppLocalizations l10n, {
  required bool decides,
}) => [
  DesktopTableColumn(l10n.tableViolation, flex: 5),
  DesktopTableColumn(l10n.delegateField, flex: 3),
  DesktopTableColumn(l10n.branchField, flex: 3),
  DesktopTableColumn(l10n.tableAmount, width: 120),
  DesktopTableColumn(l10n.hrTabsColStatus, flex: decides ? 5 : 4),
  DesktopTableColumn(
    l10n.dateField,
    width: 104,
    // The decision buttons need the room: names come before the date.
    showFrom: decides ? 1160 : 960,
  ),
  DesktopTableColumn(
    l10n.tableRecordedBy,
    flex: 3,
    showFrom: decides ? 1280 : 1080,
  ),
  DesktopTableColumn(
    l10n.attachedDocuments,
    width: 96,
    showFrom: decides ? 1160 : 0,
  ),
  DesktopTableColumn(l10n.ltColActions, width: decides ? 272 : 80),
];

/// What [user] may decide on [penalty] now: the status an approval and a
/// rejection give it, or null.
({PenaltyStatus approve, PenaltyStatus reject})? _decisionFor(
  PenaltyEntity penalty,
  Delegate? user,
) {
  final status = penalty.status;
  switch (user?.role) {
    // Phase 1: branches marketing manager.
    case UserRole.branchesMarketingManager
        when status == PenaltyStatus.pendingBranchesMarketing:
      return (
        approve: penalty.fineAmount <= 1000.0
            ? PenaltyStatus.issued
            : PenaltyStatus.pendingGeneralManager,
        reject: PenaltyStatus.rejectedByBranchesMarketing,
      );
    // Phase 2: general manager / super admin.
    case UserRole.organizationAdmin ||
            UserRole.superAdmin ||
            UserRole.technicalSupport
        when status == PenaltyStatus.pendingGeneralManager ||
            status == PenaltyStatus.pendingBranchesMarketing:
      return (
        approve: PenaltyStatus.issued,
        reject: PenaltyStatus.rejectedByGeneralManager,
      );
    default:
      return null;
  }
}

class _PenaltyCard extends StatefulWidget {
  final PenaltyEntity penalty;
  final Delegate? currentDelegate;

  /// TAS-755: the currency of the penalty's company.
  final PayrollCurrency currency;

  /// Off on a desktop page: the filled card alone, one card style per page.
  final bool outlined;

  /// Set on a wide desktop page: the penalty is one line of a table and a tap
  /// opens the card with every detail (TAS-1166).
  final List<DesktopTableColumn>? tableColumns;
  final bool lastRow;

  /// The card inside the details dialog: always open. Decisions stay on the
  /// table line.
  final bool inDialog;

  const _PenaltyCard({
    super.key,
    this.outlined = true,
    this.tableColumns,
    this.lastRow = false,
    this.inDialog = false,
    required this.penalty,
    this.currentDelegate,
    this.currency = PayrollCurrency.egp,
  });

  @override
  State<_PenaltyCard> createState() => _PenaltyCardState();
}

class _PenaltyCardState extends State<_PenaltyCard> {
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    final requiresAction =
        (widget.currentDelegate?.role == UserRole.branchesMarketingManager &&
            widget.penalty.status == PenaltyStatus.pendingBranchesMarketing) ||
        ((widget.currentDelegate?.role == UserRole.organizationAdmin ||
                widget.currentDelegate?.role == UserRole.superAdmin ||
                widget.currentDelegate?.role == UserRole.technicalSupport) &&
            widget.penalty.status == PenaltyStatus.pendingGeneralManager) ||
        // TAS-365: a new penalty for the delegate, a dispute for a decider.
        (PenaltyResponsePanel.isPenaltyDelegate(widget.currentDelegate) &&
            widget.penalty.status == PenaltyStatus.issued) ||
        (PenaltyResponsePanel.isDecider(widget.currentDelegate) &&
            widget.penalty.status == PenaltyStatus.disputed);
    _isExpanded = requiresAction || widget.inDialog;
  }

  /// TAS-357: status colours from the scheme / TashilSemanticColors.
  /// Only a rejection is an error; pending is a warning, issued and
  /// deducted are success, the rest neutral or tertiary.
  Color _getStatusColor(PenaltyStatus status) {
    final cs = Theme.of(context).colorScheme;
    final sem = Theme.of(context).extension<TashilSemanticColors>();
    switch (status) {
      case PenaltyStatus.pendingBranchesMarketing:
      case PenaltyStatus.pendingGeneralManager:
        return sem?.warning ?? cs.tertiary;
      case PenaltyStatus.rejectedByBranchesMarketing:
      case PenaltyStatus.rejectedByGeneralManager:
        return cs.error;
      case PenaltyStatus.issued:
      case PenaltyStatus.deducted:
        return sem?.success ?? cs.primary;
      case PenaltyStatus.acknowledged:
        return cs.primary;
      case PenaltyStatus.disputed:
        return cs.tertiary;
      case PenaltyStatus.cancelled:
        return cs.onSurfaceVariant;
    }
  }

  void _showRejectionDialog(BuildContext context, PenaltyStatus nextStatus) {
    final controller = TextEditingController();
    // TAS-357 (C-27): kit dialog, text buttons, confirm last.
    showTashilDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.rejectionReason),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context)!.rejectionReasonHint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          // TAS-1141: the reason is required, so confirm stays off until written.
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, value, child) {
              final reason = value.text.trim();
              return TextButton(
                onPressed: reason.isEmpty
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        context.read<PenaltyBloc>().add(
                          UpdatePenaltyStatusEvent(
                            penaltyId: widget.penalty.penaltyId,
                            status: nextStatus,
                            rejectionReason: reason,
                            reviewerName: widget.currentDelegate?.fullName,
                          ),
                        );
                      },
                child: child!,
              );
            },
            child: Text(AppLocalizations.of(context)!.confirmRejection),
          ),
        ],
      ),
    );
  }

  void _approve() {
    final decision = _decisionFor(widget.penalty, widget.currentDelegate);
    if (decision == null) return;
    context.read<PenaltyBloc>().add(
      UpdatePenaltyStatusEvent(
        penaltyId: widget.penalty.penaltyId,
        status: decision.approve,
        reviewerName: widget.currentDelegate!.fullName,
      ),
    );
  }

  /// Every detail of the penalty (description, approvals, evidence).
  void _openDetails() {
    final l10n = AppLocalizations.of(context)!;
    showTashilDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        key: const Key('penalty_details_dialog'),
        title: Text(l10n.tableViolation),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: _PenaltyCard(
              penalty: widget.penalty,
              currentDelegate: widget.currentDelegate,
              currency: widget.currency,
              outlined: false,
              inDialog: true,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l10n.closeAction),
          ),
        ],
      ),
    );
  }

  Widget _tableRow(List<DesktopTableColumn> columns) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final sem = TashilSemanticColors.of(context);
    final p = widget.penalty;
    final decision = _decisionFor(p, widget.currentDelegate);
    final (container, onContainer) = switch (p.status) {
      PenaltyStatus.pendingBranchesMarketing ||
      PenaltyStatus.pendingGeneralManager => (
        sem.warningContainer,
        sem.onWarningContainer,
      ),
      PenaltyStatus.rejectedByBranchesMarketing ||
      PenaltyStatus.rejectedByGeneralManager => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      PenaltyStatus.issued ||
      PenaltyStatus.deducted => (sem.successContainer, sem.onSuccessContainer),
      PenaltyStatus.acknowledged => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      PenaltyStatus.disputed => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      PenaltyStatus.cancelled => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
    };
    Widget value(String? text) => (text ?? '').trim().isEmpty
        ? DesktopTableText('—', color: scheme.onSurfaceVariant)
        : DesktopTableText(text!.trim());
    return DesktopTableRow(
      key: ValueKey('penalty_row_${p.penaltyId}'),
      columns: columns,
      last: widget.lastRow,
      onTap: _openDetails,
      cells: [
        DesktopTableText(
          p.title,
          detail: p.category.localizedName(l10n),
          strong: true,
        ),
        value(p.targetDelegateName),
        value(p.branchName),
        // An amount is never cut: scaled down whole.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            Money.formatEgp(
              p.fineAmount,
              currency: widget.currency.label(l10n),
            ),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        Wrap(
          spacing: TashilSpacing.xs,
          runSpacing: TashilSpacing.xs,
          children: [
            DesktopTableLabel(
              p.status.localizedName(l10n),
              container: container,
              onContainer: onContainer,
            ),
            if (p.isRepeated)
              DesktopTableLabel(
                l10n.repeatedViolation,
                container: scheme.errorContainer,
                onContainer: scheme.onErrorContainer,
              ),
            if (p.isConfidential)
              DesktopTableLabel(
                l10n.confidential,
                container: scheme.tertiaryContainer,
                onContainer: scheme.onTertiaryContainer,
              ),
          ],
        ),
        DesktopTableText(
          Bidi.ltr(DateFormat('yyyy/MM/dd').format(p.createdAt)),
          detail: Bidi.ltr(DateFormat('HH:mm').format(p.createdAt)),
        ),
        value(p.createdByName),
        if (p.evidenceFiles.isEmpty)
          value(null)
        else
          Tooltip(
            message: l10n.attachmentsCount(p.evidenceFiles.length),
            child: TextButton.icon(
              key: ValueKey('penalty_docs_${p.penaltyId}'),
              onPressed: () => _showEvidenceSheet(context, p),
              icon: const Icon(Icons.attach_file_rounded),
              label: Text(Bidi.ltr('${p.evidenceFiles.length}')),
            ),
          ),
        Row(
          spacing: TashilSpacing.sm,
          children: [
            if (p.createdByName.isNotEmpty) _callButton(),
            if (decision != null) ...[
              FilledButton(
                key: ValueKey('penalty_approve_${p.penaltyId}'),
                onPressed: _approve,
                child: Text(l10n.approveAction),
              ),
              TextButton(
                key: ValueKey('penalty_reject_${p.penaltyId}'),
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                onPressed: () => _showRejectionDialog(context, decision.reject),
                child: Text(l10n.rejectAction),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// TAS-622 / TAS-384: icon button on a card is IconButton.filled
  /// (primary + onPrimary), 48dp target.
  Widget _callButton() {
    final label = AppLocalizations.of(context)!.callAction;
    return tashilMaestroDevSemantics(
      identifier: 'penalty_call_${widget.penalty.penaltyId}',
      label: label,
      button: true,
      child: IconButton.filled(
        key: ValueKey('penalty_call_${widget.penalty.penaltyId}'),
        onPressed: () => _callCreator(context, widget.penalty),
        icon: const Icon(Symbols.phone_rounded),
        tooltip: label,
      ),
    );
  }

  Future<void> _callCreator(BuildContext context, PenaltyEntity penalty) async {
    await PenaltyCreatorHelper.callCreator(context, penalty);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tableColumns case final columns?) return _tableRow(columns);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColor = _getStatusColor(widget.penalty.status);
    final dateStr = DateFormat(
      'yyyy/MM/dd HH:mm',
    ).format(widget.penalty.createdAt);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      // In the dialog the dialog itself is the surface.
      color: widget.inDialog
          ? Colors.transparent
          : colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TashilRadius.large),
        side: !widget.inDialog && (_isExpanded || widget.outlined)
            ? BorderSide(
                color: _isExpanded
                    ? colorScheme.primary
                    : colorScheme.outlineVariant,
              )
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: widget.inDialog
            ? null
            : () => setState(() => _isExpanded = !_isExpanded),
        borderRadius: BorderRadius.circular(TashilRadius.large),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: TashilSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row (Compact mode)
              // TAS-1085: on a narrow card with large text the amount and
              // the arrow go to their own line, so nothing overflows and the
              // amount stays whole.
              LayoutBuilder(
                builder: (context, constraints) {
                  // TAS-874: status and badges wrap inside the free width, so a
                  // long English status never pushes the amount out of the
                  // card (same pattern as the super admin card,
                  // admin_penalties_list_page.dart).
                  final labels = Wrap(
                    spacing: TashilSpacing.sm,
                    runSpacing: TashilSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        // TAS-357: compact status label, no tint or border.
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: TashilSpacing.sm,
                          vertical: TashilSpacing.xs / 2,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.small,
                          ),
                        ),
                        child: Text(
                          widget.penalty.status.localizedName(
                            AppLocalizations.of(context)!,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      if (widget.penalty.isRepeated)
                        Container(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: TashilSpacing.sm,
                            vertical: TashilSpacing.xs / 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(
                              TashilRadius.medium,
                            ),
                            border: Border.all(color: colorScheme.error),
                          ),
                          child: Text(
                            AppLocalizations.of(context)!.repeatedViolation,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: colorScheme.onErrorContainer,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                      if (widget.penalty.isConfidential)
                        // TAS-357: compact label in the tertiary pair.
                        Container(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: TashilSpacing.sm,
                            vertical: TashilSpacing.xs / 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.tertiaryContainer,
                            borderRadius: BorderRadius.circular(
                              TashilRadius.small,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_rounded,
                                size: 12,
                                color: colorScheme.onTertiaryContainer,
                              ),
                              const SizedBox(width: TashilSpacing.xs),
                              // TAS-874: shrinks with the Wrap line on a
                              // narrow card with large text.
                              Flexible(
                                child: Text(
                                  AppLocalizations.of(context)!.confidential,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onTertiaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                  final amountText = Money.formatEgp(
                    widget.penalty.fineAmount,
                    currency: widget.currency.label(
                      AppLocalizations.of(context)!,
                    ),
                  );
                  // TAS-357 (F-04): an amount is not an error.
                  final amountStyle = theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  );
                  final amount = Text(amountText, style: amountStyle);
                  final arrow = widget.inDialog
                      ? const SizedBox.shrink()
                      : AnimatedRotation(
                          turns: _isExpanded ? 0.5 : 0.0,
                          duration: AppMotionDurations.short4,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: colorScheme.onSurfaceVariant,
                            size: 22,
                          ),
                        );
                  if (!penaltyHeaderNeedsTwoLines(
                    context,
                    maxWidth: constraints.maxWidth,
                    amountText: amountText,
                    amountStyle: amountStyle,
                  )) {
                    return Row(
                      children: [
                        Expanded(child: labels),
                        const SizedBox(width: TashilSpacing.sm),
                        amount,
                        const SizedBox(width: TashilSpacing.xs),
                        arrow,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      labels,
                      const SizedBox(height: TashilSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          // Still too wide for its own line (huge text):
                          // scaled down whole, never cut.
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerEnd,
                              child: amount,
                            ),
                          ),
                          const SizedBox(width: TashilSpacing.xs),
                          arrow,
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 6),

              // Title: Elegant, readable, well-proportioned font size (13.5)
              Text(
                widget.penalty.title,
                maxLines: _isExpanded ? null : 2,
                overflow: _isExpanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: TashilSpacing.xs),

              // Category tag line & Branch badge (TAS-874: Wrap, so a long
              // branch name goes to the next line instead of overflowing).
              Wrap(
                spacing: TashilSpacing.sm,
                runSpacing: TashilSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    widget.penalty.category.localizedName(
                      AppLocalizations.of(context)!,
                    ),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (widget.penalty.branchName != null &&
                      widget.penalty.branchName!.isNotEmpty)
                    // A read-only value: icon and text, not a pill (C-11).
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.storefront_rounded,
                          size: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: TashilSpacing.xs),
                        Flexible(
                          child: Text(
                            widget.penalty.branchName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (widget.penalty.targetDelegateName != null &&
                  widget.penalty.targetDelegateName!.isNotEmpty) ...[
                const SizedBox(height: TashilSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.person_pin_rounded,
                      size: 14,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: TashilSpacing.xs),
                    // TAS-874: a long name wraps instead of overflowing at
                    // 320dp with large text.
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context)!.targetDelegate(
                          widget.penalty.targetDelegateName ?? '',
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              // Expanded Section (Shows on Tap)
              if (_isExpanded) ...[
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 10),
                if (widget.penalty.incidentDescription.isNotEmpty) ...[
                  Text(
                    AppLocalizations.of(context)!.violationDetails,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.xs),
                  Text(
                    widget.penalty.incidentDescription,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // Rejection Reason Notice
                if (widget.penalty.rejectionReason != null &&
                    widget.penalty.rejectionReason!.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(TashilSpacing.sm),
                    margin: const EdgeInsets.only(bottom: TashilSpacing.sm),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(TashilRadius.small),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.rejectReasonLabel(
                        widget.penalty.rejectionReason ?? '',
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],

                // Audit Trail Info
                if (widget.penalty.branchesMarketingApprovedBy != null) ...[
                  Text(
                    AppLocalizations.of(context)!.branchesMarketingApproval(
                      widget.penalty.branchesMarketingApprovedBy ?? '',
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: _kOnSuccessContainer(context),
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.xs),
                ],
                if (widget.penalty.generalManagerApprovedBy != null) ...[
                  Text(
                    AppLocalizations.of(context)!.generalManagerApproval(
                      widget.penalty.generalManagerApprovedBy ?? '',
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: _kOnSuccessContainer(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.xs),
                ],

                // Attachments / Evidence Section
                if (widget.penalty.evidenceFiles.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(TashilRadius.medium),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // TAS-822: the section header is the one way to the
                        // documents sheet (the duplicate «المستندات (n)»
                        // button left the recorded-by row). One button, its
                        // label cut with an ellipsis, so it never overflows
                        // on 320dp with large text.
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            key: ValueKey(
                              'penalty_docs_${widget.penalty.penaltyId}',
                            ),
                            // No compact density: it shrinks the touch
                            // target to 40dp. A small padding only.
                            style: TextButton.styleFrom(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: TashilSpacing.sm,
                              ),
                            ),
                            onPressed: () =>
                                _showEvidenceSheet(context, widget.penalty),
                            icon: const Icon(Icons.attach_file_rounded),
                            label: Text(
                              AppLocalizations.of(context)!.attachmentsCount(
                                widget.penalty.evidenceFiles.length,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(height: TashilSpacing.sm),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.penalty.evidenceFiles.asMap().entries.map((
                            entry,
                          ) {
                            final idx = entry.key;
                            final file = entry.value;
                            final isImage =
                                file.fileType.toUpperCase() == 'IMAGE' ||
                                file.fileType.toUpperCase() == 'IMG' ||
                                file.fileName.toLowerCase().endsWith('.jpg') ||
                                file.fileName.toLowerCase().endsWith('.jpeg') ||
                                file.fileName.toLowerCase().endsWith('.png') ||
                                file.fileName.toLowerCase().endsWith('.webp');

                            return InkWell(
                              onTap: () {
                                if (isImage) {
                                  PenaltyEvidenceViewer.showImageLightbox(
                                    context,
                                    imageUrl: file.fileUrl,
                                    title: widget.penalty.title,
                                    subtitle:
                                        '${widget.penalty.companyName} (${idx + 1}/${widget.penalty.evidenceFiles.length})',
                                    fileName: file.fileName,
                                  );
                                } else {
                                  _showEvidenceSheet(context, widget.penalty);
                                }
                              },
                              borderRadius: BorderRadius.circular(
                                TashilRadius.medium,
                              ),
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: colorScheme.surface,
                                  borderRadius: BorderRadius.circular(
                                    TashilRadius.medium,
                                  ),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant,
                                  ),
                                ),
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          TashilRadius.medium,
                                        ),
                                        child: isImage
                                            ? StorageResolvedImage(
                                                pathOrUrl: file.fileUrl,
                                                builder: (_, resolved) =>
                                                    CachedNetworkImage(
                                                      imageUrl: resolved,
                                                      fit: BoxFit.cover,
                                                      placeholder:
                                                          (
                                                            context,
                                                            url,
                                                          ) => Center(
                                                            child:
                                                                TashilLoadingIndicator(
                                                                  size: 24,
                                                                ),
                                                          ),
                                                      errorWidget:
                                                          (
                                                            context,
                                                            url,
                                                            err,
                                                          ) => Center(
                                                            child: Icon(
                                                              Icons
                                                                  .broken_image_rounded,
                                                              size: 24,
                                                              color: colorScheme
                                                                  .error,
                                                            ),
                                                          ),
                                                    ),
                                              )
                                            : Center(
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      file.fileType == 'PDF'
                                                          ? Icons
                                                                .picture_as_pdf_rounded
                                                          : Icons
                                                                .insert_drive_file_rounded,
                                                      color:
                                                          colorScheme.primary,
                                                      size: 26,
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      file.fileType,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            color: colorScheme
                                                                .primary,
                                                          ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                      ),
                                    ),
                                    if (isImage)
                                      PositionedDirectional(
                                        top: 3,
                                        end: 3,
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: _kOverlay.scrim.withValues(
                                              alpha: 0.55,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.zoom_in_rounded,
                                            size: 13,
                                            color: _kOverlay.onSurface,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                ] else ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(TashilRadius.small),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.attach_file_rounded,
                          size: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: TashilSpacing.xs),
                        Text(
                          AppLocalizations.of(context)!.noViolationDocs,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                ],

                Row(
                  children: [
                    if (widget.penalty.createdByName.isNotEmpty) ...[
                      Icon(
                        Icons.badge_rounded,
                        size: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: TashilSpacing.xs),
                      // TAS-622: the name takes the free space (no Spacer
                      // sharing it), so it is cut only when it really does
                      // not fit.
                      Expanded(
                        child: Text(
                          AppLocalizations.of(
                            context,
                          )!.editorName(widget.penalty.createdByName),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(width: TashilSpacing.xs),
                      _callButton(),
                      const SizedBox(width: TashilSpacing.sm),
                    ],
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: TashilSpacing.xs),
                    Text(
                      dateStr,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    // TAS-822: the documents button moved to the documents
                    // section header above, so nothing fixed-width follows
                    // the date.
                    if (widget.penalty.createdByName.isEmpty) const Spacer(),
                  ],
                ),

                // TAS-365: acknowledge / dispute (delegate), decide (super
                // admin, chain admin).
                PenaltyResponsePanel(
                  penalty: widget.penalty,
                  currentDelegate: widget.currentDelegate,
                ),

                // Approval Action Buttons per Role
                if (widget.currentDelegate != null && !widget.inDialog) ...[
                  // Phase 1: Branch Marketing Manager Approval
                  if (widget.currentDelegate!.role ==
                          UserRole.branchesMarketingManager &&
                      widget.penalty.status ==
                          PenaltyStatus.pendingBranchesMarketing) ...[
                    Container(
                      margin: const EdgeInsets.only(top: 14),
                      padding: const EdgeInsets.all(TashilSpacing.xs),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(
                          TashilRadius.extraLarge,
                        ),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.primary,
                                foregroundColor: colorScheme.onPrimary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: TashilSpacing.md,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    TashilRadius.extraLarge,
                                  ),
                                ),
                                elevation: 0,
                              ),
                              onPressed: _approve,
                              icon: Icon(
                                widget.penalty.fineAmount <= 1000.0
                                    ? Icons.verified_rounded
                                    : Icons.arrow_forward_rounded,
                                size: 18,
                              ),
                              label: Text(
                                AppLocalizations.of(context)!.approveAction,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          const SizedBox(width: TashilSpacing.xs),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.errorContainer,
                                foregroundColor: colorScheme.onErrorContainer,
                                padding: const EdgeInsets.symmetric(
                                  vertical: TashilSpacing.md,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    TashilRadius.extraLarge,
                                  ),
                                ),
                                elevation: 0,
                              ),
                              onPressed: () => _showRejectionDialog(
                                context,
                                PenaltyStatus.rejectedByBranchesMarketing,
                              ),
                              icon: const Icon(Icons.cancel_rounded, size: 18),
                              label: Text(
                                AppLocalizations.of(context)!.rejectAction,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Phase 2: General Manager / Super Admin Approval
                  if ((widget.currentDelegate!.role ==
                              UserRole.organizationAdmin ||
                          widget.currentDelegate!.role == UserRole.superAdmin ||
                          widget.currentDelegate!.role ==
                              UserRole.technicalSupport) &&
                      (widget.penalty.status ==
                              PenaltyStatus.pendingGeneralManager ||
                          widget.penalty.status ==
                              PenaltyStatus.pendingBranchesMarketing)) ...[
                    Container(
                      margin: const EdgeInsets.only(top: 14),
                      padding: const EdgeInsets.all(TashilSpacing.xs),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(
                          TashilRadius.extraLarge,
                        ),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.primary,
                                foregroundColor: colorScheme.onPrimary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: TashilSpacing.md,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    TashilRadius.extraLarge,
                                  ),
                                ),
                                elevation: 0,
                              ),
                              onPressed: _approve,
                              icon: const Icon(
                                Icons.verified_rounded,
                                size: 18,
                              ),
                              label: Text(
                                AppLocalizations.of(context)!.approveAction,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          const SizedBox(width: TashilSpacing.xs),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.errorContainer,
                                foregroundColor: colorScheme.onErrorContainer,
                                padding: const EdgeInsets.symmetric(
                                  vertical: TashilSpacing.md,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    TashilRadius.extraLarge,
                                  ),
                                ),
                                elevation: 0,
                              ),
                              onPressed: () => _showRejectionDialog(
                                context,
                                PenaltyStatus.rejectedByGeneralManager,
                              ),
                              icon: const Icon(Icons.cancel_rounded, size: 18),
                              label: Text(
                                AppLocalizations.of(context)!.rejectAction,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showEvidenceSheet(BuildContext context, PenaltyEntity penalty) {
    PenaltyEvidenceViewer.showEvidence(context, penalty: penalty);
  }
}

class _CompanyPenaltiesGroupCard extends StatefulWidget {
  final String companyName;
  final List<PenaltyEntity> penalties;
  final Delegate? currentDelegate;

  /// TAS-755: a company's currency by id.
  final PayrollCurrency Function(String companyId) currencyOf;

  const _CompanyPenaltiesGroupCard({
    required this.companyName,
    required this.penalties,
    required this.currencyOf,
    this.currentDelegate,
  });

  @override
  State<_CompanyPenaltiesGroupCard> createState() =>
      _CompanyPenaltiesGroupCardState();
}

class _CompanyPenaltiesGroupCardState
    extends State<_CompanyPenaltiesGroupCard> {
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    final hasPendingAction = widget.penalties.any((p) {
      if (widget.currentDelegate?.role == UserRole.branchesMarketingManager) {
        return p.status == PenaltyStatus.pendingBranchesMarketing;
      }
      if (widget.currentDelegate?.role == UserRole.organizationAdmin ||
          widget.currentDelegate?.role == UserRole.superAdmin ||
          widget.currentDelegate?.role == UserRole.technicalSupport) {
        return p.status == PenaltyStatus.pendingGeneralManager ||
            p.status == PenaltyStatus.pendingBranchesMarketing;
      }
      return false;
    });
    _isExpanded = hasPendingAction;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    double totalDeducted = 0.0;
    for (var p in widget.penalties) {
      if (p.status == PenaltyStatus.deducted) {
        totalDeducted += p.fineAmount;
      }
    }
    final l10n = AppLocalizations.of(context)!;
    final fallback = widget.penalties.isEmpty
        ? PayrollCurrency.egp
        : widget.currencyOf(widget.penalties.first.companyId);
    final totalLabel = penaltyTotalLabel(
      widget.penalties.where((p) => p.status != PenaltyStatus.cancelled),
      widget.currencyOf,
      l10n,
      fallback: fallback,
    );
    final deductedLabel = penaltyTotalLabel(
      widget.penalties.where((p) => p.status == PenaltyStatus.deducted),
      widget.currencyOf,
      l10n,
      fallback: fallback,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: TashilSpacing.lg),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _isExpanded,
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(TashilRadius.large),
            ),
            child: Icon(
              Icons.business_rounded,
              color: colorScheme.error,
              size: 24,
            ),
          ),
          title: Text(
            widget.companyName,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6.0),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TashilSpacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                  ),
                  child: Text(
                    AppLocalizations.of(
                      context,
                    )!.violationsWithCount(widget.penalties.length),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TashilSpacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.totalWithValue(totalLabel),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (totalDeducted > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TashilSpacing.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _kSuccessContainer(context),
                      borderRadius: BorderRadius.circular(TashilRadius.medium),
                    ),
                    child: Text(
                      AppLocalizations.of(
                        context,
                      )!.deductedWithValue(deductedLabel),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: _kOnSuccessContainer(context),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          children: widget.penalties
              .map(
                (p) => Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TashilSpacing.lg,
                    vertical: TashilSpacing.xs,
                  ),
                  child: _PenaltyCard(
                    penalty: p,
                    currentDelegate: widget.currentDelegate,
                    currency: widget.currencyOf(p.companyId),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

// TAS-357: semantic colours with a fallback when a test theme has no
// TashilSemanticColors extension.
Color _kSuccess(BuildContext context) =>
    Theme.of(context).extension<TashilSemanticColors>()?.success ??
    Theme.of(context).colorScheme.primary;
Color _kSuccessContainer(BuildContext context) =>
    Theme.of(context).extension<TashilSemanticColors>()?.successContainer ??
    Theme.of(context).colorScheme.primaryContainer;
Color _kOnSuccessContainer(BuildContext context) =>
    Theme.of(context).extension<TashilSemanticColors>()?.onSuccessContainer ??
    Theme.of(context).colorScheme.onPrimaryContainer;

/// Content drawn over a photo: the dark theme's roles (TAS-357).
final ColorScheme _kOverlay = AppTheme.darkTheme().colorScheme;
