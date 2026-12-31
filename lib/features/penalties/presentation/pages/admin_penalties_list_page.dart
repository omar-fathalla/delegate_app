import 'package:delegate_app/features/penalties/presentation/utils/penalty_done_text.dart';
import 'package:delegate_app/core/org/org_scope.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/core/widgets/storage_resolved_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/features/hr/domain/payroll_penalty_policy.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/domain/policies/penalty_edit_policy.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_evidence_viewer.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_response_panel.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_stats_bar.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_creator_helper.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_list_scope.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_money.dart';
import 'package:delegate_app/features/hr/data/company_currency_cache.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'admin_create_penalty_page.dart';
import 'penalty_rules_settings_page.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';

class AdminPenaltiesListPage extends StatefulWidget {
  final Delegate adminDelegate;
  final bool showAppBar;

  /// Read-only list of the penalties issued to [adminDelegate] only.
  final bool ownPenaltiesOnly;

  /// Read-only view of every penalty in the caller's company (HR web).
  /// Ignored when [ownPenaltiesOnly] is set.
  final bool companyViewOnly;

  const AdminPenaltiesListPage({
    super.key,
    required this.adminDelegate,
    this.showAppBar = true,
    this.ownPenaltiesOnly = false,
    this.companyViewOnly = false,
    this.firestore,
  });

  @visibleForTesting
  final FirebaseFirestore? firestore;

  @override
  State<AdminPenaltiesListPage> createState() => _AdminPenaltiesListPageState();
}

class _AdminPenaltiesListPageState extends State<AdminPenaltiesListPage> {
  // Multi-branch selection state
  Set<String> _selectedBranchIds = {};
  Set<String> _pinnedBranchIds = {};
  List<Map<String, String>> _availableBranches = [];
  bool _isLoadingBranches = true;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedStatusFilter =
      'all'; // all, pending, issued, deducted, rejected

  // Violation type / rule filter & pin state
  String? _selectedViolationTitle;
  String? _pinnedViolationTitle;
  List<PenaltyEntity> _latestPenalties = [];

  /// TAS-755: each penalty's amount in its company's currency; the total
  /// is summed per currency, never dirhams plus pounds.
  final _currencies = CompanyCurrencyCache();

