import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// One column of a desktop table: the header and every cell of the column
/// share [flex] (or the fixed [width]), so they always line up.
@immutable
class DesktopTableColumn {
  const DesktopTableColumn(
    this.label, {
    this.flex = 1,
    this.width,
    this.showFrom = 0,
  });

  final String label;
  final int flex;

  /// A fixed width for controls (buttons, a switch); [flex] is ignored.
  final double? width;

  /// The narrowest table that shows this column. A narrower one drops it, so
  /// the others keep room; its value stays in the record's details.
  final double showFrom;
}

/// **Desktop table** (C-24): one record per line on a wide page, its values
/// and actions side by side. M3 has no table with actions, so it is built
/// from the colour, type, shape and spacing tokens.
///
/// The header and the rows are separate list children, so a long table stays
/// lazy; the first and the last piece round the outer corners.
abstract final class DesktopTable {
  static const headerHeight = 48.0;
  static const rowHeight = 64.0;

  /// The narrowest table that still reads on one line. Below it (a small
  /// window or large text) the page keeps its cards.
  static const minWidth = 840.0;

  static bool fits(BuildContext context, double width) =>
      width >= MediaQuery.textScalerOf(context).scale(minWidth);

  /// Sizes grow with the text, so a larger font drops columns the same way a
  /// narrower window does.
  static Widget _cells(
    List<DesktopTableColumn> columns,
    List<Widget> children,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      return Row(
        children: [
          for (final (i, c) in columns.indexed)
            if (constraints.maxWidth >= scaler.scale(c.showFrom))
              if (c.width case final width?)
                SizedBox(width: scaler.scale(width), child: _cell(children[i]))
              else
                Expanded(flex: c.flex, child: _cell(children[i])),
        ],
      );
    },
  );

  static Widget _cell(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: TashilSpacing.sm),
    child: Align(alignment: AlignmentDirectional.centerStart, child: child),
  );
}

/// The column names over a [DesktopTableRow] list.
class DesktopTableHeader extends StatelessWidget {
  const DesktopTableHeader({super.key, required this.columns});

  final List<DesktopTableColumn> columns;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: DesktopTable.headerHeight),
      padding: const EdgeInsets.symmetric(horizontal: TashilSpacing.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(TashilRadius.medium),
        ),
      ),
      child: DesktopTable._cells(columns, [
        for (final c in columns)
          Text(
            c.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ]),
    );
  }
}

/// One record: a cell per column, a tap opens its details.
class DesktopTableRow extends StatelessWidget {
  const DesktopTableRow({
    super.key,
    required this.columns,
    required this.cells,
    this.onTap,
    this.last = false,
    this.selected = false,
  }) : assert(columns.length == cells.length, 'one cell per column');

  final List<DesktopTableColumn> columns;
  final List<Widget> cells;
  final VoidCallback? onTap;

  /// Rounds the bottom of the table and drops the divider.
  final bool last;

  /// Outlined in `primary`: the record a link opened the page on.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = last
        ? const BorderRadius.vertical(
            bottom: Radius.circular(TashilRadius.medium),
          )
        : BorderRadius.zero;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: selected
            ? BorderSide(color: scheme.primary, width: 2)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: DesktopTable.rowHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TashilSpacing.sm,
                  vertical: TashilSpacing.xs,
                ),
                child: DesktopTable._cells(columns, cells),
              ),
            ),
            if (!last) const Divider(height: 1),
          ],
        ),
      ),
    );
  }
}

/// A value of a table cell on one line, with an optional second line under
/// it. Cut text shows whole in a tooltip.
class DesktopTableText extends StatelessWidget {
  const DesktopTableText(
    this.text, {
    super.key,
    this.detail,
    this.strong = false,
    this.color,
  });

  final String text;
  final String? detail;
  final bool strong;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = this.detail;
    return Tooltip(
      message: [text, ?detail].join('\n'),
      excludeFromSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            // Alone in its cell a long name may use the second line.
            maxLines: detail == null || detail.isEmpty ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style:
                (strong
                        ? theme.textTheme.titleSmall
                        : theme.textTheme.bodyMedium)
                    ?.copyWith(color: color),
          ),
          if (detail != null && detail.isNotEmpty)
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// A compact read-only state in a table cell. A long state takes two lines.
class DesktopTableLabel extends StatelessWidget {
  const DesktopTableLabel(
    this.text, {
    super.key,
    required this.container,
    required this.onContainer,
  });

  final String text;
  final Color container;
  final Color onContainer;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.symmetric(
      horizontal: TashilSpacing.sm,
      vertical: TashilSpacing.xs / 2,
    ),
    decoration: BoxDecoration(
      color: container,
      borderRadius: BorderRadius.circular(TashilRadius.small),
    ),
    child: Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(color: onContainer),
    ),
  );
}
