import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// One label / value pair in a [SummaryCard]'s bottom row.
@immutable
class SummaryFact {
  const SummaryFact({required this.label, required this.value, this.icon});

  /// Short name of the value ("الدخول"), shown small above it.
  final String label;

  /// The value itself ("11:14 م"). Wrap numbers, times and codes in
  /// `Bidi.ltr()` when they sit in Arabic text.
  final String value;

  /// Optional leading icon, drawn in `primary`.
  final IconData? icon;
}

/// **Summary card** (P-07, built from C-22 cards; TAS-387, user decision
/// 2026-11-27). A card whose content fills its width instead of stacking
/// short lines on one side:
///
/// * **Header:** a leading icon on `primary` / `onPrimary` (the card-icon
///   rule), a headline (`titleMedium`) with a subhead (`bodySmall`,
///   `onSurfaceVariant`) and optional compact status [labels] under them,
///   and on the end side one prominent value ([trailingValue],
///   `headlineSmall` in `primary`) with its caption.
/// * **Facts row:** label-over-value pairs ([facts]) sharing the full width
///   equally, under a divider.
///
/// Built only from the official [Card.filled], the text roles, the colour
/// roles and the spacing tokens; no hand-picked colours or sizes. Use it for
/// records the person scans in a list: an attendance session, a leave
/// request, a task, a penalty.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.labels = const [],
    this.titleMaxLines = 1,
    this.subtitleMaxLines = 1,
    this.trailingValue,
    this.trailingCaption,
    this.trailingIcon,
    this.trailingMuted = false,
    this.facts = const [],
    this.onTap,
    this.action,
    this.leading,
    this.selected = false,
    this.status,
    this.footer,
    this.divided = true,
    this.factsStacked = false,
    this.margin = const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Compact status labels under the subtitle (see [SummaryLabel]).
  final List<Widget> labels;

  /// The one number that matters most ("01:35", "5,000 ج.م").
  /// Lines the title may wrap to before it is cut (a long company name).
  final int titleMaxLines;
  final int subtitleMaxLines;
  final String? trailingValue;
  final String? trailingCaption;
  final IconData? trailingIcon;

  /// Shows [trailingValue] in `onSurfaceVariant` (not started, zero).
  final bool trailingMuted;

  final List<SummaryFact> facts;
  final VoidCallback? onTap;

  /// Optional item menu at the very end of the header (C-24 `MenuAnchor`
  /// with an `IconButton`), for actions on the record.
  final Widget? action;

  /// Replaces the icon circle (a small thumbnail of the record's photo).
  final Widget? leading;

  /// The record open in the detail pane of a list-detail layout (TAS-640).
  /// Fills the card with `secondaryContainer` (a colour role, no alpha) and
  /// tells screen readers it is selected.
  final bool selected;

  /// The record's one status ([SummaryLabel]) at the end of the header
  /// (TAS-1130). With large text it moves under the subtitle, so it never
  /// squeezes the title.
  final Widget? status;

  /// Content under the facts: a reason line, the record's buttons.
  final Widget? footer;

  /// False: no line above the facts, and with large text the facts wrap two
  /// to a row instead of being cut (TAS-1130).
  final bool divided;

  /// One fact per line: values too long to share a row, such as
  /// "09:40 ص - 05:00 م" (TAS-1130).
  final bool factsStacked;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    final labels = [if (largeText) ?status, ...this.labels];

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading ??
            Container(
              padding: const EdgeInsets.all(TashilSpacing.sm),
              decoration: BoxDecoration(
                color: cs.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: cs.onPrimary),
            ),
        const SizedBox(width: TashilSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: selected
                    ? tt.titleMedium?.copyWith(color: cs.onSecondaryContainer)
                    : tt.titleMedium,
                maxLines: titleMaxLines,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Text(
                  subtitle!,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  maxLines: subtitleMaxLines,
                  overflow: TextOverflow.ellipsis,
                ),
              if (labels.isNotEmpty) ...[
                const SizedBox(height: TashilSpacing.xs),
                Wrap(
                  spacing: TashilSpacing.sm,
                  runSpacing: TashilSpacing.xs,
                  children: labels,
                ),
              ],
            ],
          ),
        ),
        if (trailingValue != null) ...[
          const SizedBox(width: TashilSpacing.md),
          // TAS-575: the value never takes more than its share of the row,
          // so a long value cannot squeeze the title and labels to one letter.
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Shrinks instead of being cut: half an amount reads as
                // another amount (TAS-1176).
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    trailingValue!,
                    key: const Key('summary_card_trailing_value'),
                    maxLines: 1,
                    style: tt.headlineSmall?.copyWith(
                      color: trailingMuted ? cs.onSurfaceVariant : cs.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (trailingCaption != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (trailingIcon != null) ...[
                        Icon(
                          trailingIcon,
                          size: 14,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: TashilSpacing.xs),
                      ],
                      Flexible(
                        child: Text(
                          trailingCaption!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
        if (status != null && !largeText) ...[
          const SizedBox(width: TashilSpacing.sm),
          status!,
        ],
        ?action,
      ],
    );

    Widget factBody(SummaryFact f) => Row(
      children: [
        if (f.icon != null) ...[
          Icon(f.icon, size: 20, color: cs.primary),
          const SizedBox(width: TashilSpacing.sm),
        ],
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                f.label,
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                f.value,
                style: tt.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
    Widget fact(SummaryFact f) => Expanded(child: factBody(f));

    final card = Card.filled(
      margin: margin,
      color: selected ? cs.secondaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(TashilSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              if (facts.isNotEmpty) ...[
                if (divided)
                  const Divider(height: TashilSpacing.xl)
                else
                  const SizedBox(height: TashilSpacing.md),
                if (factsStacked)
                  for (final (i, f) in facts.indexed) ...[
                    if (i > 0) const SizedBox(height: TashilSpacing.sm),
                    factBody(f),
                  ]
                else if (!divided && largeText)
                  LayoutBuilder(
                    builder: (context, box) => Wrap(
                      runSpacing: TashilSpacing.sm,
                      children: [
                        for (final f in facts)
                          SizedBox(width: box.maxWidth / 2, child: factBody(f)),
                      ],
                    ),
                  )
                else
                  Row(children: [for (final f in facts) fact(f)]),
              ],
              if (footer != null) ...[
                const SizedBox(height: TashilSpacing.md),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
    return selected ? Semantics(selected: true, child: card) : card;
  }
}

/// Compact read-only status label for a [SummaryCard] (a container role with
/// its `on` colour, never a tinted card or an alpha border).
class SummaryLabel extends StatelessWidget {
  const SummaryLabel(
    this.text, {
    super.key,
    required this.container,
    required this.onContainer,
  });

  final String text;
  final Color container;
  final Color onContainer;

  @override
  Widget build(BuildContext context) {
    return Container(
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
        maxLines: 1, // TAS-575: never one letter per line on a narrow card
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: onContainer),
      ),
    );
  }
}
