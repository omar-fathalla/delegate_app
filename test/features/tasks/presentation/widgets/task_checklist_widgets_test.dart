import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_checklist_widgets.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1105: the sender's step editor and the list-card progress label.
void main() {
  Future<void> pump(WidgetTester tester, Widget child, {String lang = 'en'}) {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
  }

  testWidgets('add, type, require all, remove', (tester) async {
    List<TaskChecklistItem> items = const [];
    var requireAll = false;
    await pump(
      tester,
      TaskChecklistEditor(
        initial: const [],
        requireAll: false,
        initiallyExpanded: true,
        onChanged: (i, r) {
          items = i;
          requireAll = r;
        },
      ),
    );
    await tester.tap(find.byKey(const ValueKey('task_checklist_add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task_checklist_add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task_checklist_field_0')),
      'Photo before',
    );
    await tester.enterText(
      find.byKey(const ValueKey('task_checklist_field_1')),
      'Arrange',
    );
    await tester.tap(find.byKey(const ValueKey('task_checklist_require_all')));
    await tester.pumpAndSettle();
    expect(items.map((i) => i.title), ['Photo before', 'Arrange']);
    expect(items.map((i) => i.id).toSet().length, 2);
    expect(requireAll, isTrue);
    expect(find.text('2 of 20 steps'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('task_checklist_remove_0')));
    await tester.pumpAndSettle();
    expect(items.map((i) => i.title), ['Arrange']);
  });

  testWidgets('20 steps: no more «add»', (tester) async {
    await pump(
      tester,
      TaskChecklistEditor(
        initial: [
          for (var i = 0; i < 20; i++)
            TaskChecklistItem(id: 's$i', title: '$i'),
        ],
        requireAll: false,
        onChanged: (_, _) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task_checklist_add')), findsNothing);
    expect(find.text('20 steps at most'), findsOneWidget);
  });

  testWidgets('a task for many delegates: editor closed with a hint', (
    tester,
  ) async {
    await pump(
      tester,
      TaskChecklistEditor(
        initial: const [],
        requireAll: false,
        enabled: false,
        initiallyExpanded: true,
        onChanged: (_, _) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Steps are for tasks sent to one delegate'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('task_checklist_add')), findsNothing);
  });

  testWidgets('progress label shows done/total, Arabic too', (tester) async {
    final items = [
      TaskChecklistItem(id: 'a', title: 'a', completedAt: DateTime(2026)),
      const TaskChecklistItem(id: 'b', title: 'b'),
    ];
    await pump(tester, TaskChecklistProgressLabel(items: items));
    expect(find.text('1/2'), findsOneWidget);
    await pump(tester, TaskChecklistProgressLabel(items: items), lang: 'ar');
    expect(find.text('1/2'), findsOneWidget);
    expect(find.bySemanticsLabel('1 من 2 خطوات خلصت'), findsOneWidget);
  });
}
