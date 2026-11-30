import 'dart:async';
import 'dart:io';

import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A tab the way the delegate tabs build it: its own Scaffold, and the FAB
/// goes to the shell when there is one (TAS-619).
class _Tab extends StatelessWidget {
  const _Tab({required this.onFab});

  final VoidCallback onFab;

  @override
  Widget build(BuildContext context) {
    final fab = FloatingActionButton.extended(
      key: const Key('tabFab'),
      onPressed: onFab,
      icon: const Icon(Icons.logout_rounded),
      label: const Text('تسجيل الانصراف'),
    );
    final hosted = ShellFabHost.maybeOf(context) != null;
    return Scaffold(
      body: ShellFab(
        fab: hosted ? fab : null,
        location: FloatingActionButtonLocation.centerFloat,
        child: Builder(
          builder: (c) => Center(
            child: TextButton(
              onPressed: () => showTashilSnackBar(c, 'تمت المزامنة'),
              child: const Text('sync'),
            ),
          ),
        ),
      ),
      floatingActionButton: hosted ? null : fab,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}

/// The delegate shell in small: navigation bar + the current tab's FAB.
class _Shell extends StatefulWidget {
  const _Shell({required this.tab, this.slot});

  final Widget tab;
  final ShellFabSlot? slot;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late final ShellFabSlot _slot = widget.slot ?? ShellFabSlot();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ShellFabHost(slot: _slot, child: widget.tab),
    floatingActionButton: ShellFabOutlet(slot: _slot),
    floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    bottomNavigationBar: NavigationBar(
      selectedIndex: 0,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_rounded),
          label: 'الرئيسية',
        ),
        NavigationDestination(icon: Icon(Icons.badge_rounded), label: 'الحضور'),
        NavigationDestination(icon: Icon(Icons.inbox_rounded), label: 'طلباتي'),
      ],
    ),
  );
}

/// A tab whose FAB action awaits (like the QR check-out waiting for the
/// location after the scan) and then uses a context, the way
/// attendance_screen.dart does it after TAS-619 review point 1.
class _AwaitingTab extends StatefulWidget {
  const _AwaitingTab({required this.gate, required this.done});

  final Completer<void> gate;
  final void Function(bool screenMounted, bool fabMounted) done;

  @override
  State<_AwaitingTab> createState() => _AwaitingTabState();
}

class _AwaitingTabState extends State<_AwaitingTab> {
  @override
  Widget build(BuildContext context) {
    final fab = Builder(
      builder: (fabContext) => FloatingActionButton(
        key: const Key('awaitFab'),
        onPressed: () async {
          await widget.gate.future;
          // The screen's own context stays mounted while its tab is hidden;
          // the FAB's (drawn by the shell) does not.
          widget.done(this.context.mounted, fabContext.mounted);
        },
        child: const Icon(Icons.qr_code_scanner_rounded),
      ),
    );
    return Scaffold(
      body: ShellFab(fab: fab, child: const SizedBox.expand()),
    );
  }
}

class _TwoTabShell extends StatefulWidget {
  const _TwoTabShell({required this.tab});

  final Widget tab;

  @override
  State<_TwoTabShell> createState() => _TwoTabShellState();
}

class _TwoTabShellState extends State<_TwoTabShell> {
  final _slots = [ShellFabSlot(), ShellFabSlot()];
  int _index = 0;

  @override
  void dispose() {
    for (final s in _slots) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _index,
      children: [
        ShellFabHost(slot: _slots[0], child: widget.tab),
        ShellFabHost(slot: _slots[1], child: const SizedBox()),
      ],
    ),
    floatingActionButton: ShellFabOutlet(
      key: ValueKey('shellFab$_index'),
      slot: _slots[_index],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _index,
      onDestinationSelected: (i) => setState(() => _index = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.badge_rounded), label: 'الحضور'),
        NavigationDestination(icon: Icon(Icons.inbox_rounded), label: 'طلباتي'),
      ],
    ),
  );
}

Future<void> _pump(WidgetTester t, Widget home, {double width = 360}) async {
  t.view.physicalSize = Size(width, 760);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      builder: (c, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: home,
    ),
  );
  await t.pumpAndSettle();
}

