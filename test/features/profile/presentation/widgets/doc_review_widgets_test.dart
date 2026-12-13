import 'dart:io';

import 'package:delegate_app/features/profile/presentation/widgets/doc_review_widgets.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-933: rejecting a document with no reason closed the dialog silently,
/// and the broken-image card said «فشل التحميل» in English too.
Widget _app(Locale locale, Widget child) => MaterialApp(
  locale: locale,
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

String? _popped;
bool _closed = false;

Widget _opener() => Builder(
  builder: (context) => TextButton(
    onPressed: () async {
      _popped = await showDialog<String>(
        context: context,
        builder: (_) => const DocRejectReasonDialog(),
      );
      _closed = true;
    },
    child: const Text('open'),
  ),
);

TextButton _confirm(WidgetTester t) =>
    t.widget<TextButton>(find.byKey(DocRejectReasonDialog.confirmKey));

void main() {
  setUp(() {
    _popped = null;
    _closed = false;
  });

  testWidgets('Reject stays disabled for an empty or blank reason', (t) async {
    await t.pumpWidget(_app(const Locale('en'), _opener()));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();

    expect(_confirm(t).onPressed, isNull);
    await t.enterText(find.byKey(DocRejectReasonDialog.fieldKey), '   ');
    await t.pump();
    expect(_confirm(t).onPressed, isNull);
    await t.tap(find.byKey(DocRejectReasonDialog.confirmKey));
    await t.pumpAndSettle();
    expect(find.byType(DocRejectReasonDialog), findsOneWidget);
    expect(_closed, isFalse);
  });

  testWidgets('Reject pops the trimmed reason once one is written', (t) async {
    await t.pumpWidget(_app(const Locale('en'), _opener()));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();

    await t.enterText(
      find.byKey(DocRejectReasonDialog.fieldKey),
      '  blurry photo  ',
    );
    await t.pump();
    expect(_confirm(t).onPressed, isNotNull);
    await t.tap(find.byKey(DocRejectReasonDialog.confirmKey));
    await t.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_popped, 'blurry photo');
  });

  testWidgets('Cancel pops null', (t) async {
    await t.pumpWidget(_app(const Locale('en'), _opener()));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_popped, isNull);
  });

  for (final (locale, text) in [
    (const Locale('en'), "Couldn't load image"),
    (const Locale('ar'), 'تعذّر تحميل الصورة'),
  ]) {
    testWidgets('broken image card text in ${locale.languageCode}', (t) async {
      await t.pumpWidget(
        _app(
          locale,
          const Center(
            child: SizedBox(width: 90, height: 110, child: DocImageLoadError()),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
      expect(find.text('فشل التحميل'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('broken image card fits a short cell at 2x text', (t) async {
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: _app(
          const Locale('en'),
          const Center(
            child: SizedBox(width: 80, height: 60, child: DocImageLoadError()),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text("Couldn't load image"), findsOneWidget);
  });

  test('profile screen uses the shared widgets, no hard-coded Arabic', () {
    final src = File(
      'lib/features/profile/presentation/pages/profile_screen.dart',
    ).readAsStringSync();
    expect(src, isNot(contains('فشل التحميل')));
    expect(src, contains('const DocRejectReasonDialog()'));
    expect(src, contains('const DocImageLoadError()'));
  });
}
