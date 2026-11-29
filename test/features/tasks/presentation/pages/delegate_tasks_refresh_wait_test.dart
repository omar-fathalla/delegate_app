import 'dart:async';

import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/delegate_tasks_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-498: pull-to-refresh ends with the refresh itself, not with a page
/// load or a save that lands first, and not with a failed save.
void main() {
  late StreamController<DelegateTasksState> states;
  late bool done;

  setUp(() {
    states = StreamController<DelegateTasksState>();
    done = false;
    waitForTasksRefresh(states.stream).then((_) => done = true);
  });

  tearDown(() => states.close());

  Future<void> push(DelegateTasksState s) async {
    states.add(s);
    await Future<void>.delayed(Duration.zero);
  }

  test('a list before the refresh starts loading does not end it', () async {
    await push(const DelegateTasksLoaded(tasks: []));
    expect(done, isFalse);
    await push(const DelegateTasksLoading());
    expect(done, isFalse);
    await push(const DelegateTasksLoaded(tasks: [], hasReachedMax: true));
    expect(done, isTrue);
  });

  test('a failed save during the refresh does not end it', () async {
    await push(const DelegateTasksLoading());
    await push(const DelegateTasksError(message: 'x', fromSave: true));
    expect(done, isFalse);
    await push(const DelegateTasksLoaded(tasks: []));
    expect(done, isTrue);
  });

  test('a failed load ends it', () async {
    await push(const DelegateTasksLoading());
    await push(const DelegateTasksError(message: 'x'));
    expect(done, isTrue);
  });
}
