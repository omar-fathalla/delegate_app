import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Body of the "select organization" bottom sheet shown at login when a
/// person is registered in more than one organization (TAS-296).
///
/// A smotchi delegate can be linked to ~39 chains. The old sheet put every
/// card in a plain [Column], so anything below the screen edge was cut off
/// and could never be reached. Here the header stays fixed and the cards
/// scroll inside a height-capped list.
class OrganizationSelectorSheet extends StatelessWidget {
  const OrganizationSelectorSheet({
    super.key,
    required this.header,
    required this.itemCount,
    required this.itemBuilder,
    this.maxHeightFactor = 0.9,
  });

  /// Fixed widgets above the list (title, subtitle).
  ///
  /// TAS-438: no drag handle. The sheet is mandatory (`isDismissible: false`,
  /// `enableDrag: false`): a handle would invite a drag that does nothing,
  /// and `showDragHandle: true` would make the handle itself close it.
  final List<Widget> header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Share of the screen height the sheet may take at most.
  final double maxHeightFactor;

  static const listKey = ValueKey('organization-selector-list');

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = (media.size.height - media.padding.top) * maxHeightFactor;

    // TAS-438: background and top corners come from `bottomSheetTheme` (the
    // callers no longer pass a transparent background). The height cap and
    // padding stay here: they keep the 39-chain list scrollable (TAS-296).
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.xl,
          TashilSpacing.xl,
          TashilSpacing.xl,
          0,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...header,
            Flexible(
              child: Scrollbar(
                child: ListView.builder(
                  key: listKey,
                  shrinkWrap: true,
                  padding: EdgeInsetsDirectional.only(
                    bottom: TashilSpacing.xxl + media.padding.bottom,
                  ),
                  itemCount: itemCount,
                  itemBuilder: itemBuilder,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One organization in [OrganizationSelectorSheet] (TAS-438), shared by the
/// delegate login and the HR web login.
///
/// `Card.filled` from the theme; the icon square is `primary` / `onPrimary`
/// (TAS-384: icons on cards are never `primaryContainer`). The caller owns
/// [onTap] (close the sheet, then dispatch the selection).
class OrganizationCard extends StatelessWidget {
  const OrganizationCard({
    super.key,
    required this.organizationName,
    required this.companyName,
    required this.onTap,
  });

  final String organizationName;
  final String companyName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card.filled(
      margin: const EdgeInsetsDirectional.only(bottom: TashilSpacing.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(TashilRadius.medium),
                ),
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(TashilSpacing.sm),
                  child: Icon(
                    Icons.business_rounded,
                    color: colorScheme.onPrimary,
                  ),
                ),
              ),
              const SizedBox(width: TashilSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // TAS-881: known chains follow the app language; the
                    // caller still gets the raw name back on tap.
                    Text(
                      localizeChainName(
                        organizationName,
                        AppLocalizations.of(context),
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                    if (companyName.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        companyName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Organizations sorted by name, so a long list is easy to scan (TAS-296).
/// Display order only; the caller's list is not changed.
List<T> sortedByOrganizationName<T>(List<T> items, String Function(T) name) =>
    [...items]..sort((a, b) => name(a).trim().compareTo(name(b).trim()));
