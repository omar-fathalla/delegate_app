import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/delegate_tasks_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockBloc extends MockBloc<DelegateTasksEvent, DelegateTasksState>
    implements DelegateTasksBloc {}

class _FakeDelegate extends Fake implements Delegate {
  @override
  String get uid => 'del-1';
  @override
  String get organizationUID => 'o1';
  @override
  String get companyUID => 'c1';
  @override
  UserRole get role => UserRole.delegate;
}

/// TAS-1108: «اتنفذت» on a card is the finish time only, never the due date.
void main() {
  TaskEntity task(TaskStatus status, {DateTime? completedAt}) => TaskEntity(
    uid: 't1',
    title: 'Visit',
    description: 'Body',
    priority: TaskPriority.medium,
    status: status,
    assignedTo: 'del-1',
    assignedToName: 'Del',
    companyId: 'c1',
    createdBy: 'sup-1',
    createdByName: 'Sup',
    dueDate: DateTime(2026, 12, 23),
    createdAt: DateTime(2026, 12, 19),
    completedAt: completedAt,
  );

  Future<void> pumpDone(WidgetTester tester, TaskEntity t) async {
    final bloc = _MockBloc();
    whenListen(
      bloc,
      const Stream<DelegateTasksState>.empty(),
      initialState: DelegateTasksLoaded(tasks: [t], hasReachedMax: true),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<DelegateTasksBloc>.value(
          value: bloc,
          child: DelegateTasksScreen(delegate: _FakeDelegate()),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('tasks_filter_done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task_card_t1')), findsOneWidget);
  }

  // Locale digits differ, so match the day either way.
  Finder day(String latin, String arabic) =>
      find.textContaining(RegExp('($latin|$arabic) ديسمبر'));

  testWidgets('a finished task shows the day it was finished', (tester) async {
    await pumpDone(
      tester,
      task(TaskStatus.completed, completedAt: DateTime(2026, 12, 22, 2)),
    );
    expect(find.text('اتنفذت'), findsOneWidget);
    expect(day('22', '٢٢'), findsOneWidget);
    expect(day('23', '٢٣'), findsNothing);
  });

  testWidgets('an old finished task without a time shows no date', (
    tester,
  ) async {
    await pumpDone(tester, task(TaskStatus.completed));
    expect(find.text('اتنفذت'), findsNothing);
    expect(day('23', '٢٣'), findsNothing);
  });

  testWidgets('a cancelled task is never «اتنفذت»', (tester) async {
    await pumpDone(tester, task(TaskStatus.cancelled));
    expect(find.text('اتنفذت'), findsNothing);
    expect(day('23', '٢٣'), findsNothing);
  });

  // TAS-1175: «المفتوحة» filters what is loaded, so a first page of finished
  // tasks left an empty list that could not scroll to the next page.
  testWidgets('no open task on this page: the next page loads by itself', (
    tester,
  ) async {
    registerFallbackValue(
      const LoadMoreDelegateTasksRequested(
        organizationId: '',
        delegateId: '',
        companyId: '',
        delegateRoleName: '',
      ),
    );
    Future<_MockBloc> pump({required bool last}) async {
      final bloc = _MockBloc();
      whenListen(
        bloc,
        const Stream<DelegateTasksState>.empty(),
        initialState: DelegateTasksLoaded(
          tasks: [task(TaskStatus.completed)],
          hasReachedMax: last,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider<DelegateTasksBloc>.value(
            value: bloc,
            child: DelegateTasksScreen(delegate: _FakeDelegate()),
          ),
        ),
      );
      await tester.pump();
      return bloc;
    }

    var bloc = await pump(last: false);
    verify(
      () => bloc.add(any(that: isA<LoadMoreDelegateTasksRequested>())),
    ).called(1);
    expect(find.byKey(const Key('tasks_empty')), findsNothing);

    bloc = await pump(last: true);
    verifyNever(
      () => bloc.add(any(that: isA<LoadMoreDelegateTasksRequested>())),
    );
    expect(find.byKey(const Key('tasks_empty')), findsOneWidget);
  });
}
