import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_pagination_result.dart';
import 'package:delegate_app/features/attendance/domain/repositories/attendance_repository.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history_paginated.dart';
import 'package:delegate_app/features/attendance/presentation/shift_tracking_keeper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _FakeTracking implements KeptTracking {
  @override
  bool isTracking = false;
  @override
  int session = 0;
  bool stale = false;
  final starts = <DateTime?>[];
  final restarts = <DateTime?>[];
  int stops = 0;
  void Function()? onStart;

  @override
  bool isStaleAt(DateTime now) => stale;

  @override
  Future<void> start({
    required String delegateId,
    DateTime? shiftCheckInTime,
  }) async {
    starts.add(shiftCheckInTime);
    onStart?.call();
    session++;
    isTracking = true;
  }

  @override
  Future<void> restart({
    required String delegateId,
    DateTime? shiftCheckInTime,
  }) async {
    restarts.add(shiftCheckInTime);
    session += 2;
    stale = false;
  }

  @override
  void stop() {
    stops++;
    session++;
    isTracking = false;
  }
}

class _MockRepo extends Mock implements AttendanceRepository {}

/// TAS-708: tracking comes back for an open shift when the app opens on any
/// tab, from the shift's fresh history, with its check-in time.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final checkIn = DateTime.now().subtract(const Duration(hours: 2));
  final open = Attendance(
    id: 'a1',
    userId: 'd1',
    organizationId: 'o1',
    checkInTime: checkIn,
  );
  final closed = Attendance(
    id: 'a0',
    userId: 'd1',
    organizationId: 'o1',
    checkInTime: checkIn,
    checkOutTime: checkIn.add(const Duration(hours: 1)),
  );

  late _FakeTracking tracking;
  setUp(() => tracking = _FakeTracking());

  ShiftTrackingKeeper keeper(
    Future<Attendance?> Function() load, {
    bool allowed = true,
    bool live = true,
  }) => ShiftTrackingKeeper(
    delegateId: 'd1',
    loadOpenShift: load,
    tracking: tracking,
    locationAllowed: () async => allowed,
    liveTrackingEnabled: live,
  );

  test(
    'cold start with an open shift: one start, with its check-in time',
    () async {
      final k = keeper(() async => open);
      await k.check();
      await k.check();
      expect(tracking.starts, [checkIn]);
    },
  );

  test('no open shift: no start, and a session still on stops', () async {
    await keeper(() async => null).check();
    expect(tracking.starts, isEmpty);
    expect(tracking.stops, 0);

    tracking.isTracking = true;
    await keeper(() async => null).check();
    expect(tracking.stops, 1);
  });

  test('history not loaded: nothing changes', () async {
    tracking.isTracking = true;
    await keeper(() async => throw StateError('offline')).check();
    expect(tracking.stops, 0);
    tracking.isTracking = false;
    await keeper(() async => throw StateError('offline')).check();
    expect(tracking.starts, isEmpty);
  });

  test('location not allowed: no start and no dialog', () async {
    await keeper(() async => open, allowed: false).check();
    expect(tracking.starts, isEmpty);
  });

  test('a silent session is restarted with the shift check-in time; a live '
      'one is left alone', () async {
    tracking.isTracking = true;
    final k = keeper(() async => open);
    await k.check();
    expect(tracking.restarts, isEmpty);
    tracking.stale = true;
    await k.check();
    expect(tracking.restarts, [checkIn]);
    expect(tracking.starts, isEmpty);
  });

  test(
    'a silent session after the shift closed stops, never restarts',
    () async {
      tracking
        ..isTracking = true
        ..stale = true;
      await keeper(() async => null).check();
      expect(tracking.stops, 1);
      expect(tracking.restarts, isEmpty);
    },
  );

  test('back to the foreground checks again', () async {
    var shift = open;
    final k = keeper(() async => shift);
    await k.check();
    tracking.stop();
    k.didChangeAppLifecycleState(AppLifecycleState.paused);
    await pumpEventQueue();
    expect(tracking.starts.length, 1);
    k.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(tracking.starts.length, 2);
    shift = closed;
  });

  test('web or tracking off: nothing', () async {
    await keeper(() async => open, live: false).check();
    expect(tracking.starts, isEmpty);
  });

  test('disposed while loading: no start', () async {
    late ShiftTrackingKeeper k;
    k = keeper(() async {
      k.dispose();
      return open;
    });
    await k.check();
    expect(tracking.starts, isEmpty);
  });

  group('review 1: the engine changed while the history loaded', () {
    test('a check-in starts a session during the load: no stop', () async {
      await keeper(() async {
        // The data source starts tracking for the new check-in.
        await tracking.start(delegateId: 'd1', shiftCheckInTime: checkIn);
        return null; // history read before the check-in was written
      }).check();
      expect(tracking.stops, 0);
      expect(tracking.isTracking, isTrue);
    });

    test('a check-out stops the session during the load: no start', () async {
      tracking.isTracking = true;
      await keeper(() async {
        tracking.stop();
        return open; // history read before the check-out
      }).check();
      expect(tracking.starts, isEmpty);
    });

    test('a restart elsewhere during the load: no second restart', () async {
      tracking
        ..isTracking = true
        ..stale = true;
      await keeper(() async {
        tracking.session++;
        return open;
      }).check();
      expect(tracking.restarts, isEmpty);
    });
  });

  test('TAS-788: permission granted in the screen\'s dialog: the resume '
      'after it starts tracking', () async {
    var allowed = false;
    final k = ShiftTrackingKeeper(
      delegateId: 'd1',
      loadOpenShift: () async => open,
      tracking: tracking,
      locationAllowed: () async => allowed,
      liveTrackingEnabled: true,
    );
    await k.check();
    expect(tracking.starts, isEmpty);
    // The system dialog pauses the app; the delegate allows; it resumes.
    k.didChangeAppLifecycleState(AppLifecycleState.inactive);
    allowed = true;
    k.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(tracking.starts, [checkIn]);
    k.dispose();
  });

  test('TAS-788 review: a check during a running check runs once more '
      'after it', () async {
    final gate = Completer<void>();
    var loads = 0;
    var allowed = false;
    final k = ShiftTrackingKeeper(
      delegateId: 'd1',
      loadOpenShift: () async {
        loads++;
        if (loads == 1) await gate.future;
        return open;
      },
      tracking: tracking,
      locationAllowed: () async => allowed,
      liveTrackingEnabled: true,
    );
    final startedAtLoad = <int>[];
    tracking.onStart = () => startedAtLoad.add(loads);
    final first = k.check();
    await pumpEventQueue();
    // The resume after the permission dialog, while the first still loads.
    allowed = true;
    await k.check();
    await k.check();
    expect(loads, 1);
    // TAS-790: the session moved while the first check loaded, so the
    // first check stops at its session guard and the start must come
    // from the check that runs after it.
    tracking.session++;
    gate.complete();
    await first;
    expect(loads, 2);
    expect(tracking.starts, [checkIn]);
    expect(startedAtLoad, [2]);
    k.dispose();
  });

  group('openShiftFrom', () {
    late _MockRepo repo;
    setUp(() {
      repo = _MockRepo();
    });

    void answer(Either<Failure, AttendancePaginationResult> r) => when(
      () => repo.getHistoryPaginated(
        any(),
        any(),
        nationalityID: any(named: 'nationalityID'),
        phoneNumber: any(named: 'phoneNumber'),
        limit: any(named: 'limit'),
        lastDoc: any(named: 'lastDoc'),
      ),
    ).thenAnswer((_) async => r);

    Future<Attendance?> load() =>
        openShiftFrom(GetHistoryPaginated(repo), userId: 'd1')();

    test('the active item, cross-org', () async {
      answer(
        Right(
          AttendancePaginationResult(
            items: [closed, open],
            hasReachedMax: true,
          ),
        ),
      );
      expect(await load(), open);
      verify(
        () => repo.getHistoryPaginated(
          'd1',
          '',
          nationalityID: any(named: 'nationalityID'),
          phoneNumber: any(named: 'phoneNumber'),
          limit: 20,
          lastDoc: any(named: 'lastDoc'),
        ),
      ).called(1);
    });

    test('closed only: none', () async {
      answer(
        Right(AttendancePaginationResult(items: [closed], hasReachedMax: true)),
      );
      expect(await load(), isNull);
    });

    test('a failure throws (unknown, not "no shift")', () async {
      answer(const Left(ServerFailure('down')));
      expect(load(), throwsStateError);
    });
  });
}
