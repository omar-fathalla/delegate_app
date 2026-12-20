import 'dart:io';

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1075: on a 360dp phone at 200% font, English, the HR bar's first
/// label «Attendance» broke inside the word («Attendan / ce»). The bar caps
/// its labels at 1.3x and a destination is 72dp wide, so every label must
/// fit one line there. The labels are the ones `hr_main_screen.dart` uses.
void main() {
  List<String> labels(AppLocalizations l10n) => [
    l10n.hrShellNavAttendance,
    l10n.companyDelegates,
    l10n.hrShellNavMap,
    l10n.hrShellNavRequests,
    l10n.hrShellNavMore,
  ];

  test('the HR bar uses the short attendance label', () {
    final src = File(
      'lib/features/hr/presentation/pages/hr_main_screen.dart',
    ).readAsStringSync();
    final bar = src.substring(src.indexOf('bottomNavigationBar: isWideScreen'));
    expect(bar, contains('label: l10n.hrShellNavAttendance'));
    expect(
      bar.substring(0, bar.indexOf('hrShellNavMore')),
      isNot(contains('label: l10n.attendance,')),
    );
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'every label is one line: 360dp ${locale.languageCode} x$scale',
        (tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          late AppLocalizations l10n;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme(),
              locale: locale,
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Builder(
                builder: (context) {
                  l10n = AppLocalizations.of(context)!;
                  return Scaffold(
                    bottomNavigationBar: NavigationBar(
                      selectedIndex: 0,
                      destinations: [
                        for (final label in labels(l10n))
                          NavigationDestination(
                            icon: const Icon(Icons.circle_outlined),
                            label: label,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (final label in labels(l10n)) {
            final paragraph = tester.renderObject<RenderParagraph>(
              find.text(label),
            );
            final lines = paragraph
                .getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: label.length),
                )
                .map((b) => b.top.round())
                .toSet();
            expect(lines, hasLength(1), reason: '«$label» wraps');
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