  void _onCurrencies() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _currencies.addListener(_onCurrencies);
    _currencies.ensure([widget.adminDelegate.companyUID]);
    _loadData();
    _loadBranchesAndPinned();
    _loadPinnedViolation();
  }

  @override
  void dispose() {
    _currencies.removeListener(_onCurrencies);
    _currencies.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _loadData() {
    if (widget.ownPenaltiesOnly) {
      context.read<PenaltyBloc>().add(
        LoadOwnPenaltiesEvent(widget.adminDelegate),
      );
    } else {
      context.read<PenaltyBloc>().add(
        penaltyListEventFor(
          widget.adminDelegate,
          companyViewOnly: widget.companyViewOnly,
        ),
      );
    }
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
      final keyMulti = 'pinned_penalty_branch_ids_${widget.adminDelegate.uid}';
      final keySingle = 'pinned_penalty_branch_id_${widget.adminDelegate.uid}';

      List<String>? savedList = prefs.getStringList(keyMulti);
      if (savedList == null || savedList.isEmpty) {
        final single = prefs.getString(keySingle);
        if (single != null && single.isNotEmpty && single != 'all') {
          savedList = [single];
        }
      }

      final snapshot = await (widget.firestore ?? FirebaseFirestore.instance)
          .collection('branches')
          .get();
      if (!mounted) return;

      // TAS-1183: only this organization's branches (global staff see all).
      final orgScope = orgScopeFor(widget.adminDelegate);
      final docs = orgScope == null
          ? snapshot.docs
          : snapshot.docs.where((d) => branchBelongsToOrg(d.data(), orgScope));
      final list = docs.map((doc) {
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
          _selectedBranchIds = {}; // empty represents all branches
        }
        _isLoadingBranches = false;
      });
    } catch (e, st) {
      debugPrint('AdminPenalties: _loadBranchesAndPinned failed: $e\n$st');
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
        AppLocalizations.of(context)!.penSelectBranchesToPin,
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final keyMulti = 'pinned_penalty_branch_ids_${widget.adminDelegate.uid}';
    final keySingle = 'pinned_penalty_branch_id_${widget.adminDelegate.uid}';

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

      final branchCount = _selectedBranchIds.length;
      final msg = branchCount == 1
          ? AppLocalizations.of(context)!.penBranchPinnedOne
          : AppLocalizations.of(context)!.penBranchPinnedMany(branchCount);

      showTashilSnackBar(context, msg);
    }
  }

  Future<void> _loadPinnedViolation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keyPinned =
          'pinned_penalty_violation_title_${widget.adminDelegate.uid}';
      final pinnedTitle = prefs.getString(keyPinned);
      if (pinnedTitle != null &&
          pinnedTitle.isNotEmpty &&
          pinnedTitle != 'all') {
        if (!mounted) return;
        setState(() {
          _pinnedViolationTitle = pinnedTitle;
          _selectedViolationTitle = pinnedTitle;
        });
      }
    } catch (_) {}
  }

  bool get _isCurrentViolationPinned {
    if (_selectedViolationTitle == null || _selectedViolationTitle == 'all')
      return false;
    return _selectedViolationTitle == _pinnedViolationTitle;
  }

  Future<void> _togglePinCurrentViolation() async {
    if (_selectedViolationTitle == null || _selectedViolationTitle == 'all') {
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.penSelectViolationToPin,
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final keyPinned =
        'pinned_penalty_violation_title_${widget.adminDelegate.uid}';

    if (_isCurrentViolationPinned) {
      // Unpin
      await prefs.remove(keyPinned);
      if (!mounted) return;
      setState(() {
        _pinnedViolationTitle = null;
      });
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.penViolationPinRemoved,
      );
    } else {
      // Pin
      await prefs.setString(keyPinned, _selectedViolationTitle!);
      if (!mounted) return;
      setState(() {
        _pinnedViolationTitle = _selectedViolationTitle;
      });

      showTashilSnackBar(
        context,
        AppLocalizations.of(
          context,
        )!.penViolationPinned(_selectedViolationTitle ?? ''),
      );
    }
  }

  void _openViolationTypePickerSheet() {
    final Map<String, int> titleCounts = {};
    for (final p in _latestPenalties) {
      final t = p.title.trim();
      if (t.isNotEmpty) {
        titleCounts[t] = (titleCounts[t] ?? 0) + 1;
      }
    }

    final Set<String> allTitlesSet = {};
    allTitlesSet.addAll(titleCounts.keys);
    for (final sv in officialViolationsSchedule) {
      allTitlesSet.add(sv.title.trim());
    }

    final allTitlesList = allTitlesSet.toList()
      ..sort((a, b) {
        final countA = titleCounts[a] ?? 0;
        final countB = titleCounts[b] ?? 0;
        if (countA != countB) {
          return countB.compareTo(countA);
        }
        return a.compareTo(b);
      });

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

            final filteredList = allTitlesList.where((title) {
              if (query.isEmpty) return true;
              return title.toLowerCase().contains(query);
            }).toList();

            final isAllSelected =
                _selectedViolationTitle == null ||
                _selectedViolationTitle == 'all';

            // TAS-625: colour, shape and drag handle come from the sheet theme.
            return Material(
              type: MaterialType.transparency,
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.78,
                child: Column(
                  children: [
                    // Header
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.gavel_rounded,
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
                                  )!.penSelectPenaltyType,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  isAllSelected
                                      ? AppLocalizations.of(
                                          context,
                                        )!.penShowingAllItems(
                                          _latestPenalties.length,
                                        )
                                      : AppLocalizations.of(
                                          context,
                                        )!.penSelectedItem(
                                          '$_selectedViolationTitle',
                                        ),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (!isAllSelected)
                            TextButton.icon(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                setState(() {
                                  _selectedViolationTitle = 'all';
                                });
                              },
                              icon: const Icon(
                                Icons.clear_all_rounded,
                                size: 18,
                              ),
                              label: Text(
                                AppLocalizations.of(context)!.showAll,
                              ),
                            ),
                        ],
                      ),
                    ),

                    const Divider(height: 1),

                    // Search + Quick Actions
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        children: [
                          TextField(
                            controller: searchController,
                            onChanged: (_) => setSheetState(() {}),
                            style: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.copyWith(),
                            decoration: InputDecoration(
                              hintText: AppLocalizations.of(
                                context,
                              )!.penSearchViolationHint,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                              ),
                              suffixIcon: searchController.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: MaterialLocalizations.of(
                                        context,
                                      ).clearButtonTooltip,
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
                                horizontal: 12,
                                vertical: 8,
                              ),
                              filled: true,
                              fillColor: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.35),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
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
                                  AppLocalizations.of(
                                    context,
                                  )!.penAllItemsCount(_latestPenalties.length),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.copyWith(),
                                ),
                                backgroundColor: isAllSelected
                                    ? colorScheme.primaryContainer
                                    : colorScheme.surfaceContainerHigh,
                                onPressed: () {
                                  Navigator.pop(sheetContext);
                                  setState(() {
                                    _selectedViolationTitle = 'all';
                                  });
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Violations List
                    Expanded(
                      child: filteredList.isEmpty
                          ? Center(
                              child: Text(
                                AppLocalizations.of(
                                  context,
                                )!.penNoMatchingItems,
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filteredList.length,
                              itemBuilder: (context, index) {
                                final title = filteredList[index];
                                final isSelected =
                                    !isAllSelected &&
                                    _selectedViolationTitle == title;
                                final isPinned = _pinnedViolationTitle == title;
                                final count = titleCounts[title] ?? 0;

                                return ListTile(
                                  leading: Icon(
                                    isSelected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: isSelected
                                        ? colorScheme.primary
                                        : colorScheme.onSurfaceVariant,
                                    size: 20,
                                  ),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: isSelected
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                                color: isSelected
                                                    ? colorScheme.primary
                                                    : colorScheme.onSurface,
                                              ),
                                        ),
                                      ),
                                      if (isPinned) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme
                                                .secondaryContainer
                                                .withValues(alpha: 0.6),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            AppLocalizations.of(
                                              context,
                                            )!.penPinned,
                                            style: HrFont.labelSmallOf(context)
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color: colorScheme
                                                      .onSecondaryContainer,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: count > 0
                                                ? colorScheme.primaryContainer
                                                      .withValues(alpha: 0.5)
                                                : colorScheme
                                                      .surfaceContainerHighest
                                                      .withValues(alpha: 0.5),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Text(
                                            count > 0
                                                ? AppLocalizations.of(
                                                    context,
                                                  )!.penRecordedCount(count)
                                                : AppLocalizations.of(
                                                    context,
                                                  )!.penNotRecorded,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  fontWeight: count > 0
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                  color: count > 0
                                                      ? colorScheme
                                                            .onPrimaryContainer
                                                      : colorScheme
                                                            .onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  onTap: () {
                                    Navigator.pop(sheetContext);
                                    setState(() {
                                      _selectedViolationTitle = title;
                                    });
                                  },
                                );
                              },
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
                    // Header
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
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
                                        )!.penShowingAllBranchesLog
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

                    // Search + Quick Actions
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        children: [
                          TextField(
                            controller: searchController,
                            onChanged: (_) => setSheetState(() {}),
                            style: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.copyWith(),
                            decoration: InputDecoration(
                              hintText: AppLocalizations.of(
                                context,
                              )!.penSearchBranchHint,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                              ),
                              suffixIcon: searchController.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: MaterialLocalizations.of(
                                        context,
                                      ).clearButtonTooltip,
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
                                horizontal: 12,
                                vertical: 8,
                              ),
                              filled: true,
                              fillColor: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.35),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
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
                                  style: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.copyWith(),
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
                              const SizedBox(width: 8),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.select_all_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  AppLocalizations.of(context)!.selectAll,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.copyWith(),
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

                    // Branches List
                    Expanded(
                      child: filteredBranches.isEmpty
                          ? Center(
                              child: Text(
                                AppLocalizations.of(
                                  context,
                                )!.noMatchingBranches,
                                style: TextStyle(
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
                                            color: colorScheme
                                                .secondaryContainer
                                                .withValues(alpha: 0.5),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            AppLocalizations.of(
                                              context,
                                            )!.penInDefault,
                                            style: HrFont.labelSmallOf(context)
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color: colorScheme
                                                      .onSecondaryContainer,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    AppLocalizations.of(
                                      context,
                                    )!.codeLabel(branchId),
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.7),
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

                    // Bottom Action Bar
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        border: Border(
                          top: BorderSide(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                setState(() {
                                  _selectedBranchIds = Set.from(tempSelection);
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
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

  Future<void> _confirmAndDeletePenalty(
    BuildContext context,
    PenaltyEntity penalty,
  ) async {
    // TAS-605 (m3-kit C-27): showTashilDialog, text buttons.
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_forever_rounded),
        title: Text(AppLocalizations.of(context)!.penConfirmDeleteTitle),
        content: Text(
          AppLocalizations.of(context)!.penConfirmDeleteBody(penalty.title),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(AppLocalizations.of(context)!.deletePermanently),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      context.read<PenaltyBloc>().add(DeletePenaltyEvent(penalty.penaltyId));
    }
  }

  List<PenaltyEntity> _filterPenalties(List<PenaltyEntity> all) {
    return all.where((p) {
      // 1. Multi-Branch filter
      if (_selectedBranchIds.isNotEmpty &&
          !_selectedBranchIds.contains('all')) {
        final matchesBranchId =
            p.branchId != null && _selectedBranchIds.contains(p.branchId);
        final matchesBranchName =
            p.branchName != null &&
            _availableBranches.any(
              (b) =>
                  _selectedBranchIds.contains(b['id']) &&
                  b['name'] == p.branchName,
            );
        if (!matchesBranchId && !matchesBranchName) {
          return false;
        }
      }

      // 2. Status filter
      if (_selectedStatusFilter != 'all') {
        switch (_selectedStatusFilter) {
          case 'pending':
            final isPending =
                p.status == PenaltyStatus.pendingBranchesMarketing ||
                p.status == PenaltyStatus.pendingGeneralManager;
            if (!isPending) return false;
            break;
          case 'issued':
            final isIssued =
                p.status == PenaltyStatus.issued ||
                p.status == PenaltyStatus.acknowledged;
            if (!isIssued) return false;
            break;
          case 'deducted':
            if (p.status != PenaltyStatus.deducted) return false;
            break;
          case 'rejected':
            final isRejected =
                p.status == PenaltyStatus.rejectedByBranchesMarketing ||
                p.status == PenaltyStatus.rejectedByGeneralManager ||
                p.status == PenaltyStatus.cancelled;
            if (!isRejected) return false;
            break;
        }
      }

      // 3. Violation Type / Rule Item filter
      if (_selectedViolationTitle != null &&
          _selectedViolationTitle != 'all' &&
          _selectedViolationTitle!.trim().isNotEmpty) {
        final targetTitle = _selectedViolationTitle!.trim().toLowerCase();
        final penaltyTitle = p.title.trim().toLowerCase();
        if (penaltyTitle != targetTitle &&
            !penaltyTitle.contains(targetTitle) &&
            !targetTitle.contains(penaltyTitle)) {
          return false;
        }
      }

      // 4. Search query
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchTitle = p.title.toLowerCase().contains(q);
        final matchCompany = p.companyName.toLowerCase().contains(q);
        final matchBranch = (p.branchName ?? '').toLowerCase().contains(q);
        final matchDelegate = (p.targetDelegateName ?? '')
            .toLowerCase()
            .contains(q);
        final matchCreator = p.createdByName.toLowerCase().contains(q);
        final matchDesc = p.incidentDescription.toLowerCase().contains(q);
        if (!matchTitle &&
            !matchCompany &&
            !matchBranch &&
            !matchDelegate &&
            !matchCreator &&
            !matchDesc) {
          return false;
        }
      }

      // 4. Confidentiality filter:
      // If penalty is confidential, ONLY 4 roles are allowed to see it:
      // 1) Super Admin
      // 2) Technical Support
      // 3) Company Supervisor (Admin with same companyId)
      // 4) Target Delegate (if delegate is viewing)
      if (p.isConfidential && !widget.ownPenaltiesOnly) {
        final canView = _canUserViewConfidentialPenalty(
          p,
          widget.adminDelegate,
        );
        if (!canView) return false;
      }

      return true;
    }).toList();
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

  bool _isPenaltyForDelegate(PenaltyEntity p, Delegate delegate) {
    if (p.targetDelegateId != null && p.targetDelegateId!.trim().isNotEmpty) {
      final tid = p.targetDelegateId!.trim();
      if (tid == delegate.uid) return true;
      if (delegate.delegatePublicId.isNotEmpty &&
          tid == delegate.delegatePublicId)
        return true;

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

  bool get _readOnly =>
      widget.ownPenaltiesOnly ||
      widget.companyViewOnly ||
      widget.adminDelegate.role == UserRole.admin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // TAS-627: inside AdminMainScreen the FAB is drawn on the shell
    // Scaffold, so a snackbar that stays until closed floats above it.
    final Widget? fab = _readOnly
        ? null
        : FloatingActionButton.extended(
            onPressed: () async {
              final res = await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BlocProvider.value(
                    value: context.read<PenaltyBloc>(),
                    child: AdminCreatePenaltyPage(
                      adminDelegate: widget.adminDelegate,
                    ),
                  ),
                ),
              );
              if (res == true) {
                _loadData();
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: Text(AppLocalizations.of(context)!.penNewPenalty),
          );
    final shellHosted = ShellFabHost.maybeOf(context) != null;
    final scaffold = Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(
                widget.ownPenaltiesOnly
                    ? AppLocalizations.of(context)!.penMyPenalties
                    : AppLocalizations.of(context)!.violationsRecord,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              actions: [
                // TAS-50: only a super-admin edits the shared catalog.
                if (widget.adminDelegate.role == UserRole.superAdmin)
                  IconButton(
                    tooltip: AppLocalizations.of(context)!.penSettingsTooltip,
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => PenaltyRulesSettingsPage(
                            adminDelegate: widget.adminDelegate,
                          ),
                        ),
                      );
                    },
                  ),
                IconButton(
                  tooltip: AppLocalizations.of(context)!.penRefreshData,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () {
                    _loadData();
                    _loadBranchesAndPinned();
                  },
                ),
              ],
            )
          : null,
      floatingActionButton: shellHosted ? null : fab,
      body: Column(
        children: [
          // 1. Top Multi-Branch & Filter Section
          _buildFilterHeader(context, colorScheme),

          // 2. Main List Body
          Expanded(
            child: BlocConsumer<PenaltyBloc, PenaltyState>(
              listener: (context, state) {
                if (state is PenaltyActionSuccessState) {
                  showTashilSnackBar(
                    context,
                    penaltyDoneText(AppLocalizations.of(context)!, state),
                  );
                  _loadData();
                } else if (state is PenaltyActionFailedState) {
                  // TAS-365: a refused dispute decision; the list stays.
                  showTashilSnackBar(context, state.message);
                } else if (state is PenaltyErrorState) {
                  showTashilSnackBar(context, state.message);
                }
              },
              buildWhen: (_, state) => state is! PenaltyActionFailedState,
              builder: (context, state) {
                if (state is PenaltyLoadingState) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (state is PenaltyErrorState) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 54,
                            color: colorScheme.error,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            state.message,
                            style: TextStyle(color: colorScheme.error),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          // TAS-357 (C-01): retry is tonal, not Elevated.
                          FilledButton.tonalIcon(
                            onPressed: _loadData,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(AppLocalizations.of(context)!.retry),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                if (state is PenaltyLoadedState) {
                  _latestPenalties = state.penalties;
                  final filteredList = _filterPenalties(state.penalties);

                  // Statistics summary calculations
                  final totalCount = filteredList.length;
                  _currencies.ensure(state.penalties.map((p) => p.companyId));
                  final totalFines = penaltyTotalLabel(
                    filteredList,
                    _currencies.of,
                    AppLocalizations.of(context)!,
                    fallback: _currencies.of(widget.adminDelegate.companyUID),
                  );
                  final pendingCount = filteredList
                      .where(
                        (p) =>
                            p.status ==
                                PenaltyStatus.pendingBranchesMarketing ||
                            p.status == PenaltyStatus.pendingGeneralManager,
                      )
                      .length;

                  return Column(
                    children: [
                      // Statistics Summary Card
                      _buildStatsBar(
                        colorScheme,
                        totalCount,
                        totalFines,
                        pendingCount,
                      ),

                      // List of cards
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: () async {
                            _loadData();
                            await _loadBranchesAndPinned();
                            await _loadPinnedViolation();
                          },
                          child: filteredList.isEmpty
                              ? SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  child: Container(
                                    height:
                                        MediaQuery.of(context).size.height *
                                        0.45,
                                    alignment: Alignment.center,
                                    child: _buildEmptyState(theme, colorScheme),
                                  ),
                                )
                              : ListView.builder(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    8,
                                    14,
                                    85,
                                  ),
                                  itemCount: filteredList.length,
                                  itemBuilder: (context, index) {
                                    final p = filteredList[index];
                                    return M3StaggeredItem(
                                      index: index,
                                      child: _AdminPenaltyCard(
                                        penalty: p,
                                        currency: _currencies.of(p.companyId),
                                        currentDelegate: widget.adminDelegate,
                                        isReadOnly: _readOnly,
                                        onStatusChanged: (newStatus) {
                                          context.read<PenaltyBloc>().add(
                                            UpdatePenaltyStatusEvent(
                                              penaltyId: p.penaltyId,
                                              status: newStatus,
                                            ),
                                          );
                                        },
                                        onDelete: () =>
                                            _confirmAndDeletePenalty(
                                              context,
                                              p,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ),
                    ],
                  );
                }

                return const Center(child: CircularProgressIndicator());
              },
            ),
          ),
        ],
      ),
    );
    return ShellFab(fab: shellHosted ? fab : null, child: scaffold);
  }

  Widget _buildFilterHeader(BuildContext context, ColorScheme colorScheme) {
    final isPinned = _isCurrentSelectionPinned;
    final selectedCount = _selectedBranchIds.length;

    String branchLabel;
    if (selectedCount == 0) {
      branchLabel = AppLocalizations.of(context)!.allBranchesAll;
    } else if (selectedCount == 1) {
      final singleId = _selectedBranchIds.first;
      final match = _availableBranches.firstWhere(
        (b) => b['id'] == singleId,
        orElse: () => {'name': singleId},
      );
      branchLabel = match['name'] ?? singleId;
    } else {
      branchLabel = AppLocalizations.of(
        context,
      )!.selectedGroupCount(selectedCount);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Multi-Branch Selector Bar + Default Pin Action
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _isLoadingBranches
                      ? null
                      : _openMultiBranchPickerSheet,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isPinned
                            ? colorScheme.secondary
                            : colorScheme.outlineVariant.withValues(alpha: 0.6),
                        width: isPinned ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.storefront_rounded,
                          size: 20,
                          color: isPinned
                              ? colorScheme.secondary
                              : colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                branchLabel,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (isPinned)
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.penPinnedDefaultBranches,
                                  style: HrFont.labelSmallOf(context)?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.secondary,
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
              ),
              const SizedBox(width: 8),
              // Pin / Default Button
              // TAS-624: pinned = filled (primary), not pinned = outlined; the
              // state shows in shape and icon too, not only in colour.
              (isPinned ? IconButton.filled : IconButton.outlined)(
                // A new key per state: the button is rebuilt instead of keeping
                // the outlined button's selected state and colours.
                key: ValueKey('pin-branches-$isPinned'),
                isSelected: isPinned,
                tooltip: isPinned
                    ? AppLocalizations.of(context)!.unpinDefaultGroup
                    : AppLocalizations.of(context)!.penPinBranchesTooltip,
                icon: const Icon(Icons.push_pin_outlined, size: 20),
                selectedIcon: const Icon(Icons.push_pin_rounded, size: 20),
                onPressed: _togglePinCurrentBranches,
              ),
              const SizedBox(width: 8),
              // Refresh Button (زرار التحديث السريع للغرامات)
              IconButton.filledTonal(
                tooltip: AppLocalizations.of(context)!.penRefreshPenalties,
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerHigh,
                  foregroundColor: colorScheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 20),
                // TAS-959: no "refreshed" snackbar: it showed before the load
                // finished. The spinner and the error view show the result.
                onPressed: _refresh,
              ),
            ],
          ),

          // 2. Selected Branch Active Chips Row (Horizontal Scroll)
          if (_selectedBranchIds.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ..._selectedBranchIds.map((branchId) {
                    final branchObj = _availableBranches.firstWhere(
                      (b) => b['id'] == branchId,
                      orElse: () => {'name': branchId},
                    );
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      child: Chip(
                        avatar: Icon(
                          Icons.location_on_rounded,
                          size: 14,
                          color: colorScheme.primary,
                        ),
                        label: Text(
                          branchObj['name'] ?? branchId,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        deleteIcon: const Icon(Icons.close_rounded, size: 14),
                        onDeleted: () {
                          setState(() {
                            _selectedBranchIds.remove(branchId);
                          });
                        },
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 0,
                        ),
                        backgroundColor: colorScheme.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: colorScheme.primary.withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                    );
                  }),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    child: ActionChip(
                      label: Text(
                        AppLocalizations.of(context)!.showAll,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(),
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

          const SizedBox(height: 8),

          // 3. Violation Type / Rule Selector Bar + Pin Action
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _openViolationTypePickerSheet,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isCurrentViolationPinned
                            ? colorScheme.secondary
                            : (_selectedViolationTitle != null &&
                                      _selectedViolationTitle != 'all'
                                  ? colorScheme.primary
                                  : colorScheme.outlineVariant.withValues(
                                      alpha: 0.6,
                                    )),
                        width:
                            (_isCurrentViolationPinned ||
                                (_selectedViolationTitle != null &&
                                    _selectedViolationTitle != 'all'))
                            ? 1.5
                            : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.gavel_rounded,
                          size: 20,
                          color: _isCurrentViolationPinned
                              ? colorScheme.secondary
                              : (_selectedViolationTitle != null &&
                                        _selectedViolationTitle != 'all'
                                    ? colorScheme.primary
                                    : colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _selectedViolationTitle == null ||
                                        _selectedViolationTitle == 'all'
                                    ? AppLocalizations.of(
                                        context,
                                      )!.penTypeAllItems
                                    : AppLocalizations.of(
                                        context,
                                      )!.penItemLabel(
                                        '$_selectedViolationTitle',
                                      ),
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (_isCurrentViolationPinned)
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.penPinnedDefaultItem,
                                  style: HrFont.labelSmallOf(context)?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.secondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (_selectedViolationTitle != null &&
                            _selectedViolationTitle != 'all')
                          GestureDetector(
                            onTap: () =>
                                setState(() => _selectedViolationTitle = 'all'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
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
              ),
              const SizedBox(width: 8),
              // Pin Violation Button
              // TAS-624: pinned = filled (primary), not pinned = outlined; the
              // state shows in shape and icon too, not only in colour.
              (_isCurrentViolationPinned
                  ? IconButton.filled
                  : IconButton.outlined)(
                // A new key per state: the button is rebuilt instead of keeping
                // the outlined button's selected state and colours.
                key: ValueKey('pin-violation-$_isCurrentViolationPinned'),
                isSelected: _isCurrentViolationPinned,
                tooltip: _isCurrentViolationPinned
                    ? AppLocalizations.of(context)!.penUnpinDefaultItem
                    : AppLocalizations.of(context)!.penPinItemTooltip,
                icon: const Icon(Icons.push_pin_outlined, size: 20),
                selectedIcon: const Icon(Icons.push_pin_rounded, size: 20),
                onPressed: _togglePinCurrentViolation,
              ),
            ],
          ),

          const SizedBox(height: 8),

          // 4. Search Box
          TextFormField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(),
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!.penSearchHint,
              hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).clearButtonTooltip,
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              filled: true,
              fillColor: colorScheme.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // 5. Penalty Status Dropdown Menu (قائمة منسدلة لحالات الغرامات)
          _buildStatusDropdown(colorScheme),
        ],
      ),
    );
  }

  Widget _buildStatusDropdown(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _selectedStatusFilter != 'all'
              ? colorScheme.primary
              : colorScheme.outlineVariant.withValues(alpha: 0.5),
          width: _selectedStatusFilter != 'all' ? 1.5 : 1.0,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedStatusFilter,
          isExpanded: true,
          icon: Icon(
            Icons.arrow_drop_down_rounded,
            color: colorScheme.onSurfaceVariant,
          ),
          borderRadius: BorderRadius.circular(14),
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Row(
                children: [
                  Icon(
                    Icons.filter_list_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.penStatusAll,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            DropdownMenuItem(
              value: 'pending',
              child: Row(
                children: [
                  Icon(
                    Icons.hourglass_top_rounded,
                    size: 18,
                    color: HrStatusColors.of(context).warning,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.penStatusPending,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            DropdownMenuItem(
              value: 'issued',
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: HrStatusColors.of(context).success,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.penStatusIssued,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            DropdownMenuItem(
              value: 'deducted',
              child: Row(
                children: [
                  Icon(
                    Icons.paid_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.penStatusDeducted,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            DropdownMenuItem(
              value: 'rejected',
              child: Row(
                children: [
                  Icon(
                    Icons.cancel_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.penStatusRejected,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedStatusFilter = val;
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildStatsBar(
    ColorScheme colorScheme,
    int totalCount,
    String totalFines,
    int pendingCount,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return PenaltyStatsBar(
      stats: [
        PenaltyStat(
          label: l10n.penCount,
          value: '$totalCount',
          icon: Icons.receipt_long_rounded,
          color: colorScheme.primary,
          flex: 2,
        ),
        PenaltyStat(
          label: l10n.total,
          // TAS-605 (Grok note 1): the total sums every filtered penalty,
          // rejected and cancelled too, so it is a plain sum with no sign.
          value: totalFines,
          icon: Icons.monetization_on_rounded,
          color: colorScheme.onSurface,
          flex: 4,
        ),
        PenaltyStat(
          label: l10n.penAwaitingAction,
          value: '$pendingCount',
          icon: Icons.hourglass_top_rounded,
          color: pendingCount > 0
              ? colorScheme.secondary
              : colorScheme.onSurfaceVariant,
          flex: 3,
        ),
      ],
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_off_rounded,
              size: 54,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              AppLocalizations.of(context)!.penNoMatchingPenalties,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              AppLocalizations.of(context)!.penNoMatchingHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminPenaltyCard extends StatefulWidget {
  final PenaltyEntity penalty;
  final Delegate currentDelegate;
  final bool isReadOnly;
  final ValueChanged<PenaltyStatus> onStatusChanged;
  final VoidCallback? onDelete;

  /// TAS-755: the currency of the penalty's company.
  final PayrollCurrency currency;

  const _AdminPenaltyCard({
    required this.penalty,
    this.currency = PayrollCurrency.egp,
    required this.currentDelegate,
    required this.isReadOnly,
    required this.onStatusChanged,
    this.onDelete,
  });

  @override
  State<_AdminPenaltyCard> createState() => _AdminPenaltyCardState();
}

class _AdminPenaltyCardState extends State<_AdminPenaltyCard> {
  /// TAS-404: schedule action for this penalty, unless the old description
  /// already carries it (penalties saved before the fix).
  String? get _prescribedAction {
    final v = officialViolationForTitle(widget.penalty.title);
    if (v == null) return null;
    final action = scheduleActionFor(v, repeated: widget.penalty.isRepeated);
    if (action == null) return null;
    if (widget.penalty.incidentDescription.contains(action)) return null;
    return action;
  }

  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    final requiresAction =
        (widget.currentDelegate.role == UserRole.branchesMarketingManager &&
            widget.penalty.status == PenaltyStatus.pendingBranchesMarketing) ||
        ((widget.currentDelegate.role == UserRole.organizationAdmin ||
                widget.currentDelegate.role == UserRole.superAdmin ||
                widget.currentDelegate.role == UserRole.technicalSupport) &&
            widget.penalty.status == PenaltyStatus.pendingGeneralManager) ||
        (PenaltyResponsePanel.isDecider(widget.currentDelegate) &&
            widget.penalty.status == PenaltyStatus.disputed);
    _isExpanded = requiresAction;
  }

  Color _getStatusColor(ColorScheme colorScheme, PenaltyStatus status) {
    switch (status) {
      case PenaltyStatus.pendingBranchesMarketing:
        return colorScheme.secondary;
      case PenaltyStatus.rejectedByBranchesMarketing:
        return colorScheme.error;
      case PenaltyStatus.pendingGeneralManager:
        return colorScheme.secondary;
      case PenaltyStatus.rejectedByGeneralManager:
        return colorScheme.error;
      case PenaltyStatus.issued:
        return colorScheme.primary;
      case PenaltyStatus.acknowledged:
        return colorScheme.primary;
      case PenaltyStatus.deducted:
        return colorScheme.tertiary;
      case PenaltyStatus.disputed:
        return colorScheme.error;
      case PenaltyStatus.cancelled:
        return colorScheme.outline;
    }
  }

  Future<void> _callCreator(BuildContext context, PenaltyEntity penalty) async {
    await PenaltyCreatorHelper.callCreator(context, penalty);
  }

  Future<void> _editPenalty(BuildContext context, PenaltyEntity penalty) async {
    if (!canEditPenalty(penalty.status)) {
      showTashilSnackBar(context, kDisputedPenaltyEditBlockedMessage);
      return;
    }
    final res = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<PenaltyBloc>(),
          child: AdminCreatePenaltyPage(
            adminDelegate: widget.currentDelegate,
            penaltyToEdit: penalty,
          ),
        ),
      ),
    );
    if (res == true) {
      if (context.mounted) {
        context.read<PenaltyBloc>().add(
          penaltyListEventFor(widget.currentDelegate),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColor = _getStatusColor(colorScheme, widget.penalty.status);
    final dateStr = DateFormat(
      'yyyy/MM/dd HH:mm',
    ).format(widget.penalty.createdAt);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: _isExpanded
              ? colorScheme.primary.withValues(alpha: 0.45)
              : colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: InkWell(
        onTap: () => setState(() => _isExpanded = !_isExpanded),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Status badge, Company badge, Branch badge, Fine amount, Chevron
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        // Status Badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            widget.penalty.status.localizedName(
                              AppLocalizations.of(context)!,
                            ),
                            style: HrFont.labelSmallOf(context)?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                        // Company Badge
                        if (widget.penalty.companyName.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer.withValues(
                                alpha: 0.6,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              widget.penalty.companyName,
                              style: HrFont.labelSmallOf(context)?.copyWith(
                                color: colorScheme.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                        // Branch Badge (if available)
                        if (widget.penalty.branchName != null &&
                            widget.penalty.branchName!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.secondaryContainer.withValues(
                                alpha: 0.6,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.storefront_rounded,
                                  size: 11,
                                  color: colorScheme.onSecondaryContainer,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  widget.penalty.branchName!,
                                  style: HrFont.labelSmallOf(context)?.copyWith(
                                    color: colorScheme.onSecondaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        if (widget.penalty.isRepeated)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              AppLocalizations.of(context)!.penRepeated,
                              style: HrFont.labelSmallOf(context)?.copyWith(
                                color: colorScheme.onErrorContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                        if (widget.penalty.isConfidential)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.tertiaryContainer.withValues(
                                alpha: 0.5,
                              ),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: colorScheme.tertiary.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_rounded,
                                  size: 10.5,
                                  color: colorScheme.tertiary,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  AppLocalizations.of(context)!.confidential,
                                  style: HrFont.labelSmallOf(context)?.copyWith(
                                    color: colorScheme.onTertiaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Fine Amount
                  Text(
                    penaltyAmountLabel(
                      widget.penalty,
                      currency: widget.currency.label(
                        AppLocalizations.of(context)!,
                      ),
                    ),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 4),

                  // Animated Arrow
                  AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 6),

              // Title: Elegant, readable, well-proportioned font size (13.5)
              Text(
                widget.penalty.title,
                maxLines: _isExpanded ? null : 2,
                overflow: _isExpanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),

              const SizedBox(height: 4),

              // Category tag line + Target delegate
              Row(
                children: [
                  Text(
                    widget.penalty.category.localizedName(
                      AppLocalizations.of(context)!,
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (widget.penalty.targetDelegateName != null &&
                      widget.penalty.targetDelegateName!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_rounded,
                            size: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            widget.penalty.targetDelegateName!,
                            style: HrFont.labelSmallOf(context)?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),

              // Expanded Details Section
              if (_isExpanded) ...[
                const SizedBox(height: 8),
                const Divider(height: 1),
                const SizedBox(height: 8),

                if (widget.penalty.incidentDescription.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.3,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.penIncidentDetailsNotes,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.penalty.incidentDescription,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colorScheme.onSurface),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // TAS-404: the schedule action (e.g. «block all») is no longer
                // copied into the description, so it is looked up from the
                // violation title + «مكررة» and shown read-only here.
                if (_prescribedAction != null) ...[
                  Row(
                    key: const Key('penalty_details_prescribed_action'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.gavel_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${AppLocalizations.of(context)!.prescribedActionLabel}: $_prescribedAction',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],

                // Attachments / Evidence Section
                if (widget.penalty.evidenceFiles.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.attach_file_rounded,
                              size: 15,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              AppLocalizations.of(context)!.penAttachmentsCount(
                                widget.penalty.evidenceFiles.length,
                              ),
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                            ),
                            const Spacer(),
                            Text(
                              AppLocalizations.of(context)!.tapToPreview2,
                              style: HrFont.labelSmallOf(
                                context,
                              )?.copyWith(color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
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
                                  PenaltyEvidenceViewer.showEvidence(
                                    context,
                                    penalty: widget.penalty,
                                  );
                                }
                              },
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: colorScheme.surface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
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
                                                            child: SizedBox(
                                                              width: 18,
                                                              height: 18,
                                                              child: CircularProgressIndicator(
                                                                strokeWidth: 2,
                                                                color:
                                                                    colorScheme
                                                                        .primary,
                                                              ),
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
                                                      style:
                                                          HrFont.labelSmallOf(
                                                            context,
                                                          )?.copyWith(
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
                                      Positioned(
                                        top: 3,
                                        right: 3,
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: colorScheme.scrim.withValues(
                                              alpha: 0.65,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.zoom_in_rounded,
                                            size: 13,
                                            color: colorScheme.surface,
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
                  const SizedBox(height: 8),
                ] else ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.2,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.attach_file_rounded,
                          size: 13,
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.7,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          AppLocalizations.of(context)!.penNoAttachments,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Metadata Row
                Row(
                  children: [
                    Icon(
                      Icons.badge_rounded,
                      size: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    // TAS-845: the name takes all the free space up to the
                    // date (no Spacer sharing it) and ends with «…». The
                    // hand-made «اتصال» chip is gone: the card's one call
                    // button is the IconButton.filled in the action row.
                    Expanded(
                      child: Text(
                        AppLocalizations.of(
                          context,
                        )!.editorName(widget.penalty.createdByName),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      dateStr,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                // Action / Evidence Row
                Row(
                  children: [
                    if (!widget.isReadOnly &&
                        (widget.currentDelegate.role == UserRole.superAdmin ||
                            widget.currentDelegate.role ==
                                UserRole.technicalSupport ||
                            widget.currentDelegate.role ==
                                UserRole.organizationAdmin))
                      Flexible(
                        child: PopupMenuButton<PenaltyStatus>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          tooltip: AppLocalizations.of(
                            context,
                          )!.penChangeStatus,
                          onSelected: widget.onStatusChanged,
                          // TAS-365: ACKNOWLEDGED / DISPUTED are the delegate's
                          // moves (respondToPenalty); a dispute is decided below.
                          enabled:
                              widget.penalty.status != PenaltyStatus.disputed,
                          itemBuilder: (context) => PenaltyStatus.values
                              .where(
                                (st) =>
                                    st != PenaltyStatus.acknowledged &&
                                    st != PenaltyStatus.disputed,
                              )
                              .map((st) {
                                return PopupMenuItem(
                                  value: st,
                                  child: Text(
                                    st.localizedName(
                                      AppLocalizations.of(context)!,
                                    ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium?.copyWith(),
                                  ),
                                );
                              })
                              .toList(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: statusColor.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.penalty.status.localizedName(
                                      AppLocalizations.of(context)!,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: statusColor,
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.arrow_drop_down_rounded,
                                  size: 18,
                                  color: statusColor,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    const SizedBox(width: 6),

                    // Call creator action button
                    // TAS-384 (Grok note 3): every icon button on the card
                    // is the same filled primary button.
                    // TAS-845: the card's only call button. Same key / Maestro
                    // id as the company page card (TAS-622). `compact` on
                    // purpose, like the edit / delete buttons in this row.
                    tashilMaestroDevSemantics(
                      identifier: 'penalty_call_${widget.penalty.penaltyId}',
                      label: AppLocalizations.of(context)!.callAction,
                      button: true,
                      child: IconButton.filled(
                        key: ValueKey(
                          'penalty_call_${widget.penalty.penaltyId}',
                        ),
                        style: IconButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(
                          Icons.phone_forwarded_rounded,
                          size: 18,
                        ),
                        tooltip: AppLocalizations.of(
                          context,
                        )!.penCallIssuer(widget.penalty.createdByName),
                        onPressed: () => _callCreator(context, widget.penalty),
                      ),
                    ),

                    if (!widget.isReadOnly &&
                        (widget.currentDelegate.role == UserRole.superAdmin ||
                            widget.currentDelegate.role ==
                                UserRole.technicalSupport ||
                            widget.currentDelegate.role ==
                                UserRole.organizationAdmin ||
                            widget.currentDelegate.role ==
                                UserRole.branchesMarketingManager ||
                            widget.penalty.createdById ==
                                widget.currentDelegate.uid)) ...[
                      const SizedBox(width: 4),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.edit_note_rounded, size: 20),
                        tooltip: AppLocalizations.of(context)!.penEditPenalty,
                        onPressed: () => _editPenalty(context, widget.penalty),
                      ),
                    ],

                    if (!widget.isReadOnly && widget.onDelete != null) ...[
                      const SizedBox(width: 4),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                        ),
                        tooltip: AppLocalizations.of(context)!.penDeletePenalty,
                        onPressed: widget.onDelete,
                      ),
                    ],

                    const Spacer(),

                    if (widget.penalty.evidenceFiles.isNotEmpty)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => PenaltyEvidenceViewer.showEvidence(
                          context,
                          penalty: widget.penalty,
                        ),
                        icon: const Icon(Icons.attach_file_rounded, size: 15),
                        label: Text(
                          AppLocalizations.of(context)!.documentsCount(
                            widget.penalty.evidenceFiles.length,
                          ),
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(),
                        ),
                      ),
                  ],
                ),

                // TAS-365: the dispute and its decision (super admin, chain admin).
                PenaltyResponsePanel(
                  penalty: widget.penalty,
                  currentDelegate: widget.isReadOnly
                      ? null
                      : widget.currentDelegate,
                ),

                // Approvals by Branches Marketing Manager
                if (widget.currentDelegate.role ==
                        UserRole.branchesMarketingManager &&
                    widget.penalty.status ==
                        PenaltyStatus.pendingBranchesMarketing) ...[
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: colorScheme.primary,
                              foregroundColor: colorScheme.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              elevation: 0,
                            ),
                            onPressed: () {
                              final isDirectApproval =
                                  widget.penalty.fineAmount <= 1000.0;
                              final nextStatus = isDirectApproval
                                  ? PenaltyStatus.issued
                                  : PenaltyStatus.pendingGeneralManager;
                              context.read<PenaltyBloc>().add(
                                UpdatePenaltyStatusEvent(
                                  penaltyId: widget.penalty.penaltyId,
                                  status: nextStatus,
                                  reviewerName: widget.currentDelegate.fullName,
                                ),
                              );
                            },
                            icon: Icon(
                              widget.penalty.fineAmount <= 1000.0
                                  ? Icons.verified_rounded
                                  : Icons.arrow_forward_rounded,
                              size: 16,
                            ),
                            label: Text(
                              AppLocalizations.of(context)!.approveAction,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor: colorScheme.errorContainer,
                              foregroundColor: colorScheme.onErrorContainer,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              elevation: 0,
                            ),
                            onPressed: () => _showRejectionDialog(
                              context,
                              PenaltyStatus.rejectedByBranchesMarketing,
                            ),
                            icon: const Icon(Icons.cancel_rounded, size: 16),
                            label: Text(
                              AppLocalizations.of(context)!.rejectAction,
                              style: Theme.of(context).textTheme.labelLarge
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
          ),
        ),
      ),
    );
  }

  void _showRejectionDialog(BuildContext context, PenaltyStatus rejectStatus) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          AppLocalizations.of(context)!.penRejectReasonTitle,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(),
        ),
        content: TextField(
          controller: reasonController,
          maxLines: 3,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(),
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context)!.penRejectReasonHint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () {
              final reason = reasonController.text.trim();
              if (reason.isEmpty) return;
              Navigator.pop(ctx);
              context.read<PenaltyBloc>().add(
                UpdatePenaltyStatusEvent(
                  penaltyId: widget.penalty.penaltyId,
                  status: rejectStatus,
                  rejectionReason: reason,
                  reviewerName: widget.currentDelegate.fullName,
                ),
              );
            },
            child: Text(AppLocalizations.of(context)!.confirmRejection),
          ),
        ],
      ),
    );
  }
}

/// TAS-605 (Grok note 1): a penalty's amount with «−» only when payroll
/// deducts it (the same statuses as [isPayrollDeductiblePenaltyStatus]);
/// pending, rejected, disputed and cancelled ones show the plain amount.
/// [currency] is the company's label (TAS-755: `AED` / `EGP` in English).
String penaltyAmountLabel(
  PenaltyEntity penalty, {
  String currency = Money.currency,
}) => isPayrollDeductiblePenaltyStatus(penalty.status.toFirestoreString())
    ? Money.deductionEgp(penalty.fineAmount, currency: currency)
    : Money.formatEgp(penalty.fineAmount, currency: currency);
