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
    expect(bar.showCloseIcon, isTrue);
    // No timer: still there long after the old 4 seconds.
    await t.pump(const Duration(minutes: 2));
    await t.pumpAndSettle();
    expect(find.text('اتبعت للطابعة'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('RTL: × sits at the end (left) of the bar', (t) async {
    await _app(t, (c) => showTashilSnackBar(c, 'اتحفظ'));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final close = t.getRect(find.byIcon(Icons.close));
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
    expect(find.byIcon(Icons.close), findsOneWidget);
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
    expect(find.byIcon(Icons.close), findsOneWidget);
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
    await t.tap(find.byIcon(Icons.close));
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

  testWidgets('text is capped at two lines', (t) async {
    await _app(t, (c) => showTashilSnackBar(c, 'كلام طويل ' * 40));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    final text = t.widget<Text>(find.textContaining('كلام طويل'));
    expect(text.maxLines, 2);
  });
}
