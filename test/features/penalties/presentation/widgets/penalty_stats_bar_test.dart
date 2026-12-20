// TAS-1012: the figures above the admin penalties list (Count / Total /
// Awaiting action) ran past the bar on 360dp in English when the total had
// two currencies: «Awaiting action» was cut at the bar's end edge. Every
// figure now has a share of the width and wraps inside it.
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_stats_bar.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _twoCurrencies = '78,403.00 EGP · 200.00 AED';

Future<void> _pump(
  WidgetTester t, {
  required Locale locale,
  required double width,
  double scale = 1.0,
}) async {
  t.view.physicalSize = Size(width, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final l10n = lookupAppLocalizations(locale);
  await t.pumpWidget(
    MaterialApp(
      theme: TashilTheme.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 800),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: Column(
            children: [
              PenaltyStatsBar(
                stats: [
                  PenaltyStat(
                    label: l10n.penCount,
                    value: '1234',
                    icon: Icons.receipt_long_rounded,
                    color: Colors.black,
                    flex: 2,
                  ),
                  PenaltyStat(
                    label: l10n.total,
                    value: _twoCurrencies,
                    icon: Icons.monetization_on_rounded,
                    color: Colors.black,
                    flex: 4,
                  ),
                  PenaltyStat(
                    label: l10n.penAwaitingAction,
                    value: '17',
                    icon: Icons.hourglass_top_rounded,
                    color: Colors.black,
                    flex: 3,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    for (final (width, scale) in const [
      (360.0, 1.0),
      (360.0, 1.3),
      (320.0, 1.0),
      (411.0, 1.0),
    ]) {
      testWidgets(
        '${locale.languageCode} ${width.toInt()}dp x$scale: every figure '
        'stays inside the bar, «Awaiting action» in full',
        (t) async {
          await _pump(t, locale: locale, width: width, scale: scale);
          expect(t.takeException(), isNull);

          final l10n = lookupAppLocalizations(locale);
          final bar = t.getRect(
            find.byKey(const ValueKey('penalty_stats_bar')),
          );
          for (final text in [
            l10n.penCount,
            l10n.total,
            l10n.penAwaitingAction,
            '1234',
            _twoCurrencies,
            '17',
          ]) {
            final f = find.text(text);
            expect(f, findsOneWidget, reason: text);
            final r = t.getRect(f);
            expect(r.left, greaterThanOrEqualTo(bar.left - 0.5), reason: text);
            expect(r.right, lessThanOrEqualTo(bar.right + 0.5), reason: text);
          }

          // The label is not cut with an ellipsis at 360dp and wider.
          if (width >= 360 && scale == 1.0) {
            final label = t.renderObject<RenderParagraph>(
              find.text(l10n.penAwaitingAction),
            );
            expect(label.didExceedMaxLines, isFalse);
            final total = t.renderObject<RenderParagraph>(
              find.text(_twoCurrencies),
            );
            expect(total.didExceedMaxLines, isFalse);
          }
        },
      );
    }
  }
}
