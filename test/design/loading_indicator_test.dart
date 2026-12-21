import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/app_localizations.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

Widget _app(
  Widget child, {
  bool reduceMotion = false,
  Locale locale = const Locale('ar'),
}) => MaterialApp(
  theme: TashilTheme.light(),
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...TashilLocale.delegates,
  ],
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

/// The official indicator draws its shape with a CustomPaint and repaints
/// on every tick; a muted ticker means it stays still.
bool _tickerEnabled(WidgetTester t) => TickerMode.valuesOf(
  t.element(
    find.descendant(
      of: find.byType(LoadingIndicator),
      matching: find.byType(CustomPaint),
    ),
  ),
).enabled;

void main() {
  testWidgets('nothing under 200ms, then the loading indicator', (t) async {
    await t.pumpWidget(_app(const DelayedLoadingIndicator()));
    expect(find.byType(TashilLoadingIndicator), findsNothing);
    await t.pump(const Duration(milliseconds: 150));
    expect(find.byType(TashilLoadingIndicator), findsNothing);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(TashilLoadingIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('جاري التحميل...'), findsOneWidget);
  });

  testWidgets('wraps the official LoadingIndicator at the given size', (
    t,
  ) async {
    await t.pumpWidget(_app(const TashilLoadingIndicator()));
    expect(find.byType(LoadingIndicator), findsOneWidget);
    expect(t.getSize(find.byType(LoadingIndicator)), const Size(48, 48));
    expect(_tickerEnabled(t), isTrue);

    await t.pumpWidget(_app(const TashilLoadingIndicator(size: 96)));
    expect(t.getSize(find.byType(LoadingIndicator)), const Size(96, 96));
  });

  testWidgets('reduced motion: the animation stops', (t) async {
    await t.pumpWidget(
      _app(const TashilLoadingIndicator(), reduceMotion: true),
    );
    expect(_tickerEnabled(t), isFalse);
    // Nothing keeps scheduling frames, so the tree settles.
    await t.pumpAndSettle();
  });

  testWidgets('screen reader: translated label in a live region', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      _app(const TashilLoadingIndicator(), locale: const Locale('en')),
    );
    expect(find.bySemanticsLabel('Loading...'), findsOneWidget);
    expect(
      t.getSemantics(find.byType(TashilLoadingIndicator)),
      matchesSemantics(label: 'Loading...', isLiveRegion: true),
    );
    handle.dispose();
  });

  testWidgets('contained sits on a primaryContainer stadium', (t) async {
    await t.pumpWidget(_app(const TashilLoadingIndicator(contained: true)));
    final theme = TashilTheme.light().colorScheme;
    final box = t.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(LoadingIndicator),
        matching: find.byType(DecoratedBox),
      ),
    );
    final d = box.decoration as ShapeDecoration;
    expect(d.color, theme.primaryContainer);
    expect(d.shape, isA<StadiumBorder>());
  });
}
