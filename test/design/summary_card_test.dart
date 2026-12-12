import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// P-07 SummaryCard (TAS-387): the content fills the card. The icon sits on
/// primary / onPrimary, the trailing value is on the end side, and the facts
/// share the full width equally.
void main() {
  Future<void> pump(WidgetTester t, {bool muted = false}) async {
    t.view.physicalSize = const Size(400, 400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SummaryCard(
              icon: Icons.storefront_rounded,
              title: 'فرع المعادي',
              subtitle: 'سلسلة تجريبية',
              trailingValue: '07:45',
              trailingCaption: 'المدة',
              trailingMuted: muted,
              labels: const [
                SummaryLabel(
                  'نشط',
                  container: Colors.transparent,
                  onContainer: Colors.black,
                ),
              ],
              facts: const [
                SummaryFact(
                  icon: Icons.login_rounded,
                  label: 'الدخول',
                  value: '09:02',
                ),
                SummaryFact(
                  icon: Icons.logout_rounded,
                  label: 'الخروج',
                  value: '16:47',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'trailing value on the end side (left in RTL), facts share the width',
    (t) async {
      await pump(t);
      final card = t.getRect(find.byType(Card));
      final value = t.getRect(
        find.byKey(const Key('summary_card_trailing_value')),
      );
      final title = t.getRect(find.text('فرع المعادي'));
      expect(value.center.dx, lessThan(title.center.dx));
      final inFact = t.getRect(find.text('الدخول'));
      final outFact = t.getRect(find.text('الخروج'));
      // First fact on the start (right) half, second on the end (left) half.
      expect(inFact.center.dx, greaterThan(card.center.dx));
      expect(outFact.center.dx, lessThan(card.center.dx));
      expect(find.byType(Divider), findsOneWidget);
      expect(find.text('نشط'), findsOneWidget);
    },
  );

  testWidgets('icon on primary / onPrimary; muted value is onSurfaceVariant', (
    t,
  ) async {
    await pump(t, muted: true);
    final cs = AppTheme.lightTheme().colorScheme;
    final icon = t.widget<Icon>(find.byIcon(Icons.storefront_rounded));
    expect(icon.color, cs.onPrimary);
    final value = t.widget<Text>(
      find.byKey(const Key('summary_card_trailing_value')),
    );
    expect(value.style?.color, cs.onSurfaceVariant);
  });

  // TAS-575: a 360dp phone with a long value and a long label: no overflow,
  // and the label stays on one line (it used to wrap one letter per line).
  testWidgets('narrow card: long value and label do not squeeze the title', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SummaryCard(
              icon: Icons.storefront_rounded,
              title: 'Fake Branch Alpha',
              subtitle: 'Fake Test Organization',
              trailingValue: 'انصراف مش متسجل وقت طويل جدًا',
              trailingCaption: 'المدة',
              labels: [
                SummaryLabel(
                  'أُغلق تلقائيًا (11.5 س)',
                  container: Colors.transparent,
                  onContainer: Colors.black,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    final label = t.getSize(find.text('أُغلق تلقائيًا (11.5 س)'));
    expect(label.height, lessThan(30)); // one line, not a column of letters
    final title = t.getSize(find.text('Fake Branch Alpha'));
    expect(title.width, greaterThan(100));
  });

  // TAS-640: the selected card of a list-detail layout.
  testWidgets('selected fills the card with secondaryContainer', (t) async {
    Future<Color?> cardColor({required bool selected}) async {
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: SummaryCard(
              icon: Icons.person_rounded,
              title: 'مندوب تجريبي',
              selected: selected,
              onTap: () {},
            ),
          ),
        ),
      );
      return t.widget<Card>(find.byType(Card)).color;
    }

    final scheme = AppTheme.lightTheme().colorScheme;
    expect(await cardColor(selected: false), isNull);
    expect(await cardColor(selected: true), scheme.secondaryContainer);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true,
      ),
      findsOneWidget,
    );
  });
}
