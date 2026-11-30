import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-352: AppSnackBar goes through the design system's snackbar: text
/// only, no icon or status fill, one at a time. TAS-593: it stays until
/// closed with its × button.
void main() {
  Future<BuildContext> pump(WidgetTester t) async {
    late BuildContext ctx;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Scaffold(
          body: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    return ctx;
  }

  for (final (name, show) in [
    ('error', AppSnackBar.showError),
    ('success', AppSnackBar.showSuccess),
    ('info', AppSnackBar.showInfo),
  ]) {
    testWidgets('$name: text only, no icon, no status fill', (t) async {
      final semantics = t.ensureSemantics();
      final ctx = await pump(t);
      show(ctx, '✅ اتحفظ');
      await t.pump();
      final bar = t.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.backgroundColor, isNull);
      expect(find.text('اتحفظ'), findsOneWidget);
      // The only icon is the × close button (TAS-593).
      final icons = t.widgetList<Icon>(
        find.descendant(of: find.byType(SnackBar), matching: find.byType(Icon)),
      );
      expect(icons.map((i) => i.icon), [Icons.close_rounded]);
      expect(bar.persist, isTrue);
      // TAS-611: our own × with a stable id, not SnackBar.showCloseIcon.
      expect(bar.showCloseIcon, isNot(isTrue));
      await t.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier(kTashilSnackBarCloseId),
        findsOneWidget,
      );
      semantics.dispose();
    });
  }

  testWidgets('one at a time: a new message replaces the old', (t) async {
    final ctx = await pump(t);
    AppSnackBar.showInfo(ctx, 'الأولى');
    await t.pump();
    AppSnackBar.showError(ctx, 'التانية');
    await t.pumpAndSettle();
    expect(find.text('الأولى'), findsNothing);
    expect(find.text('التانية'), findsOneWidget);
  });
}
