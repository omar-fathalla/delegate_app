import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-952: organization picker of the super admin «Add New Branch» screen.
/// Names are shown through [localizeChainName]; the raw name stays the stored
/// value (`organizationName`) and the sort key, and is shown under the
/// localized one whenever the two differ, so «فتح الله (تجريبي)» and
/// «فتح الله ماركت (تجريبي)» stay distinguishable in both languages.

/// True when [query] matches the raw organization name or its localized
/// display name (case-insensitive). An empty query matches everything.
bool matchesOrgQuery(String raw, String query, AppLocalizations? l10n) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  if (raw.toLowerCase().contains(q)) return true;
  return localizeChainName(raw, l10n).toLowerCase().contains(q);
}

/// The raw name to show under the localized one, or null when the localized
/// name is the raw name already (unknown chain or same text).
String? orgRawSubtitle(String raw, AppLocalizations? l10n) {
  final clean = raw.trim();
  if (clean.isEmpty) return null;
  return localizeChainName(clean, l10n) == clean ? null : clean;
}

/// Localized organization name with the raw name under it when they differ.
class AddBranchOrgName extends StatelessWidget {
  const AddBranchOrgName({
    super.key,
    required this.rawName,
    this.style,
    this.subtitleStyle,
  });

  final String rawName;
  final TextStyle? style;
  final TextStyle? subtitleStyle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final subtitle = orgRawSubtitle(rawName, l10n);
    final title = Text(localizeChainName(rawName, l10n), style: style);
    if (subtitle == null) return title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        title,
        Text(
          subtitle,
          style:
              subtitleStyle ??
              Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

/// Content of the organization picker bottom sheet: title, search field and
/// the filtered list. [organizations] are `{'uid', 'name'}` maps (raw names).
class AddBranchOrgPickerSheet extends StatefulWidget {
  const AddBranchOrgPickerSheet({
    super.key,
    required this.organizations,
    required this.isLoading,
    required this.selectedUid,
    required this.onSelected,
    required this.onClose,
    this.scrollController,
  });

  final List<Map<String, dynamic>> organizations;
  final bool isLoading;
  final String? selectedUid;
  final void Function(String uid, String rawName) onSelected;
  final VoidCallback onClose;
  final ScrollController? scrollController;

  @override
  State<AddBranchOrgPickerSheet> createState() =>
      _AddBranchOrgPickerSheetState();
}

class _AddBranchOrgPickerSheetState extends State<AddBranchOrgPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final filtered = widget.organizations
        .where(
          (org) => matchesOrgQuery(org['name'] as String? ?? '', _query, l10n),
        )
        .toList();

    return Column(
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Row(
            children: [
              Icon(Icons.corporate_fare_rounded, color: colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.addBranchSelectOrgTitle,
                  style: GoogleFonts.cairo(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: widget.onClose,
              ),
            ],
          ),
        ),
        // Search Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: TextField(
            decoration: InputDecoration(
              hintText: l10n.addBranchSearchOrgHint,
              hintStyle: GoogleFonts.cairo(fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (val) => setState(() => _query = val),
          ),
        ),
        const SizedBox(height: 8),
        // List of Organizations
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    widget.isLoading
                        ? l10n.addBranchLoadingOrgs
                        : l10n.addBranchNoMatchingOrgs,
                    style: GoogleFonts.cairo(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  controller: widget.scrollController,
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final org = filtered[i];
                    final uid = org['uid'] as String;
                    final name = org['name'] as String;
                    final isSelected = uid == widget.selectedUid;

                    return ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colorScheme.primary.withValues(alpha: 0.15)
                              : colorScheme.surfaceContainerHighest,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.storefront_rounded,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        localizeChainName(name, l10n),
                        style: GoogleFonts.cairo(
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurface,
                        ),
                      ),
                      subtitle: switch (orgRawSubtitle(name, l10n)) {
                        final raw? => Text(raw),
                        null => null,
                      },
                      trailing: isSelected
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: colorScheme.primary,
                            )
                          : null,
                      onTap: () => widget.onSelected(uid, name),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
