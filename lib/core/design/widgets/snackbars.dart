import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Semantics identifier of the snackbar × (Android resource-id, iOS
/// accessibilityIdentifier): Maestro taps it with `id: tashil_snackbar_close`.
const kTashilSnackBarCloseId = 'tashil_snackbar_close';

/// Snackbars that follow m3.material.io/components/snackbar/guidelines,
/// on Flutter's official [SnackBar] and [ScaffoldMessenger]:
///
/// * Low priority, short update about something the app did ("اتبعت
///   للطابعة"). Anything that needs a decision is a dialog.
/// * Text only: no icons, no links, no styled text. Short, one line when
///   possible; the whole text is always shown, never cut (TAS-593 review:
///   the snackbar stays so people can read it, errors included).
/// * At most one text action (usually "تراجع"); never a filled button.
/// * User decision (30 Nov 2026, TAS-593): a snackbar never disappears by
///   itself. It stays until the user closes it with its × button (always
///   shown), uses its action, or a newer snackbar replaces it. It also
///   stays when the user moves to another screen.
/// * The × is our own button (not `SnackBar.showCloseIcon`) so it carries
///   a stable id, [kTashilSnackBarCloseId], for UI journeys: the "إغلاق"
///   text is also on dialogs and sheets (TAS-611). Order like M3: text,
///   then the action, then × at the end (left in Arabic).
/// * One at a time. Newer information replaces an outdated snackbar
///   straight away; snackbars never stack.
/// * Floating (from the theme): above the FAB and the navigation bar,
///   never in front of them. From 600dp it is centred with a width that
///   fits about 40 to 60 characters, never flush to an edge.
/// * Also show the result where the action happened (the button says
///   "اتحفظ"), so people who miss the snackbar still get it.
///
/// This is the only place in `lib/` that builds a [SnackBar] or calls
/// `showSnackBar` (guarded by test/design/no_direct_snackbar_test.dart).
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showTashilSnackBar(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  bool replace = true,
}) => showTashilSnackBarOn(
  ScaffoldMessenger.of(context),
  message,
  actionLabel: actionLabel,
  onAction: onAction,
  replace: replace,
);

/// Same as [showTashilSnackBar], for code that kept the
/// [ScaffoldMessengerState] before an `await` (its widget may be gone).
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showTashilSnackBarOn(
  ScaffoldMessengerState messenger,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  bool replace = true,
}) {
  assert((actionLabel == null) == (onAction == null));
  if (replace) messenger.removeCurrentSnackBar();
  final context = messenger.context;
  final width = MediaQuery.sizeOf(context).width;
  final floating =
      Theme.of(context).snackBarTheme.behavior == SnackBarBehavior.floating;
  // TAS-611: SnackBarAction ignored a second tap while the bar was leaving;
  // the plain TextButton needs the same guard (no double retry / report).
  var actionFired = false;
  final controller = messenger.showSnackBar(
    SnackBar(
      padding: const EdgeInsetsDirectional.only(start: TashilSpacing.lg),
      // TAS-813: colours and the tooltip are read when the bar is drawn, not
      // when it is shown, so they follow the theme the bar is drawn in (like
      // SnackBar's own background and text): the light/dark mode, seed or
      // locale may change while it is up, and it stays across screens
      // (TAS-593), some of which wrap themselves in a dark Theme.
      content: Builder(
        builder: (c) {
          final scheme = Theme.of(c).colorScheme;
          final snackTheme = SnackBarTheme.of(c);
          return Row(
            children: [
              // TAS-593 review: the whole message, never cut with an
              // ellipsis. It stays until closed so people can read it,
              // and long error messages were the reason for the ticket.
              Expanded(child: Text(message)),
              if (actionLabel != null)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor:
                        snackTheme.actionTextColor ?? scheme.inversePrimary,
                  ),
                  onPressed: () {
                    if (actionFired) return;
                    actionFired = true;
                    messenger.hideCurrentSnackBar(
                      reason: SnackBarClosedReason.action,
                    );
                    onAction!();
                  },
                  child: Text(actionLabel),
                ),
              // TAS-611: our own × with a stable id (see the doc above).
              Semantics(
                identifier: kTashilSnackBarCloseId,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
                  color: snackTheme.closeIconColor ?? scheme.onInverseSurface,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => messenger.hideCurrentSnackBar(
                    reason: SnackBarClosedReason.dismiss,
                  ),
                ),
              ),
            ],
          );
        },
      ),
      // TAS-593: never on a timer; the user closes it with ×.
      persist: true,
      // `width` only works on a floating snackbar (TAS-352: a screen built
      // without the app theme gets a fixed one, and the width would assert).
      width: width < TashilSizes.compactMax || !floating
          ? null
          : (width - 2 * TashilSpacing.xl).clamp(0, 560),
    ),
  );
  // TAS-844: pages under the bar keep room for it while it is up.
  _openSnackBars[messenger] = (_openSnackBars[messenger] ?? 0) + 1;
  _snackBarsChanged.value++;
  controller.closed.whenComplete(() {
    _openSnackBars[messenger] = (_openSnackBars[messenger] ?? 1) - 1;
    _snackBarsChanged.value++;
  });
  return controller;
}

/// Snackbars shown through [showTashilSnackBarOn] and not closed yet, per
/// [ScaffoldMessengerState] (the one on screen plus any queued with
/// `replace: false`). Per messenger, not one global count: a nested
/// messenger (a side sheet, the playground) that goes away with its bar up
/// never completes `closed`, and must not leave room on other pages.
final Expando<int> _openSnackBars = Expando<int>('openTashilSnackBars');

/// Ticks whenever a count in [_openSnackBars] changes.
final ValueNotifier<int> _snackBarsChanged = ValueNotifier<int>(0);

/// Bottom space a scroll page keeps free under its last item while a
/// snackbar is up (TAS-844). A one- or two-line floating bar with its ×,
/// plus its bottom margin, is about 63dp in tests and 72dp on the M31
/// (Cairo); 96dp, on top of the page's own bottom padding, also clears a
/// three- or four-line error message.
const double kTashilSnackBarClearance = 96;

/// Gives a scroll page whose last item is an action (a "تسجيل الخروج" row, a
/// "حفظ" button) room under it while a snackbar is shown, so the snackbar
/// never sits on top of that item (TAS-844).
///
/// A snackbar stays across screens until the user closes it (TAS-593), and a
/// floating snackbar is drawn over the body without pushing it up. Without
/// this the last row of a page opened while a snackbar is up can't be
/// tapped: the tap lands on the snackbar. Pages with a FAB or a navigation
/// bar don't need it (the snackbar floats above those).
///
/// [builder] gets the extra bottom padding: [kTashilSnackBarClearance] while
/// a snackbar of this page's [ScaffoldMessenger] is up, `0` otherwise. Add it to the scroll view's bottom
/// padding:
///
/// ```dart
/// SnackBarClearance(
///   builder: (context, clearance) => ListView(
///     padding: EdgeInsetsDirectional.only(bottom: TashilSpacing.xl + clearance),
///     children: [...],
///   ),
/// )
/// ```
class SnackBarClearance extends StatelessWidget {
  const SnackBarClearance({super.key, required this.builder});

  final Widget Function(BuildContext context, double clearance) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _snackBarsChanged,
    builder: (context, _, _) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      final open = messenger != null && (_openSnackBars[messenger] ?? 0) > 0;
      return builder(context, open ? kTashilSnackBarClearance : 0);
    },
  );
}