Rect _snackRect(WidgetTester t) => t.getRect(
  find
      .ancestor(of: find.text('تمت المزامنة'), matching: find.byType(Material))
      .first,
);

void main() {
  for (final width in [360.0, 800.0]) {
    testWidgets('in the shell the snackbar floats above the tab FAB '
        '(${width.toInt()}dp, RTL)', (t) async {
      var taps = 0;
      await _pump(
        t,
        _Shell(tab: _Tab(onFab: () => taps++)),
        width: width,
      );
      expect(find.byKey(const Key('tabFab')), findsOneWidget);

      await t.tap(find.text('sync'));
      await t.pumpAndSettle();
      // TAS-593: it stays; the FAB must still be visible and tappable.
      await t.pump(const Duration(minutes: 1));
      await t.pumpAndSettle();
      final fab = t.getRect(find.byKey(const Key('tabFab')));
      final bar = _snackRect(t);
      expect(bar.bottom, lessThanOrEqualTo(fab.top));
      expect(bar.overlaps(fab), isFalse);

      await t.tap(find.byKey(const Key('tabFab')));
      expect(taps, 1);
    });
  }

  testWidgets('the old layout (FAB on the inner Scaffold) is what covered it', (
    t,
  ) async {
    // The bug in TAS-619: no host, the tab inside a shell keeps its own FAB.
    await _pump(
      t,
      Scaffold(
        body: _Tab(onFab: () {}),
        bottomNavigationBar: NavigationBar(
          selectedIndex: 0,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_rounded), label: 'أ'),
            NavigationDestination(icon: Icon(Icons.badge_rounded), label: 'ب'),
          ],
        ),
      ),
    );
    await t.tap(find.text('sync'));
    await t.pumpAndSettle();
    final fab = t.getRect(find.byKey(const Key('tabFab')));
    expect(_snackRect(t).overlaps(fab), isTrue);
  });

  testWidgets('a tab opened on its own keeps the FAB on its Scaffold', (
    t,
  ) async {
    await _pump(t, _Tab(onFab: () {}));
    final fab = find.byKey(const Key('tabFab'));
    expect(fab, findsOneWidget);
    expect(find.byType(ShellFabOutlet), findsNothing);
    await t.tap(find.text('sync'));
    await t.pumpAndSettle();
    expect(_snackRect(t).bottom, lessThanOrEqualTo(t.getRect(fab).top));
  });

  testWidgets('the slot is cleared when the tab goes away', (t) async {
    final slot = ShellFabSlot();
    addTearDown(slot.dispose);
    await _pump(
      t,
      _Shell(
        slot: slot,
        tab: _Tab(onFab: () {}),
      ),
    );
    expect(slot.value, isNotNull);
    expect(slot.value!.location, FloatingActionButtonLocation.centerFloat);

    await _pump(t, _Shell(slot: slot, tab: const SizedBox()));
    expect(slot.value, isNull);
    expect(find.byKey(const Key('tabFab')), findsNothing);
  });

  testWidgets('an action from the shell FAB still has the screen context '
      'after the delegate changes tab (review point 1)', (t) async {
    final gate = Completer<void>();
    bool? screenMounted;
    bool? fabMounted;
    await _pump(
      t,
      _TwoTabShell(
        tab: _AwaitingTab(
          gate: gate,
          done: (s, f) {
            screenMounted = s;
            fabMounted = f;
          },
        ),
      ),
    );
    await t.tap(find.byKey(const Key('awaitFab')));
    // Waiting for the location: the delegate opens «طلباتي».
    await t.tap(find.text('طلباتي'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('awaitFab')), findsNothing);
    gate.complete();
    await t.pumpAndSettle();
    expect(screenMounted, isTrue, reason: 'the check-out is still sent');
    expect(fabMounted, isFalse, reason: 'why the FAB context must not be used');
  });

  test('attendance FAB actions use the screen context, not the FAB one', () {
    final src = File(
      'lib/features/attendance/presentation/pages/attendance_screen.dart',
    ).readAsStringSync();
    expect(RegExp(r'_showQRScanner\(\s*this\.context').hasMatch(src), isTrue);
    expect(RegExp(r'_showQRScanner\(\s*fabContext').hasMatch(src), isFalse);
  });
}
