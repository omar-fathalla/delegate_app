// TAS-837: the «mock location mark cleared» message must show even when the
// tracking screen's State is replaced while the clear is still running
// (first clear right after a fresh login). The messenger is read before the
// await, so the old `if (mounted)` check no longer hides it.
import 'dart:async';

import 'package:delegate_app/features/tracking/presentation/pages/delegate_tracking_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Probe extends StatefulWidget {
  const _Probe(this.onReady, {super.key});
  final void Function(BuildContext) onReady;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.onReady(context),
    );
    return const SizedBox.expand();
  }
}

Future<void> _run(WidgetTester t, {required bool fail}) async {
  BuildContext? ctx;
  await t.pumpWidget(
    MaterialApp(home: Scaffold(body: _Probe((c) => ctx ??= c))),
  );
  await t.pump();
  final gate = Completer<void>();
  final done = clearMockFlagAndReport(
    messenger: ScaffoldMessenger.of(ctx!),
    clear: () => gate.future,
    successText: 'cleared ok',
    failureText: 'clear failed',
  );
  // The screen is rebuilt with a new State while the write runs.
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: _Probe((_) {}, key: UniqueKey())),
    ),
  );
  expect(ctx!.mounted, isFalse);
  fail ? gate.completeError(StateError('x')) : gate.complete();
  await done;
  await t.pumpAndSettle();
  expect(find.text(fail ? 'clear failed' : 'cleared ok'), findsOneWidget);
}

void main() {
  testWidgets(
    'success message shows after the State was replaced',
    (t) => _run(t, fail: false),
  );
  testWidgets(
    'failure message shows after the State was replaced',
    (t) => _run(t, fail: true),
  );
}
