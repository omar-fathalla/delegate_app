// TAS-637: TashilCopyIconButton copies, confirms in place (check icon +
// «تم النسخ» tooltip for 2 s), announces a fixed text and never the copied
// value, and is safe to dispose while the 2 s timer is running.
import 'package:delegate_app/core/design/widgets/copy_icon_button.dart';
import 'package:delegate_app/core/services/sensitive_clipboard.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _secret = 'JBSWY3DPEHPK3PXP';

/// Records what Clipboard.setData sends to the platform.
List<String> _mockClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

Widget _host({bool show = true}) => MaterialApp(
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: Center(
        child: show
            ? const TashilCopyIconButton(
                text: _secret,
                tooltip: 'نسخ المفتاح',
                announcement: 'تم نسخ المفتاح',
              )
            : const SizedBox.shrink(),
      ),
    ),
  ),
);

void main() {
  testWidgets('copies, shows the check for 2 s, then goes back', (
    tester,
  ) async {
    final copied = _mockClipboard(tester);
    await tester.pumpWidget(_host());

    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    expect(find.byTooltip('نسخ المفتاح'), findsOneWidget);

    await tester.tap(find.byType(IconButton));
    await tester.pump();

    expect(copied, [_secret]);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byIcon(Icons.copy_rounded), findsNothing);
    expect(find.byTooltip('تم النسخ'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    expect(find.byTooltip('نسخ المفتاح'), findsOneWidget);
  });

  testWidgets('announces the fixed text, never the copied value', (
    tester,
  ) async {
    _mockClipboard(tester);
    await tester.pumpWidget(_host());

    await tester.tap(find.byType(IconButton));
    await tester.pump();

    final announcements = tester.takeAnnouncements();
    expect(announcements.map((a) => a.message), ['تم نسخ المفتاح']);
    expect(announcements.single.textDirection, TextDirection.rtl);
    for (final a in announcements) {
      expect(a.message, isNot(contains(_secret)));
    }
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('removing the button before 2 s throws nothing', (tester) async {
    _mockClipboard(tester);
    await tester.pumpWidget(_host());

    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.pumpWidget(_host(show: false));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  // TAS-829: a sensitive copy goes through the Android channel that sets
  // EXTRA_IS_SENSITIVE; otherwise (and on failure) Clipboard.setData.
  group('sensitive', () {
    Widget sensitiveHost() => const MaterialApp(
      home: Scaffold(
        body: Center(
          child: TashilCopyIconButton(
            text: _secret,
            tooltip: 'نسخ المفتاح',
            announcement: 'تم نسخ المفتاح',
            sensitive: true,
          ),
        ),
      ),
    );

    List<String> mockSensitive(WidgetTester tester, {Object? error}) {
      final sent = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SensitiveClipboard.channel,
        (call) async {
          if (error != null) throw error;
          expect(call.method, 'copy');
          sent.add((call.arguments as Map)['text'] as String);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SensitiveClipboard.channel,
          null,
        ),
      );
      return sent;
    }

    testWidgets(
      'on Android uses the sensitive channel, not Clipboard.setData',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final copied = _mockClipboard(tester);
        final sent = mockSensitive(tester);
        await tester.pumpWidget(sensitiveHost());
        await tester.tap(find.byType(IconButton));
        await tester.pump();
        expect(sent, [_secret]);
        expect(copied, isEmpty);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('on iOS stays on Clipboard.setData', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final copied = _mockClipboard(tester);
      final sent = mockSensitive(tester);
      await tester.pumpWidget(sensitiveHost());
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(sent, isEmpty);
      expect(copied, [_secret]);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a failing channel falls back to Clipboard.setData and still '
        'shows the check', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final copied = _mockClipboard(tester);
      mockSensitive(tester, error: PlatformException(code: 'copy_failed'));
      await tester.pumpWidget(sensitiveHost());
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(copied, [_secret]);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a missing channel (old native build) falls back too', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final copied = _mockClipboard(tester);
      mockSensitive(tester, error: MissingPluginException());
      await tester.pumpWidget(sensitiveHost());
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(copied, [_secret]);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('not sensitive on Android stays on Clipboard.setData', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final copied = _mockClipboard(tester);
      final sent = mockSensitive(tester);
      await tester.pumpWidget(_host());
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(sent, isEmpty);
      expect(copied, [_secret]);
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
