import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Desktop web pieces of «إضافة مندوب لمنظمة جديدة» (MD3 Model 1).
///
/// Only [AddDelegateFormScreen] uses these, and only when
/// [AddDelegateDesktopBreakpoints.useDesktop] is true (web, wider than the
/// HR shell's mobile breakpoint). The mobile app keeps its original layout.
class AddDelegateDesktopBreakpoints {
  AddDelegateDesktopBreakpoints._();

  /// Same cut as the HR shell: at or below this the web shows the app layout.
  static const double shellWide = 768;

  /// Two columns (form + sticky summary) from here.
  static const double twoColumns = 1024;

  /// Two columns inside the web HR shell (TAS-140). This is the width of the
  /// shell's content area, which already excludes the side navigation.
  static const double twoColumnsInShell = 880;

  /// The side navigation is expanded from here; below it is the rail.
  static const double expandedNav = 1200;

  static bool useDesktop({required bool isWeb, required double width}) =>
      isWeb && width > shellWide;
}

/// Content card used for every form section on desktop.
class AddDelegateSectionCard extends StatelessWidget {
  const AddDelegateSectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 22, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

/// One of the three image slots, laid out side by side on desktop.
class AddDelegateImageSlot extends StatelessWidget {
  const AddDelegateImageSlot({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.image,
    required this.onPick,
    required this.onRemove,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  /// Preview of the picked file, or null when nothing is picked yet.
  final ImageProvider? image;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final has = image != null;
    return Material(
      color: has ? cs.surfaceContainerLow : cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: has ? cs.primary.withValues(alpha: 0.5) : cs.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPick,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
          child: Column(
            children: [
              SizedBox(
                height: 72,
                child: has
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: _preview(cs),
                      )
                    : Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          size: 28,
                          color: cs.onSecondaryContainer,
                        ),
                      ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              if (has)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: cs.error,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onRemove,
                  icon: const Icon(Symbols.close_rounded, size: 18),
                  label: Text(AppLocalizations.of(context)!.delete),
                )
              else
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onPick,
                  icon: const Icon(
                    Symbols.add_photo_alternate_rounded,
                    size: 18,
                  ),
                  label: Text(AppLocalizations.of(context)!.editDlgChoose),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview(ColorScheme cs) {
    return Image(
      image: image!,
      width: 96,
      height: 72,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        width: 72,
        height: 72,
        color: cs.secondaryContainer,
        child: Icon(
          Symbols.check_circle_rounded,
          color: cs.onSecondaryContainer,
        ),
      ),
    );
  }
}

/// A label / value line in «ملخص الطلب».
///
/// TAS-989: beside each other only when the label and the value's longest
/// word fit the line at the current font; otherwise (and always from a 130%
/// font, like TAS-924/TAS-977) the value goes under the label, at the end
/// side. So a narrow summary column never breaks a word letter by letter.
class AddDelegateSummaryLine extends StatelessWidget {
  const AddDelegateSummaryLine({
    super.key,
    required this.label,
    required this.value,
    this.ltrValue = false,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool ltrValue;
  final bool emphasize;

  /// Space between the label and the value when they sit on one line.
  static const double gap = TashilSpacing.md;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final base = DefaultTextStyle.of(context).style;
    final labelStyle = base.merge(
      theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
    );
    final valueStyle = base.merge(
      theme.textTheme.titleSmall?.copyWith(
        fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
        color: emphasize ? cs.primary : cs.onSurface,
      ),
    );
    final direction = Directionality.of(context);
    final valueDirection = ltrValue ? TextDirection.ltr : direction;
    // The end of the line in the page's direction (left in Arabic), also for
    // an LTR phone number, whose own `TextAlign.end` would be the right.
    final endAlign = direction == TextDirection.rtl
        ? TextAlign.left
        : TextAlign.right;
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);

    double widthOf(String text, TextStyle style, TextDirection dir) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: dir,
        locale: locale,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final labelText = Text(label, style: labelStyle);
    final valueText = Text(
      value,
      textAlign: endAlign,
      textDirection: valueDirection,
      style: valueStyle,
    );

    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          var longestWord = 0.0;
          for (final word in value.split(RegExp(r'\s+'))) {
            if (word.isEmpty) continue;
            final w = widthOf(word, valueStyle, valueDirection);
            if (w > longestWord) longestWord = w;
          }
          final labelWidth = widthOf(label, labelStyle, direction);
          final stacked =
              scaler.scale(1) >= 1.3 ||
              labelWidth + gap + longestWord > constraints.maxWidth;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                labelText,
                const SizedBox(height: TashilSpacing.xs),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: valueText,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelText,
              const SizedBox(width: gap),
              Expanded(child: valueText),
            ],
          );
        },
      ),
    );
  }
}
