import 'package:delegate_app/core/firestore/chunked_batch.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:delegate_app/features/penalties/data/datasources/official_penalty_rules_seeder.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-866: search matches the stored title, the Arabic category name and the
/// category name in the app language, so «Theft» and «سرقة» find the same item.
bool penaltyRuleMatchesQuery(
  PenaltyRuleModel rule,
  String query,
  AppLocalizations l10n,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return rule.title.toLowerCase().contains(q) ||
      rule.category.displayName.toLowerCase().contains(q) ||
      rule.category.localizedName(l10n).toLowerCase().contains(q);
}

class PenaltyRulesSettingsPage extends StatefulWidget {
  final Delegate adminDelegate;

  /// Injected in tests; defaults to [FirebaseFirestore.instance].
  final FirebaseFirestore? firestore;

  const PenaltyRulesSettingsPage({
    super.key,
    required this.adminDelegate,
    this.firestore,
  });

  @override
  State<PenaltyRulesSettingsPage> createState() =>
      _PenaltyRulesSettingsPageState();
}

class _PenaltyRulesSettingsPageState extends State<PenaltyRulesSettingsPage> {
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _rulesSubscription;

  List<PenaltyRuleModel> _rules = [];
  bool _isLoading = true;

  /// TAS-880: the page seeds an empty `penalty_rules` by itself once only.
  bool _autoSeedAttempted = false;

  /// TAS-880: an import is running; keep the spinner until it ends.
  bool _isSeeding = false;

  /// TAS-880: the server was asked once after an empty cache snapshot.
  bool _serverProbed = false;

  /// TAS-880: the first import failed; the page shows it with a retry button
  /// instead of writing again by itself.
  Object? _seedError;
  String _selectedFilter = 'all'; // 'all', 'confidential', 'public'
  String _searchQuery = '';

  FirebaseFirestore get _fs => widget.firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _rulesRef =>
      _fs.collection('penalty_rules');

  @override
  void initState() {
    super.initState();
    _startRealtimeListener();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _rulesSubscription?.cancel();
    super.dispose();
  }

