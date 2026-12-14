// TAS-1001: the add-delegate submit button had a fixed 56dp height, so at a
// 200% font its label (two lines in English and in Arabic) was cut at the
// bottom. The button now keeps a 56dp minimum and grows with its label.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester t, {
  required Locale locale,
  required double scale,
  required double width,
  required bool isFree,
  required bool isBusy,
}) async {
  t.view.physicalSize = const Size(800, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: AddDelegateSubmitButton(isFree: isFree, isBusy: isBusy),
          ),
        ),
      ),
    ),
  );
  // The busy button spins forever: no pumpAndSettle.
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  const states = [
    (name: 'paid', isFree: false, isBusy: false),
    (name: 'free', isFree: true, isBusy: false),
    (name: 'busy', isFree: false, isBusy: true),
  ];

  for (final locale in const [Locale('en'), Locale('ar')]) {
    // 340 is the desktop bottom bar (add_delegate_form_screen.dart).
    for (final width in const [340.0, 360.0, 411.0]) {
      for (final scale in const [1.0, 2.0]) {
        for (final s in states) {
          final tag =
              '${locale.languageCode} ${width.toInt()}dp x$scale ${s.name}';
          testWidgets('label stays inside the button ($tag)', (t) async {
            await _pump(
              t,
              locale: locale,
              scale: scale,
              width: width,
              isFree: s.isFree,
              isBusy: s.isBusy,
            );
            expect(t.takeException(), isNull, reason: tag);
            final button = t.getRect(find.byType(FilledButton));
            // The label's paragraph (the icon is a RichText too).
            final labelFinder = find.descendant(
              of: find.descendant(
                of: find.byType(FilledButton),
                matching: find.byType(Text),
              ),
              matching: find.byType(RichText),
            );
            final label = t.getRect(labelFinder);
            final paragraph = t.renderObject<RenderParagraph>(labelFinder);
            // The whole label's height at its laid-out width: a fixed-height
            // button squeezes the paragraph below it and cuts the text.
            final needed = paragraph.getMinIntrinsicHeight(
              paragraph.size.width,
            );
            expect(button.height, greaterThanOrEqualTo(56), reason: tag);
            expect(
              paragraph.size.height,
              greaterThanOrEqualTo(needed - 0.01),
              reason:
                  '$tag: label needs $needed, gets ${paragraph.size.height}',
            );
            expect(
              label.top >= button.top - 0.01 &&
                  label.bottom <= button.bottom + 0.01,
              isTrue,
              reason: '$tag: label $label leaves the button $button',
            );
          });
        }
      }
    }
  }
}
