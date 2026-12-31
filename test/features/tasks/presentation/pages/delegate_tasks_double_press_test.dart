import 'dart:async';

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

/// TAS-1182: Start in the list saves (and tells the sender) once, however
/// often it is pressed before the save answers.
void main() {
  setUpAll(
    () => registerFallbackValue(
      const UpdateTaskStatusRequested(
        organizationId: '',
        taskId: '',
        newStatus: TaskStatus.inProgress,
      ),
    ),
  );

  testWidgets('one save per press until it answers', (tester) async {
    final task = TaskEntity(
      uid: 't1',
      title: 'Visit',
      description: 'Body',
      priority: TaskPriority.medium,
      status: TaskStatus.pending,
      assignedTo: 'del-1',
      assignedToName: 'Del',
      companyId: 'c1',
      createdBy: 'sup-1',
      createdByName: 'Sup',
      dueDate: DateTime.now().add(const Duration(days: 2)),
      createdAt: DateTime(2026, 12, 19),
    );
    final list = DelegateTasksLoaded(tasks: [task], hasReachedMax: true);
    final states = StreamController<DelegateTasksState>.broadcast();
    addTearDown(states.close);
    final bloc = _MockBloc();
    whenListen(bloc, states.stream, initialState: list);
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
    await tester.pumpAndSettle();

    final start = find.byKey(const ValueKey('task_quick_inProgress_t1'));
    int saves() => verify(
      () => bloc.add(any(that: isA<UpdateTaskStatusRequested>())),
    ).callCount;

    Future<void> press() async {
      await tester.tap(find.byKey(const ValueKey('task_menu_t1')));
      await tester.pumpAndSettle();
      await tester.tap(start);
      await tester.pumpAndSettle();
    }

    await press();
    await press();
    expect(saves(), 1);

    // It failed: the delegate can press again.
    states
      ..add(const DelegateTasksError(message: 'offline', fromSave: true))
      ..add(list);
    await tester.pumpAndSettle();
    await press();
    expect(saves(), 1);
  });
}
