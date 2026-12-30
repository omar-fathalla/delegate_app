import 'dart:math' as math;

import 'package:delegate_app/core/design/layout.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:material_ui/material_ui.dart';

/// Whether a role with a desktop layout shows it here: a browser from 840dp
/// (TAS-1161). The app and narrow browser windows keep the phone layout, and
/// so does large text in a window where two panes would be too tight for it.
bool useDesktopShell(BuildContext context) =>
    WebRuntimePolicy.isWeb &&
    TashilBreakpoint.of(context) >= TashilBreakpoint.expanded &&
    MediaQuery.sizeOf(context).width >=
        MediaQuery.textScalerOf(context).scale(600);

/// Content of a page inside the desktop shell (TAS-1162): the page scrolls
/// over the whole width and its content stays centred, never wider than
/// [maxWidth]. [builder] gets the side margin to use (24dp at least, F-11)
/// and the width left for the content.
class DesktopContent extends StatelessWidget {
  const DesktopContent({
    super.key,
    this.maxWidth = listWidth,
    required this.builder,
  });

  /// Lists and card grids.
  static const listWidth = 1200.0;

  /// Tables: one record per line needs the room.
  static const tableWidth = 1600.0;

  /// One column to read or fill in (settings, profile, notifications).
  static const readingWidth = 720.0;

  final double maxWidth;
  final Widget Function(BuildContext context, double margin, double width)
  builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final margin = math.max(TashilSpacing.xl, (c.maxWidth - maxWidth) / 2);
      return builder(context, margin, c.maxWidth - 2 * margin);
    },
  );
}

/// Search, filters and actions of a desktop page on one row (HR web rule):
/// [leading] at the start, [actions] at the end, each at its own size. They
/// wrap to more lines when the window or the text size leaves no room.
class DesktopToolbar extends StatelessWidget {
  const DesktopToolbar({
    super.key,
    this.leading = const [],
    this.actions = const [],
  });

  final List<Widget> leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    Widget group(List<Widget> children) => Wrap(
      spacing: TashilSpacing.sm,
      runSpacing: TashilSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        vertical: TashilSpacing.lg,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: leading.isEmpty
              ? WrapAlignment.end
              : WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: TashilSpacing.lg,
          runSpacing: TashilSpacing.sm,
          children: [
            if (leading.isNotEmpty) group(leading),
            if (actions.isNotEmpty) group(actions),
          ],
        ),
      ),
    );
  }
}

/// How many cards fit beside each other in [width], one to [max]. Larger
/// text needs wider cards, so it gives fewer columns.
int desktopCardColumns(BuildContext context, double width, {int max = 2}) {
  final min = MediaQuery.textScalerOf(context).scale(400);
  return ((width + TashilSpacing.md) / (min + TashilSpacing.md)).floor().clamp(
    1,
    max,
  );
}

/// Lays [cards] in rows of [columns] equal widths, in reading order. Each row
/// is one list child, so a long list stays lazy when the rows are built from
/// a builder.
Widget desktopCardRow(
  List<Widget> cards, {
  required int columns,
  double spacing = TashilSpacing.md,
}) {
  if (columns == 1) return cards.single;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < columns; i++) ...[
        if (i > 0) SizedBox(width: spacing),
        Expanded(child: i < cards.length ? cards[i] : const SizedBox.shrink()),
      ],
    ],
  );
}

/// Opens a whole page (its own Scaffold and app bar) as a dialog, so a form
/// or a reference page keeps the shell behind it instead of stretching over
/// the window. A form passes [barrierDismissible] false: a stray click must
/// not drop what was typed.
Future<T?> showDesktopPageDialog<T>(
  BuildContext context, {
  required Widget page,
  bool barrierDismissible = true,
}) => showTashilDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: (context) => Dialog(
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: DesktopContent.readingWidth,
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: page,
    ),
  ),
);

/// The close button of a page opened by [showDesktopPageDialog]; null when
/// the page is a normal route (its app bar keeps the back arrow).
Widget? desktopDialogClose(BuildContext context) =>
    ModalRoute.of(context) is PopupRoute ? const CloseButton() : null;
