import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/tracking/presentation/widgets/tracking_stats_overview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';

/// TAS-602 review (Grok, 30 Nov): the five tracking stat cards on a 360dp
/// phone in RTL: no overflow, every title shown whole (two lines allowed),
/// the selected card in the primary container like the attendance tab, and
/// primary / onPrimary icons (TAS-384).
void main() {
  Future<ColorScheme> pump(WidgetTester t, {double width = 360}) async {
    t.view.physicalSize = Size(width, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final theme = AppTheme.lightTheme();
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: theme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TrackingStatsOverview(
                totalCount: 12,
                activeTrackingCount: 3,
                insideCount: 7,
                outsideCount: 2,
                offlineCount: 0,
                selectedFilter: 'outside',
                onFilterChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return theme.colorScheme;
  }

  testWidgets('360dp RTL: no overflow and no cut title', (t) async {
    await pump(t);
    expect(t.takeException(), isNull);
    for (final title in [
      'الإجمالي',
      'التتبع',
      'داخل',
      'خارج النطاق',
      'غير متصل',
    ]) {
      final text = find.text(title);
      expect(text, findsOneWidget, reason: title);
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: '$title is cut');
    }
  });

  testWidgets('selected card = primary container, icons primary', (t) async {
    final cs = await pump(t);
    final selected = t.widget<Material>(
      find.byKey(const ValueKey('tracking_kpi_outside')),
    );
    expect(selected.color, cs.primaryContainer);
    final other = t.widget<Material>(
      find.byKey(const ValueKey('tracking_kpi_all')),
    );
    expect(other.color, isNot(cs.primaryContainer));
    for (final icon in t.widgetList<Icon>(find.byType(Icon))) {
      expect(icon.color, cs.onPrimary);
    }
  });
}
