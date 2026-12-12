import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';

Future<void> _app(
  WidgetTester t,
  void Function(BuildContext) onTap, {
  double width = 360,
  bool fab = false,
}) async {
  t.view.physicalSize = Size(width, 700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      builder: (c, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: Scaffold(
        floatingActionButton: fab
            ? FloatingActionButton(
                onPressed: () {},
                child: const Icon(Icons.add),
              )
            : null,
        body: Builder(
          builder: (c) => Center(
            child: TextButton(
              onPressed: () => onTap(c),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('no action: stays (TAS-593), has ×, × closes it', (t) async {
    await _app(t, (c) => showTashilSnackBar(c, 'اتبعت للطابعة'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('اتبعت للطابعة'), findsOneWidget);
    final bar = t.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.behavior, isNull, reason: 'floating comes from the theme');
    expect(bar.persist, isTrue);
    // TAS-611: our own × (with a stable id), not SnackBar.showCloseIcon.
    expect(bar.showCloseIcon, isNot(isTrue));
    // No timer: still there long after the old 4 seconds.
    await t.pump(const Duration(minutes: 2));
    await t.pumpAndSettle();
    expect(find.text('اتبعت للطابعة'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('RTL: × sits at the end (left) of the bar', (t) async {
    await _app(t, (c) => showTashilSnackBar(c, 'اتحفظ'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final close = t.getRect(find.byIcon(Icons.close_rounded));
    final text = t.getRect(find.text('اتحفظ'));
    expect(close.right, lessThanOrEqualTo(text.left));
  });

  testWidgets('showTashilSnackBarOn: a kept messenger, same behaviour', (
    t,
  ) async {
    await _app(
      t,
      (c) => showTashilSnackBarOn(ScaffoldMessenger.of(c), 'اتنسخ'),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.pump(const Duration(minutes: 1));
    expect(find.text('اتنسخ'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
  });

  testWidgets('with an action: stays, has a close button, action runs', (
    t,
  ) async {
    var undone = 0;
    await _app(
      t,
      (c) => showTashilSnackBar(
        c,
        'اتشال صنف',
        actionLabel: 'تراجع',
        onAction: () => undone++,
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.text('اتشال صنف'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('اتشال صنف'), findsNothing);
  });

  testWidgets('close button dismisses a persistent snackbar', (t) async {
    await _app(
      t,
      (c) => showTashilSnackBar(
        c,
        'اتشال صنف',
        actionLabel: 'تراجع',
        onAction: () {},
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a new snackbar replaces the current one straight away', (
    t,
  ) async {
    var n = 0;
    await _app(t, (c) => showTashilSnackBar(c, 'رسالة ${++n}'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('رسالة 1'), findsNothing);
    expect(find.text('رسالة 2'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('compact: full width with margins; from 600dp centred', (
    t,
  ) async {
    await _app(t, (c) => showTashilSnackBar(c, 'اتحفظ'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(t.widget<SnackBar>(find.byType(SnackBar)).width, isNull);

    await _app(t, (c) => showTashilSnackBar(c, 'اتحفظ'), width: 1200);
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final r = t.getRect(
      find
          .ancestor(of: find.text('اتحفظ'), matching: find.byType(Material))
          .first,
    );
    expect(r.width, lessThanOrEqualTo(560));
    expect(r.center.dx, closeTo(600, 1));
  });

  testWidgets('floats above the FAB', (t) async {
    await _app(t, (c) => showTashilSnackBar(c, 'اتحفظ'), fab: true);
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final fab = t.getRect(find.byType(FloatingActionButton));
    final bar = t.getRect(
      find
          .ancestor(of: find.text('اتحفظ'), matching: find.byType(Material))
          .first,
    );
    expect(bar.bottom, lessThanOrEqualTo(fab.top));
  });

  // TAS-593 review: the message stays until closed so it can be read, so a
  // long one (an error with details) is shown in full, never cut.
  testWidgets('long text is shown in full, not cut at two lines', (t) async {
    var shown = 0;
    final long = 'كلام طويل ' * 12;
    await _app(t, (c) {
      showTashilSnackBar(c, shown++ == 0 ? 'اتحفظ' : long);
    });
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final oneLine = t.getSize(find.text('اتحفظ')).height;

    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final text = t.widget<Text>(find.text(long));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    expect(t.getSize(find.text(long)).height, greaterThan(oneLine * 2.5));
    expect(t.takeException(), isNull);
  });

  // TAS-611: UI journeys tap the × by id; «إغلاق» is also on dialogs.
  testWidgets('× has the stable id and the close tooltip', (t) async {
    await _app(t, (c) => showTashilSnackBar(c, 'اتحفظ'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.bySemanticsIdentifier(kTashilSnackBarCloseId), findsOneWidget);
    final close = find.byIcon(Icons.close_rounded);
    expect(
      find.ancestor(of: close, matching: find.byType(IconButton)),
      findsOneWidget,
    );
    final button = t.widget<IconButton>(
      find.ancestor(of: close, matching: find.byType(IconButton)),
    );
    final loc = MaterialLocalizations.of(t.element(find.byType(SnackBar)));
    expect(button.tooltip, loc.closeButtonTooltip); // «إغلاق» in Arabic
  });

  testWidgets('RTL with an action: text, then action, then × at the end', (
    t,
  ) async {
    await _app(
      t,
      (c) =>
          showTashilSnackBar(c, 'اتشال', actionLabel: 'تراجع', onAction: () {}),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final text = t.getRect(find.text('اتشال'));
    final action = t.getRect(find.text('تراجع'));
    final close = t.getRect(find.byIcon(Icons.close_rounded));
    expect(action.right, lessThanOrEqualTo(text.left));
    expect(close.right, lessThanOrEqualTo(action.left));
  });

  // TAS-611: a TextButton action (was SnackBarAction) must not run twice
  // when tapped again while the bar is leaving (double retry / report).
  testWidgets('action runs once even when tapped twice quickly', (t) async {
    var runs = 0;
    await _app(
      t,
      (c) => showTashilSnackBar(
        c,
        'فشل الإرسال',
        actionLabel: 'إعادة المحاولة',
        onAction: () => runs++,
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.text('إعادة المحاولة'));
    await t.pump(const Duration(milliseconds: 20));
    await t.tap(find.text('إعادة المحاولة'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(runs, 1);
    expect(find.byType(SnackBar), findsNothing);
  });
  // TAS-813: the × and action colours follow the theme the bar is drawn in,
  // not the one it was shown in.
  Color closeColor(WidgetTester t) => t
      .widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.close_rounded),
          matching: find.byType(IconButton),
        ),
      )
      .color!;
  Color actionColor(WidgetTester t, String label) => t
      .widget<TextButton>(
        find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
      )
      .style!
      .foregroundColor!
      .resolve(<WidgetState>{})!;

  for (final from in [ThemeMode.light, ThemeMode.dark]) {
    final to = from == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    testWidgets('× and action follow a $from → $to switch while shown', (
      t,
    ) async {
      final light = TashilTheme.light().colorScheme;
      final dark = TashilTheme.dark().colorScheme;
      // Otherwise the test could not tell the two apart.
      expect(light.onInverseSurface, isNot(dark.onInverseSurface));
      expect(light.inversePrimary, isNot(dark.inversePrimary));
      final mode = ValueNotifier(from);
      addTearDown(mode.dispose);
      await t.pumpWidget(
        ValueListenableBuilder<ThemeMode>(
          valueListenable: mode,
          builder: (_, m, _) => MaterialApp(
            theme: TashilTheme.light(),
            darkTheme: TashilTheme.dark(),
            themeMode: m,
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () => showTashilSnackBar(
                    c,
                    'حُفظت 1 صور',
                    actionLabel: 'تراجع',
                    onAction: () {},
                  ),
                  child: const Text('go'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      final before = from == ThemeMode.light ? light : dark;
      final after = from == ThemeMode.light ? dark : light;
      expect(closeColor(t), before.onInverseSurface);
      expect(actionColor(t, 'تراجع'), before.inversePrimary);

      mode.value = to;
      // MaterialApp animates the theme (AnimatedTheme): let it finish.
      await t.pumpAndSettle();
      expect(find.text('حُفظت 1 صور'), findsOneWidget);
      expect(closeColor(t), after.onInverseSurface);
      expect(actionColor(t, 'تراجع'), after.inversePrimary);
      expect(
        find.bySemanticsIdentifier(kTashilSnackBarCloseId),
        findsOneWidget,
      );
    });
  }

  testWidgets('shown in light, then a screen with a dark Theme is pushed: '
      '× and action use the dark colours', (t) async {
    final dark = TashilTheme.dark().colorScheme;
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: TashilTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => showTashilSnackBar(
                c,
                'حُفظت 1 صور',
                actionLabel: 'تراجع',
                onAction: () {},
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    // Like the photo viewer / scanner, which wrap their Scaffold in a dark
    // Theme; the snackbar stays across screens (TAS-593).
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Theme(
          data: TashilTheme.dark(),
          child: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('حُفظت 1 صور'), findsOneWidget);
    expect(closeColor(t), dark.onInverseSurface);
    expect(actionColor(t, 'تراجع'), dark.inversePrimary);
  });
}
