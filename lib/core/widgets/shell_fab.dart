import 'package:material_ui/material_ui.dart';

/// TAS-619: a screen that lives inside a shell (a [Scaffold] with the
/// navigation bar, like the delegate's MainScreen) shows its FAB on the
/// shell's [Scaffold], not on its own inner one.
///
/// Why: Flutter draws a [SnackBar] only on the outermost [Scaffold] of a
/// nested set (`ScaffoldMessengerState._isRoot`), and that [Scaffold] lifts
/// the snackbar above *its own* FAB. An inner FAB is not known to it, so a
/// snackbar that stays until closed (TAS-593) sat on top of «تسجيل الانصراف».
/// With the FAB on the shell, the snackbar floats above it again.
///
/// The FAB widget is still built by the screen (its state, bloc and
/// callbacks stay there); only where it is drawn changes. Without a
/// [ShellFabHost] above it (the screen opened on its own), the screen keeps
/// the FAB on its own [Scaffold].
@immutable
class ShellFabSpec {
  const ShellFabSpec(this.fab, {this.location});

  final Widget fab;

  /// Null means the [Scaffold] default (end float). The delegate shell
  /// keeps a fixed location per tab; this is for shells that read it.
  final FloatingActionButtonLocation? location;
}

/// One tab's FAB slot. Kept by the shell, one per tab.
class ShellFabSlot extends ValueNotifier<ShellFabSpec?> {
  ShellFabSlot() : super(null);

  bool _disposed = false;
  bool get isDisposed => _disposed;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Gives the tab below it a [ShellFabSlot] on the shell.
class ShellFabHost extends InheritedWidget {
  const ShellFabHost({super.key, required this.slot, required super.child});

  final ShellFabSlot slot;

  static ShellFabSlot? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellFabHost>()?.slot;

  @override
  bool updateShouldNotify(ShellFabHost oldWidget) => slot != oldWidget.slot;
}

/// Publishes [fab] to the shell's slot. Renders [child] only.
///
/// Use it when [ShellFabHost.maybeOf] is not null, and give the screen's
/// own [Scaffold] no FAB then.
class ShellFab extends StatefulWidget {
  const ShellFab({
    super.key,
    required this.fab,
    required this.child,
    this.location,
  });

  final Widget? fab;
  final FloatingActionButtonLocation? location;
  final Widget child;

  @override
  State<ShellFab> createState() => _ShellFabState();
}

class _ShellFabState extends State<ShellFab> {
  ShellFabSlot? _slot;
  ShellFabSpec? _mine;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final slot = ShellFabHost.maybeOf(context);
    if (slot != _slot) {
      _clear(_slot);
      _slot = slot;
    }
    _publish();
  }

  @override
  void didUpdateWidget(ShellFab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _publish();
  }

  // The shell rebuilds only its FAB (a ValueListenableBuilder), after this
  // frame, so publishing from build never rebuilds the tab again.
  void _publish() {
    final slot = _slot;
    if (slot == null) return;
    final spec = widget.fab == null
        ? null
        : ShellFabSpec(widget.fab!, location: widget.location);
    _mine = spec;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || slot.isDisposed || _slot != slot || _mine != spec) {
        return;
      }
      slot.value = spec;
    });
  }

  void _clear(ShellFabSlot? slot) {
    if (slot == null) return;
    final mine = _mine;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!slot.isDisposed && slot.value == mine) slot.value = null;
    });
  }

  @override
  void dispose() {
    _clear(_slot);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The shell side: draws the current tab's FAB on the shell [Scaffold].
/// Pass it to `Scaffold.floatingActionButton`. Nothing (zero size) when the
/// tab has no FAB, so the snackbar keeps its normal place.
class ShellFabOutlet extends StatelessWidget {
  const ShellFabOutlet({super.key, required this.slot});

  final ShellFabSlot slot;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ShellFabSpec?>(
    valueListenable: slot,
    builder: (_, spec, _) => spec?.fab ?? const SizedBox.shrink(),
  );
}
