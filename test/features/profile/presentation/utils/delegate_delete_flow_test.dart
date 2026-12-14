// TAS-667: the profile delete shows success only on a full delete, a
// "partial delete" message (screen closes with true) when cleanup failed,
// an error (screen stays) when the delete itself failed, and never opens the
// loading dialog offline.
import 'dart:async';

import 'package:delegate_app/features/profile/data/delete_delegate_records.dart';
import 'package:delegate_app/features/profile/presentation/utils/delegate_delete_flow.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Completer<Object?> popped;
  late DelegateDeleteOutcome? outcome;
  late int deleteCalls;
  late int clearedCache;

  Future<void> pumpAndRun(
    WidgetTester tester, {
    bool online = true,
    bool settle = true,
    required Future<DelegateDeleteResult> Function() delete,
  }) async {
    popped = Completer<Object?>();
    outcome = null;
    deleteCalls = 0;
    clearedCache = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (home) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  final r = await Navigator.of(home).push<Object?>(
                    MaterialPageRoute(
                      builder: (profile) => Scaffold(
                        body: TextButton(
                          onPressed: () async {
                            outcome = await runDelegateDeleteFlow(
                              profile,
                              isArabic: true,
                              isOnline: () async => online,
                              onDeleted: () => clearedCache++,
                              delete: () {
                                deleteCalls++;
                                return delete();
                              },
                            );
                          },
                          child: const Text('delete'),
                        ),
                      ),
                    ),
                  );
                  popped.complete(r);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('delete'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  final boom = StateError('boom');

  testWidgets('full delete: success, screen closes with true', (tester) async {
    await pumpAndRun(
      tester,
      delete: () async => const DelegateDeleteResult([]),
    );
    expect(outcome, DelegateDeleteOutcome.deleted);
    expect(find.text('تم حذف المندوب بنجاح'), findsOneWidget);
    expect(popped.isCompleted, isTrue);
    expect(await popped.future, isTrue);
    expect(clearedCache, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('partial delete: no success text, problem number, closes true', (
    tester,
  ) async {
    await pumpAndRun(
      tester,
      delete: () async => DelegateDeleteResult([
        DelegateDeleteStepError(
          DelegateDeleteStep.groupCopies,
          boom,
          StackTrace.current,
        ),
      ]),
    );
    expect(outcome, DelegateDeleteOutcome.partial);
    expect(find.text('تم حذف المندوب بنجاح'), findsNothing);
    expect(
      find.textContaining('اتحذف المندوب، بس فيه بيانات ماتمسحتش'),
      findsOneWidget,
    );
    expect(find.textContaining('الرقم'), findsOneWidget);
    expect(await popped.future, isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('delete fails: error, dialog closed, screen stays open', (
    tester,
  ) async {
    await pumpAndRun(tester, delete: () async => throw boom);
    expect(outcome, DelegateDeleteOutcome.failed);
    expect(find.textContaining('حصلت مشكلة'), findsOneWidget);
    expect(find.text('تم حذف المندوب بنجاح'), findsNothing);
    expect(popped.isCompleted, isFalse);
    expect(find.text('delete'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(clearedCache, 0);
  });

  testWidgets('offline: message, no dialog, nothing deleted', (tester) async {
    await pumpAndRun(
      tester,
      online: false,
      delete: () async => const DelegateDeleteResult([]),
    );
    expect(outcome, DelegateDeleteOutcome.offline);
    expect(deleteCalls, 0);
    expect(find.textContaining('مفيش نت'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(popped.isCompleted, isFalse);
  });
  testWidgets('back button during the delete keeps the dialog and the '
      'profile; the result still closes the profile with true', (tester) async {
    final pending = Completer<DelegateDeleteResult>();
    await pumpAndRun(tester, settle: false, delete: () => pending.future);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(popped.isCompleted, isFalse);
    pending.complete(const DelegateDeleteResult([]));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(await popped.future, isTrue);
  });
}