  void _startRealtimeListener() {
    _rulesSubscription?.cancel();
    // TAS-880: metadata changes are needed so an empty cache snapshot is
    // followed by the server's answer even when both are empty.
    _rulesSubscription = _rulesRef
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (snapshot.docs.isEmpty) {
              if (shouldAutoSeedPenaltyRules(
                snapshotIsEmpty: true,
                snapshotIsFromCache: snapshot.metadata.isFromCache,
                alreadyAttempted: _autoSeedAttempted,
              )) {
                _autoSeedAttempted = true;
                _runSeed();
                return;
              }
              // An empty cache does not mean the server is empty: wait for the
              // server's snapshot, and ask it once so an offline page ends on the
              // retry state instead of a spinner.
              if (snapshot.metadata.isFromCache) {
                _probeServerOnce();
                return;
              }
              if (_isSeeding) return;
              if (mounted) {
                setState(() {
                  _rules = [];
                  _isLoading = false;
                });
              }
              return;
            }

            // Metadata-only events (pending write confirmed, cache to server) do
            // not change the list.
            if (!_isLoading && snapshot.docChanges.isEmpty) return;

            // TAS-930: same order as the catalog and the record-violation sheet.
            final list = sortPenaltyRules(
              snapshot.docs.map((doc) => PenaltyRuleModel.fromFirestore(doc)),
            );

            if (mounted) {
              setState(() {
                _rules = list;
                _seedError = null;
                _isLoading = false;
              });
            }
          },
          onError: (e) {
            debugPrint('Error listening to penalty rules: $e');
            if (mounted) {
              setState(() {
                _isLoading = false;
              });
            }
          },
        );
  }

  // TAS-866: stored data, not UI text. Stays Arabic in every language.
  String get _seedCreatedBy => widget.adminDelegate.fullName.isNotEmpty
      ? widget.adminDelegate.fullName
      : 'النظام الافتراضي';

  /// TAS-880: first import into an empty collection (automatic once, then only
  /// from the retry button). A failure stops the spinner and shows the error.
  Future<void> _runSeed() async {
    _isSeeding = true;
    try {
      await seedMissingOfficialPenaltyRules(_fs, createdBy: _seedCreatedBy);
      // The listener gets the server snapshot with the items next.
      _isSeeding = false;
    } catch (e) {
      _isSeeding = false;
      debugPrint('Error seeding penalty rules: $e');
      if (!mounted) return;
      setState(() {
        _seedError = e;
        _isLoading = false;
      });
    }
  }

  Future<void> _probeServerOnce() async {
    if (_serverProbed) return;
    _serverProbed = true;
    try {
      await _rulesRef.limit(1).get(const GetOptions(source: Source.server));
      // Reached the server: its snapshot follows through the listener.
    } catch (e) {
      debugPrint('Penalty rules: server unreachable with an empty cache: $e');
      if (!mounted || _rules.isNotEmpty || _isSeeding) return;
      setState(() {
        _seedError = e;
        _isLoading = false;
      });
    }
  }

  Future<void> _retrySeed() async {
    setState(() {
      _seedError = null;
      _isLoading = true;
    });
    await _runSeed();
  }

  /// TAS-880: the sync button adds only the missing official items and says
  /// how many, or shows the error. Edited items are never overwritten.
  Future<void> _syncOfficialSchedule() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    try {
      final added = await seedMissingOfficialPenaltyRules(
        _fs,
        createdBy: _seedCreatedBy,
      );
      showTashilSnackBarOn(
        messenger,
        added == 0
            ? l10n.prsSyncNothingMissingSnack
            : l10n.prsSyncAddedSnack(added),
      );
    } catch (e) {
      showTashilSnackBarOn(messenger, l10n.prsSyncError('$e'));
    }
  }

  Future<void> _toggleConfidentiality(
    PenaltyRuleModel rule,
    bool newValue,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    try {
      HapticFeedback.mediumImpact();
      await _rulesRef.doc(rule.id).update({
        'isConfidential': newValue,
        'updatedAt': Timestamp.now(),
      });

      // Synchronize all existing penalties in Firestore matching this rule's title
      try {
        final fs = _fs;
        final penaltiesSnap = await penaltiesWithTitle(
          fs,
          rule.title,
          companyUID: widget.adminDelegate.companyUID,
        ).get();
        await commitInChunks(fs, penaltiesSnap.docs, (b, doc) {
          b.update(doc.reference, {
            'isConfidential': newValue,
            'updatedAt': Timestamp.now(),
          });
        });
      } catch (err) {
        debugPrint('Error syncing penalties on confidentiality toggle: $err');
      }

      if (!mounted) return;
      showTashilSnackBarOn(
        messenger,
        newValue
            ? l10n.prsRestrictedSnack(rule.title)
            : l10n.prsUnrestrictedSnack(rule.title),
      );
    } catch (e) {
      if (!mounted) return;
      showTashilSnackBarOn(messenger, l10n.prsToggleError('$e'));
    }
  }

  Future<void> _showAddEditRuleDialog({PenaltyRuleModel? ruleToEdit}) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isEditing = ruleToEdit != null;
    final titleController = TextEditingController(
      text: ruleToEdit?.title ?? '',
    );
    final fineController = TextEditingController(
      text: ruleToEdit != null ? ruleToEdit.defaultFine.toStringAsFixed(0) : '',
    );
    final repeatedFineController = TextEditingController(
      text: ruleToEdit?.repeatedFine != null
          ? ruleToEdit!.repeatedFine!.toStringAsFixed(0)
          : '',
    );
    bool isConfidential = ruleToEdit?.isConfidential ?? false;
    ViolationCategory selectedCategory =
        ruleToEdit?.category ?? ViolationCategory.protocolBreach;
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final theme = Theme.of(context);
            final colorScheme = theme.colorScheme;

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              // TAS-931: a narrower side margin than the default 40dp, so the
              // amount labels fit on a 360dp phone.
              insetPadding: const EdgeInsets.symmetric(
                horizontal: TashilSpacing.lg,
                vertical: TashilSpacing.xl,
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isConfidential
                          ? colorScheme.tertiaryContainer
                          : colorScheme.primaryContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isEditing ? Icons.edit_rounded : Icons.add_circle_rounded,
                      color: isConfidential
                          ? colorScheme.onTertiaryContainer
                          : colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      isEditing ? l10n.prsEditRuleTitle : l10n.prsAddRuleTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.prsFormSection,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: titleController,
                        decoration: InputDecoration(
                          labelText: l10n.prsNameLabel,
                          hintText: l10n.prsNameHint,
                          prefixIcon: const Icon(Icons.gavel_rounded),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return l10n.prsNameRequired;
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      // TAS-931: the two amounts sit one under the other, so
                      // their labels and error messages are never cut.
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: fineController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              // TAS-931: wraps to a second line with a
                              // large font instead of being cut.
                              label: Text(l10n.prsFirstFineLabel, maxLines: 2),
                              // TAS-767: shared rules, no currency word.
                              prefixIcon: const Icon(
                                Icons.attach_money_rounded,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return l10n.prsRequired;
                              }
                              final val = double.tryParse(value);
                              if (val == null || val <= 0) {
                                return l10n.prsInvalidAmount;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: TashilSpacing.md),
                          TextFormField(
                            controller: repeatedFineController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              // TAS-931: wraps to a second line with a
                              // large font instead of being cut.
                              label: Text(l10n.prsRepeatFineLabel, maxLines: 2),
                              prefixIcon: const Icon(Icons.repeat_rounded),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<ViolationCategory>(
                        initialValue: selectedCategory,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.prsCategoryLabel,
                          prefixIcon: const Icon(Icons.category_rounded),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: ViolationCategory.values.map((cat) {
                          return DropdownMenuItem(
                            value: cat,
                            child: Text(
                              cat.localizedName(l10n),
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() {
                              selectedCategory = val;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isConfidential
                              ? colorScheme.tertiaryContainer.withValues(
                                  alpha: 0.25,
                                )
                              : colorScheme.surfaceContainerHighest.withValues(
                                  alpha: 0.3,
                                ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isConfidential
                                ? colorScheme.tertiary.withValues(alpha: 0.4)
                                : colorScheme.outlineVariant,
                          ),
                        ),
                        // TAS-866: own Material so the coloured box above does
                        // not hide the tile's ink (debug assertion).
                        child: Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: Row(
                              children: [
                                Icon(
                                  isConfidential
                                      ? Icons.lock_rounded
                                      : Icons.public_rounded,
                                  size: 20,
                                  color: isConfidential
                                      ? colorScheme.tertiary
                                      : colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    l10n.prsConfidentialRule,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Text(
                              l10n.prsConfidentialSwitchHint,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isConfidential
                                    ? colorScheme.tertiary
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                            value: isConfidential,
                            activeTrackColor: colorScheme.tertiaryContainer,
                            activeThumbColor: colorScheme.tertiary,
                            onChanged: (val) {
                              setDialogState(() {
                                isConfidential = val;
                              });
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.cancel),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;

                    final title = titleController.text.trim();
                    final defaultFine = double.parse(
                      fineController.text.trim(),
                    );
                    final repeatedText = repeatedFineController.text.trim();
                    final double? repeatedFine = repeatedText.isNotEmpty
                        ? double.tryParse(repeatedText)
                        : null;

                    Navigator.of(dialogContext).pop();

                    try {
                      if (isEditing) {
                        await _rulesRef.doc(ruleToEdit.id).update({
                          'title': title,
                          'defaultFine': defaultFine,
                          'repeatedFine': repeatedFine,
                          // TAS-827: an unknown (newer) type stays as stored.
                          'category': ViolationCategory.storedValue(
                            selectedCategory,
                            ruleToEdit.categoryRaw,
                          ),
                          'isConfidential': isConfidential,
                          'updatedAt': Timestamp.now(),
                        });

                        // Synchronize penalties matching old or new title
                        try {
                          final fs = _fs;
                          final penaltiesSnap = await penaltiesWithTitle(
                            fs,
                            ruleToEdit.title,
                            companyUID: widget.adminDelegate.companyUID,
                          ).get();
                          await commitInChunks(fs, penaltiesSnap.docs, (
                            b,
                            doc,
                          ) {
                            b.update(doc.reference, {
                              'isConfidential': isConfidential,
                              if (title != ruleToEdit.title) 'title': title,
                              'updatedAt': Timestamp.now(),
                            });
                          });
                        } catch (err) {
                          debugPrint(
                            'Error syncing penalties on rule edit: $err',
                          );
                        }
                      } else {
                        final newDoc = _rulesRef.doc();
                        final newRule = PenaltyRuleModel(
                          id: newDoc.id,
                          title: title,
                          defaultFine: defaultFine,
                          repeatedFine: repeatedFine,
                          isConfidential: isConfidential,
                          category: selectedCategory,
                          createdAt: DateTime.now(),
                          updatedAt: DateTime.now(),
                          // TAS-866: stored data, stays Arabic in every language.
                          createdBy: widget.adminDelegate.fullName.isNotEmpty
                              ? widget.adminDelegate.fullName
                              : 'سوبر أدمن',
                        );
                        await newDoc.set(newRule.toJson());
                      }

                      showTashilSnackBarOn(
                        messenger,
                        isEditing ? l10n.prsUpdatedSnack : l10n.prsAddedSnack,
                      );
                    } catch (e) {
                      showTashilSnackBarOn(messenger, l10n.prsSaveError('$e'));
                    }
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: Text(
                    isEditing ? l10n.prsSaveChanges : l10n.prsAddRuleButton,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDeleteRule(PenaltyRuleModel rule) async {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_rounded, color: colorScheme.error, size: 28),
            const SizedBox(width: 8),
            // TAS-931: the title wraps instead of overflowing on a phone.
            Expanded(
              child: Text(
                l10n.prsDeleteConfirmTitle,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(l10n.prsDeleteConfirmBody(rule.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _rulesRef.doc(rule.id).delete();
        if (!mounted) return;
        showTashilSnackBar(context, l10n.prsDeletedSnack);
      } catch (e) {
        if (!mounted) return;
        showTashilSnackBar(context, l10n.prsDeleteError('$e'));
      }
    }
  }

  List<PenaltyRuleModel> _filteredRules(AppLocalizations l10n) {
    return _rules.where((r) {
      if (_selectedFilter == 'confidential' && !r.isConfidential) {
        return false;
      }
      if (_selectedFilter == 'public' && r.isConfidential) {
        return false;
      }
      return penaltyRuleMatchesQuery(r, _searchQuery, l10n);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final filtered = _filteredRules(l10n);

    final totalCount = _rules.length;
    final confidentialCount = _rules.where((r) => r.isConfidential).length;
    final publicCount = totalCount - confidentialCount;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.prsPageTitle,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14.5,
                letterSpacing: -0.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              l10n.prsPageSubtitle,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.prsSyncTitle,
            icon: const Icon(Icons.sync_rounded),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(l10n.prsSyncTitle),
                  content: Text(
                    l10n.prsSyncBody(officialViolationsSchedule.length),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(l10n.cancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(l10n.prsSyncAction),
                    ),
                  ],
                ),
              );
              if (confirm == true && context.mounted) {
                await _syncOfficialSchedule();
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddEditRuleDialog(),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.prsAddFab),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _seedError != null && _rules.isEmpty
          ? _buildSeedErrorState(context, colorScheme)
          : Column(
              children: [
                // 1. Stats Bar
                _buildStatsHeader(
                  context,
                  colorScheme,
                  totalCount,
                  confidentialCount,
                  publicCount,
                ),

                // 2. Search & Filter Bar
                _buildSearchAndFilters(context, colorScheme),

                // 3. Main Rules List
                Expanded(
                  child: filtered.isEmpty
                      ? _buildEmptyState(context, colorScheme)
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final rule = filtered[index];
                            return _buildRuleCard(
                              context,
                              rule,
                              colorScheme,
                              theme,
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildStatsHeader(
    BuildContext context,
    ColorScheme colorScheme,
    int total,
    int confidential,
    int public,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          _buildStatPill(
            context: context,
            title: l10n.prsStatTotal,
            count: total,
            icon: Icons.format_list_numbered_rounded,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 8),
          _buildStatPill(
            context: context,
            title: l10n.prsConfidentialShort,
            count: confidential,
            icon: Icons.lock_rounded,
            color: colorScheme.tertiary,
          ),
          const SizedBox(width: 8),
          _buildStatPill(
            context: context,
            title: l10n.prsPublicShort,
            count: public,
            icon: Icons.public_rounded,
            color: colorScheme.secondary,
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill({
    required BuildContext context,
    required String title,
    required int count,
    required IconData icon,
    required Color color,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
                color: colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchAndFilters(BuildContext context, ColorScheme colorScheme) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: [
          // Search Field
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: l10n.prsSearchHint,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: l10n.clear,
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        setState(() {
                          _searchController.clear();
                          _searchQuery = '';
                        });
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              filled: true,
              fillColor: colorScheme.surface,
            ),
            onChanged: (val) {
              setState(() {
                _searchQuery = val.trim();
              });
            },
          ),
          const SizedBox(height: 8),

          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: Text(l10n.all),
                  selected: _selectedFilter == 'all',
                  onSelected: (val) {
                    setState(() => _selectedFilter = 'all');
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  avatar: Icon(
                    Icons.lock_rounded,
                    size: 16,
                    color: colorScheme.tertiary,
                  ),
                  label: Text(l10n.prsFilterConfidential),
                  selected: _selectedFilter == 'confidential',
                  selectedColor: colorScheme.tertiaryContainer,
                  onSelected: (val) {
                    setState(() => _selectedFilter = 'confidential');
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  avatar: Icon(
                    Icons.public_rounded,
                    size: 16,
                    color: colorScheme.secondary,
                  ),
                  label: Text(l10n.prsPublicShort),
                  selected: _selectedFilter == 'public',
                  selectedColor: colorScheme.secondaryContainer,
                  onSelected: (val) {
                    setState(() => _selectedFilter = 'public');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showConfidentialityExplanation(
    BuildContext context,
    bool isConfidential,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        icon: Icon(
          isConfidential ? Icons.lock_rounded : Icons.public_rounded,
          color: isConfidential ? colorScheme.tertiary : colorScheme.secondary,
          size: 36,
        ),
        title: Text(
          isConfidential ? l10n.prsConfidentialRule : l10n.prsPublicRule,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          textAlign: TextAlign.center,
        ),
        content: Text(
          isConfidential ? l10n.prsConfidentialExplain : l10n.prsPublicExplain,
          style: const TextStyle(fontSize: 14, height: 1.5),
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.prsGotIt),
          ),
        ],
      ),
    );
  }

  Widget _buildRuleCard(
    BuildContext context,
    PenaltyRuleModel rule,
    ColorScheme colorScheme,
    ThemeData theme,
  ) {
    final isConfidential = rule.isConfidential;
    final l10n = AppLocalizations.of(context)!;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isConfidential
              ? colorScheme.tertiary.withValues(alpha: 0.45)
              : colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: isConfidential ? 1.2 : 0.8,
        ),
      ),
      color: isConfidential
          ? colorScheme.tertiaryContainer.withValues(alpha: 0.10)
          : colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 9.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Row: Category badge + Compact Confidential status chip + Switch + Edit/Delete
            Row(
              children: [
                // TAS-931: the two chips wrap to a second line when the
                // category is long, so the switch and the edit/delete buttons
                // always stay on the card.
                Expanded(
                  child: Wrap(
                    spacing: TashilSpacing.sm,
                    runSpacing: TashilSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Category Chip
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isConfidential
                              ? colorScheme.tertiaryContainer.withValues(
                                  alpha: 0.7,
                                )
                              : colorScheme.primaryContainer.withValues(
                                  alpha: 0.5,
                                ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          rule.category.localizedName(l10n),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: isConfidential
                                ? colorScheme.onTertiaryContainer
                                : colorScheme.primary,
                          ),
                        ),
                      ),

                      // Confidential / Public indicator chip (Tap to view details)
                      Tooltip(
                        message: isConfidential
                            ? l10n.prsConfidentialTooltip
                            : l10n.prsPublicTooltip,
                        child: InkWell(
                          onTap: () => _showConfidentialityExplanation(
                            context,
                            isConfidential,
                          ),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isConfidential
                                  ? colorScheme.tertiary.withValues(alpha: 0.12)
                                  : colorScheme.outlineVariant.withValues(
                                      alpha: 0.25,
                                    ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isConfidential
                                      ? Icons.lock_rounded
                                      : Icons.lock_open_rounded,
                                  size: 13,
                                  color: isConfidential
                                      ? colorScheme.tertiary
                                      : colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  isConfidential
                                      ? l10n.prsConfidentialShort
                                      : l10n.prsPublicShort,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: isConfidential
                                        ? colorScheme.tertiary
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: TashilSpacing.sm),

                // Confidentiality Toggle Switch
                Tooltip(
                  message: isConfidential
                      ? l10n.prsMakePublicTooltip
                      : l10n.prsMakeConfidentialTooltip,
                  child: Transform.scale(
                    scale: 0.72,
                    child: Switch.adaptive(
                      value: isConfidential,
                      activeTrackColor: colorScheme.tertiaryContainer,
                      activeThumbColor: colorScheme.tertiary,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (newVal) =>
                          _toggleConfidentiality(rule, newVal),
                    ),
                  ),
                ),

                // Edit Button
                IconButton(
                  tooltip: l10n.prsEditTooltip,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  onPressed: () => _showAddEditRuleDialog(ruleToEdit: rule),
                ),
                const SizedBox(width: 2),

                // Delete Button
                IconButton(
                  tooltip: l10n.delete,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: colorScheme.error,
                  ),
                  onPressed: () => _confirmDeleteRule(rule),
                ),
              ],
            ),
            const SizedBox(height: 5),

            // Title
            Text(
              rule.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 14.5,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 6),

            // Amounts Row using Icons instead of long redundant text
            Row(
              children: [
                Tooltip(
                  message: l10n.prsFirstFineTooltip,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.payments_rounded,
                          size: 14,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          // TAS-767: shared by every company, no currency word.
                          rule.defaultFine.toStringAsFixed(0),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (rule.repeatedFine != null) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: l10n.prsRepeatFineTooltip,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer.withValues(
                          alpha: 0.35,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colorScheme.secondary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.replay_rounded,
                            size: 14,
                            color: colorScheme.secondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            rule.repeatedFine!.toStringAsFixed(0),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// TAS-880: empty collection and the first import failed.
  Widget _buildSeedErrorState(BuildContext context, ColorScheme colorScheme) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off_rounded, size: 54, color: colorScheme.error),
            const SizedBox(height: TashilSpacing.md),
            Text(
              l10n.prsSeedErrorTitle,
              textAlign: TextAlign.center,
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: TashilSpacing.sm),
            Text(
              l10n.prsSeedErrorBody,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: TashilSpacing.lg),
            FilledButton.tonalIcon(
              onPressed: _retrySeed,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme colorScheme) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 54,
              color: colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.prsEmptyTitle,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.prsEmptyBody,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
