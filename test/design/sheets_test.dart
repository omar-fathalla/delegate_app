import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/core/design/widgets/sheets.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

Future<void> _app(
  WidgetTester t,
  Widget Function(BuildContext) b, {
  double width = 360,
  double textScale = 1,
  TextDirection direction = TextDirection.rtl,
}) async {
  t.view.physicalSize = Size(width, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(
          c,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Directionality(
        textDirection: direction,
        child: Scaffold(body: Builder(builder: b)),
      ),
    ),
  );
}

double _sheetHeight(WidgetTester t) =>
    t.getSize(find.byType(SheetFrame)).height;

void main() {
  testWidgets('short action sheet: content height, returns the choice', (
    t,
  ) async {
    String? result = 'none';
    await _app(
      t,
      (c) => TextButton(
        onPressed: () async => result = await showActionSheet<String>(
          context: c,
          title: 'الصنف',
          groups: const [
            [SheetAction(label: 'خصم', value: 'discount')],
            [SheetAction(label: 'حذف', value: 'delete')],
          ],
        ),
        child: const Text('open'),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(_sheetHeight(t), lessThan(400));
    expect(find.byType(Divider), findsOneWidget);
    expect(find.bySemanticsLabel('تغيير ارتفاع الورقة'), findsNothing);
    await t.tap(find.text('حذف'));
    await t.pumpAndSettle();
    expect(result, 'delete');
  });

  testWidgets('long sheet: half screen, handle tap to full, close button', (
    t,
  ) async {
    int? result = -1;
    await _app(
      t,
      (c) => TextButton(
        onPressed: () async => result = await showActionSheet<int>(
          context: c,
          groups: [
            [
              for (var i = 0; i < 20; i++)
                SheetAction(label: 'فرع $i', value: i, supportingText: 'x'),
            ],
          ],
        ),
        child: const Text('open'),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(_sheetHeight(t), closeTo(400, 1));
    expect(find.byIcon(Icons.close), findsNothing);

    await t.tap(find.bySemanticsLabel('تغيير ارتفاع الورقة'));
    await t.pumpAndSettle();
    expect(_sheetHeight(t), closeTo(800, 1));
    expect(find.byIcon(Icons.close), findsOneWidget);

    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    expect(find.byType(SheetFrame), findsNothing);
    expect(result, isNull);
  });

  testWidgets('scrim closes a modal sheet', (t) async {
    await _app(
      t,
      (c) => TextButton(
        onPressed: () => showActionSheet<int>(
          context: c,
          groups: const [
            [SheetAction(label: 'واحد', value: 1)],
          ],
        ),
        child: const Text('open'),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(180, 40));
    await t.pumpAndSettle();
    expect(find.byType(SheetFrame), findsNothing);
  });

  testWidgets('standard sheet: handle cycles presets, collapse at full', (
    t,
  ) async {
    var taps = 0;
    await _app(
      t,
      (c) => Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: TextButton(
              onPressed: () => taps++,
              child: const Text('content'),
            ),
          ),
          StandardBottomSheet(
            presets: const [0.2, 0.5, 1],
            title: 'السلة',
            children: [for (var i = 0; i < 5; i++) Text('سطر $i')],
          ),
        ],
      ),
    );
    expect(_sheetHeight(t), closeTo(160, 1));
    await t.tap(find.text('content'));
    expect(taps, 1, reason: 'content behind a standard sheet stays usable');

    final handle = find.bySemanticsLabel('تغيير ارتفاع الورقة');
    await t.tap(handle);
    await t.pumpAndSettle();
    expect(_sheetHeight(t), closeTo(400, 1));
    await t.tap(handle);
    await t.pumpAndSettle();
    expect(_sheetHeight(t), closeTo(800, 1));
    expect(find.byIcon(Icons.expand_more), findsOneWidget);

    await t.tap(find.byIcon(Icons.expand_more));
    await t.pumpAndSettle();
    expect(_sheetHeight(t), closeTo(160, 1));
  });

  testWidgets('adaptive sheet: bottom on compact, side from 840dp', (t) async {
    Widget opener(BuildContext c) => TextButton(
      onPressed: () => showAdaptiveSheet<void>(
        context: c,
        title: 'تفاصيل',
        builder: (_) => const Text('محتوى'),
      ),
      child: const Text('open'),
    );
    await _app(t, opener);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await t.tapAt(const Offset(180, 40));
    await t.pumpAndSettle();

    await _app(t, opener, width: 1000);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('محتوى'), findsOneWidget);
    expect(t.getSize(find.byType(SideSheetPanel)).width, 400);
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    expect(find.text('محتوى'), findsNothing);
  });

  testWidgets('action sheet: only SheetFrame\'s handle, even when the theme '
      'shows one (TAS-625)', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = TashilTheme.light();
    await t.pumpWidget(
      MaterialApp(
        // Same as the app theme (lib/config/theme/app_theme.dart).
        theme: base.copyWith(
          bottomSheetTheme: base.bottomSheetTheme.copyWith(
            showDragHandle: true,
          ),
        ),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => showActionSheet<int>(
                context: c,
                title: 'إجراء',
                groups: const [
                  [SheetAction(label: 'واحد', value: 1)],
                ],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(
      t.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,
      isFalse,
    );
    expect(find.byType(SheetFrame), findsOneWidget);
  });

  // TAS-987: the branch picker's long title wraps on 360dp and must not be
  // cut under the first branch; the last branch stays on screen.
  for (final (locale, dir) in [
    ('ar', TextDirection.rtl),
    ('en', TextDirection.ltr),
  ]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('long title wraps, not cut ($locale, x$scale)', (t) async {
        final title = lookupAppLocalizations(Locale(locale)).attPickBranchTitle;
        await _app(
          t,
          (c) => TextButton(
            onPressed: () => showActionSheet<int>(
              context: c,
              title: title,
              groups: const [
                [
                  SheetAction(
                    label: 'branch-a',
                    value: 1,
                    supportingText: '44 m',
                  ),
                  SheetAction(
                    label: 'branch-b',
                    value: 2,
                    supportingText: '6 m',
                  ),
                ],
              ],
            ),
            child: const Text('open'),
          ),
          textScale: scale,
          direction: dir,
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        final titleFinder = find.text(title);
        final para = t.renderObject<RenderParagraph>(titleFinder);
        expect(para.didExceedMaxLines, isFalse);
        // The title gets its full natural height (not squeezed into one line).
        final natural = para.getMinIntrinsicHeight(para.size.width);
        expect(para.size.height, greaterThanOrEqualTo(natural - 0.5));
        // Wraps to more than one line at least at the large text size.
        if (scale > 1) {
          expect(t.getSize(titleFinder).height, greaterThan(40));
        }
        final titleBottom = t.getBottomLeft(titleFinder).dy;
        final firstTop = t.getTopLeft(find.byType(ListTile).first).dy;
        expect(titleBottom, lessThanOrEqualTo(firstTop + 0.5));
        final lastBottom = t.getBottomLeft(find.byType(ListTile).last).dy;
        expect(lastBottom, lessThanOrEqualTo(800));
        expect(t.takeException(), isNull);
      });
    }
  }
}
