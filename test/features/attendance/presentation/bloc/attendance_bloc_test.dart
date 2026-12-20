import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_sync_outcome.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/usecases/usecase.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_pagination_result.dart';
import 'package:delegate_app/features/attendance/domain/usecases/check_in.dart';
import 'package:delegate_app/features/attendance/domain/usecases/check_out.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history_paginated.dart';
import 'package:delegate_app/features/attendance/domain/usecases/sync_attendance.dart';
import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart'
    show AttendanceSyncNotice, attendanceSyncNotice;
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/features/attendance/data/repositories/attendance_repository_impl.dart'
    show OfflineAttendanceRejected, OfflineSyncStopped;
import 'package:mocktail/mocktail.dart';

class MockCheckIn extends Mock implements CheckIn {}

class MockCheckOut extends Mock implements CheckOut {}

class MockGetHistory extends Mock implements GetHistory {}

class MockSyncAttendance extends Mock implements SyncAttendance {}

class MockGetHistoryPaginated extends Mock implements GetHistoryPaginated {}

class FakeCheckInParams extends Fake implements CheckInParams {}

class FakeCheckOutParams extends Fake implements CheckOutParams {}

class FakeGetHistoryParams extends Fake implements GetHistoryParams {}

class FakeGetHistoryPaginatedParams extends Fake
    implements GetHistoryPaginatedParams {}

class FakeNoParams extends Fake implements NoParams {}

void main() {
  late AttendanceBloc bloc;
  late MockCheckIn mockCheckIn;
  late MockCheckOut mockCheckOut;
  late MockGetHistory mockGetHistory;
  late MockSyncAttendance mockSyncAttendance;
  late MockGetHistoryPaginated mockGetHistoryPaginated;

  final tCheckInTime = DateTime.now().subtract(const Duration(hours: 1));

  final tAttendance = Attendance(
    id: 'att-1',
    userId: 'user-1',
    organizationId: 'org-1',
    checkInTime: tCheckInTime,
    latitude: 30.0444,
    longitude: 31.2357,
    branchName: 'فرع القاهرة',
  );

  final tAttendanceWithCheckOut = Attendance(
    id: 'att-1',
    userId: 'user-1',
    organizationId: 'org-1',
    checkInTime: tCheckInTime,
    checkOutTime: tCheckInTime.add(const Duration(hours: 8)),
    latitude: 30.0444,
    longitude: 31.2357,
    branchName: 'فرع القاهرة',
  );

  final tHistory = [tAttendance, tAttendanceWithCheckOut];

  setUpAll(() {
    registerFallbackValue(FakeCheckInParams());
    registerFallbackValue(FakeCheckOutParams());
    registerFallbackValue(FakeGetHistoryParams());
    registerFallbackValue(FakeGetHistoryPaginatedParams());
    registerFallbackValue(FakeNoParams());
    registerFallbackValue(const SyncAttendanceParams(userId: 'u1'));
  });

  setUp(() {
    AttendanceBloc.clearCache();
    mockCheckIn = MockCheckIn();
    mockCheckOut = MockCheckOut();
    mockGetHistory = MockGetHistory();
    mockSyncAttendance = MockSyncAttendance();
    mockGetHistoryPaginated = MockGetHistoryPaginated();
    bloc = AttendanceBloc(
      checkIn: mockCheckIn,
      checkOut: mockCheckOut,
      getHistory: mockGetHistory,
      getHistoryPaginated: mockGetHistoryPaginated,
      syncAttendance: mockSyncAttendance,
    );
  });

  tearDown(() {
    bloc.close();
  });

  test('initial state should be AttendanceInitial', () {
    expect(bloc.state, AttendanceInitial());
  });

  group('CheckInRequested', () {
    blocTest<AttendanceBloc, AttendanceState>(
      'emits [Loading, CheckedIn] on successful check-in',
      build: () {
        when(
          () => mockCheckIn(any()),
        ).thenAnswer((_) async => Right(tAttendance));
        return bloc;
      },
      act: (bloc) => bloc.add(
        const CheckInRequested(
          userId: 'user-1',
          companyId: 'comp-1',
          organizationId: 'org-1',
          deviceInfo: 'Samsung Galaxy',
          lat: 30.0444,
          long: 31.2357,
          branchName: 'فرع القاهرة',
        ),
      ),
      expect: () => [
        AttendanceLoading(),
        AttendanceCheckedIn(attendance: tAttendance),
      ],
      verify: (_) {
        verify(() => mockCheckIn(any())).called(1);
      },
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'emits [Loading, Error] when check-in fails (outside geofence)',
      build: () {
        when(() => mockCheckIn(any())).thenAnswer(
          (_) async => const Left(ServerFailure('أنت خارج نطاق الفرع')),
        );
        return bloc;
      },
      act: (bloc) => bloc.add(
        const CheckInRequested(
          userId: 'user-1',
          companyId: 'comp-1',
          organizationId: 'org-1',
          deviceInfo: 'Samsung Galaxy',
          lat: 25.0,
          long: 30.0,
        ),
      ),
      expect: () => [
        AttendanceLoading(),
        const AttendanceError(message: 'أنت خارج نطاق الفرع'),
      ],
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'TAS-397: a typed geofence refusal is flagged for «الفرع مكانه غلط؟»',
      build: () {
        when(() => mockCheckIn(any())).thenAnswer(
          (_) async => const Left(
            GeofenceOutsideFailure(
              'أنت خارج نطاق الفرع (4200 متر).',
              distanceMeters: 4200,
              allowedMeters: 150,
            ),
          ),
        );
        return bloc;
      },
      act: (bloc) => bloc.add(
        const CheckInRequested(
          userId: 'user-1',
          companyId: 'comp-1',
          organizationId: 'org-1',
          deviceInfo: 'Samsung Galaxy',
          lat: 25.0,
          long: 30.0,
        ),
      ),
      expect: () => [
        AttendanceLoading(),
        const AttendanceError(
          message: 'أنت خارج نطاق الفرع (4200 متر).',
          outsideGeofence: true,
        ),
      ],
    );
  });

  group('CheckOutRequested', () {
    blocTest<AttendanceBloc, AttendanceState>(
      'emits [Loading, CheckedOut] on successful check-out',
      build: () {
        when(
          () => mockCheckOut(any()),
        ).thenAnswer((_) async => Right(tAttendanceWithCheckOut));
        return bloc;
      },
      act: (bloc) => bloc.add(
        const CheckOutRequested(
          attendanceId: 'att-1',
          userId: 'user-1',
          organizationId: 'org-1',
          lat: 30.0444,
          long: 31.2357,
        ),
      ),
      expect: () => [
        AttendanceLoading(),
        AttendanceCheckedOut(attendance: tAttendanceWithCheckOut),
      ],
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'emits [Loading, Error] when check-out fails',
      build: () {
        when(() => mockCheckOut(any())).thenAnswer(
          (_) async => const Left(ServerFailure('فشل في تسجيل الخروج')),
        );
        return bloc;
      },
      act: (bloc) => bloc.add(
        const CheckOutRequested(
          attendanceId: 'att-1',
          userId: 'user-1',
          organizationId: 'org-1',
          lat: 30.0444,
          long: 31.2357,
        ),
      ),
      expect: () => [
        AttendanceLoading(),
        const AttendanceError(message: 'فشل في تسجيل الخروج'),
      ],
    );
  });

  group('HistoryRequested', () {
    blocTest<AttendanceBloc, AttendanceState>(
      'emits [Loading, HistoryLoaded] with activeAttendance for active session',
      build: () {
        when(() => mockGetHistoryPaginated(any())).thenAnswer(
          (_) async => Right(
            AttendancePaginationResult(
              items: tHistory,
              hasReachedMax: true,
              lastDoc: null,
            ),
          ),
        );
        return bloc;
      },
      act: (bloc) => bloc.add(
        const HistoryRequested(userId: 'user-1', organizationId: 'org-1'),
      ),
      expect: () => [
        AttendanceLoading(),
        AttendanceHistoryLoaded(
          history: tHistory,
          activeAttendance: tAttendance,
          hasReachedMax: true,
          lastDoc: null,
        ),
      ],
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'emits [Loading, HistoryLoaded] with activeAttendance null when no active session',
      build: () {
        when(() => mockGetHistoryPaginated(any())).thenAnswer(
          (_) async => Right(
            AttendancePaginationResult(
              items: [tAttendanceWithCheckOut],
              hasReachedMax: true,
              lastDoc: null,
            ),
          ),
        );
        return bloc;
      },
      act: (bloc) => bloc.add(
        const HistoryRequested(userId: 'user-1', organizationId: 'org-1'),
      ),
      expect: () => [
        AttendanceLoading(),
        AttendanceHistoryLoaded(
          history: [tAttendanceWithCheckOut],
          activeAttendance: null,
          hasReachedMax: true,
          lastDoc: null,
        ),
      ],
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'emits [Loading, Error] when history fetch fails',
      build: () {
        when(
          () => mockGetHistoryPaginated(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('فشل جلب السجل')));
        return bloc;
      },
      act: (bloc) => bloc.add(
        const HistoryRequested(userId: 'user-1', organizationId: 'org-1'),
      ),
      expect: () => [
        AttendanceLoading(),
        const AttendanceError(message: 'فشل جلب السجل'),
      ],
    );
  });

  group('SyncRequested', () {
    blocTest<AttendanceBloc, AttendanceState>(
      'TAS-790: refused while other records still wait: «failed»',
      build: () {
        when(() => mockSyncAttendance(any())).thenAnswer(
          (_) async =>
              const Left(OfflineAttendanceRejected('اترفض', stillQueued: true)),
        );
        when(
          () => mockGetHistoryPaginated(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('offline')));
        return bloc;
      },
      seed: () => AttendanceHistoryLoaded(history: tHistory),
      act: (bloc) async {
        bloc.add(const SyncRequested(userId: 'u1'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      expect: () => containsAllInOrder([
        AttendanceHistoryLoaded(
          history: tHistory,
          syncStatus: SyncStatus.inProgress,
        ),
        AttendanceHistoryLoaded(
          history: tHistory,
          syncStatus: SyncStatus.failure,
          lastSync: const AttendanceSyncResult(
            id: 1,
            status: SyncStatus.failure,
            announce: false,
          ),
        ),
      ]),
      errors: () => isEmpty,
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'TAS-787: an offline record refused by the server: neither «sent» '
      'nor «failed» here (the shell says why), and history reloads',
      build: () {
        when(() => mockSyncAttendance(any())).thenAnswer(
          (_) async => const Left(OfflineAttendanceRejected('اترفض')),
        );
        when(
          () => mockGetHistoryPaginated(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('offline')));
        return bloc;
      },
      seed: () => AttendanceHistoryLoaded(history: tHistory),
      act: (bloc) async {
        bloc.add(const SyncRequested(userId: 'u1'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      expect: () => containsAllInOrder([
        AttendanceHistoryLoaded(
          history: tHistory,
          syncStatus: SyncStatus.inProgress,
        ),
        AttendanceHistoryLoaded(
          history: tHistory,
          syncStatus: SyncStatus.rejected,
          lastSync: const AttendanceSyncResult(
            id: 1,
            status: SyncStatus.rejected,
            announce: false,
          ),
        ),
      ]),
      verify: (bloc) {
        // The refused record left the queue: history is asked again.
        verify(() => mockGetHistoryPaginated(any())).called(greaterThan(0));
      },
      errors: () => isEmpty,
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'TAS-363: no user, nothing is sent',
      build: () => bloc,
      act: (bloc) => bloc.add(const SyncRequested()),
      expect: () => const <AttendanceState>[],
      verify: (_) => verifyNever(() => mockSyncAttendance(any())),
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'emits SyncStatus changes if current state is AttendanceHistoryLoaded',
      build: () {
        when(
          () => mockSyncAttendance(any()),
        ).thenAnswer((_) async => const Right(AttendanceSyncOutcome.nothing));
        // TAS-628: after a sync that sent, the bloc reads the history again.
        when(
          () => mockGetHistoryPaginated(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('offline')));
        return bloc;
      },
      seed: () => AttendanceHistoryLoaded(
        history: tHistory,
        activeAttendance: tAttendance,
      ),
      act: (bloc) async {
        bloc.add(const SyncRequested(userId: 'u1'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      expect: () => containsAllInOrder([
        AttendanceHistoryLoaded(
          history: tHistory,
          activeAttendance: tAttendance,
          syncStatus: SyncStatus.inProgress,
        ),
        AttendanceHistoryLoaded(
          history: tHistory,
          activeAttendance: tAttendance,
          syncStatus: SyncStatus.success,
          lastSync: const AttendanceSyncResult(
            id: 1,
            status: SyncStatus.success,
            announce: false,
          ),
        ),
      ]),
      verify: (_) => verify(() => mockGetHistoryPaginated(any())).called(1),
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'emits SyncStatus failure when sync fails and state is AttendanceHistoryLoaded',
      build: () {
        when(
          () => mockSyncAttendance(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('فشل المزامنة')));
        return bloc;
      },
      seed: () => AttendanceHistoryLoaded(
        history: tHistory,
        activeAttendance: tAttendance,
      ),
      act: (bloc) => bloc.add(const SyncRequested(userId: 'u1')),
      expect: () => [
        AttendanceHistoryLoaded(
          history: tHistory,
          activeAttendance: tAttendance,
          syncStatus: SyncStatus.inProgress,
        ),
        AttendanceHistoryLoaded(
          history: tHistory,
          activeAttendance: tAttendance,
          syncStatus: SyncStatus.failure,
          lastSync: const AttendanceSyncResult(
            id: 1,
            status: SyncStatus.failure,
            announce: false,
          ),
        ),
      ],
      // A failed quiet sync does not read the history again.
      verify: (_) => verifyNever(() => mockGetHistoryPaginated(any())),
    );

    test(
      'TAS-843: a quiet sync that stopped on the network after sending '
      'records: «failed», and the cached history is read again',
      () async {
        when(() => mockGetHistoryPaginated(any())).thenAnswer(
          (_) async => Right(
            AttendancePaginationResult(items: tHistory, hasReachedMax: true),
          ),
        );
        when(
          () => mockSyncAttendance(any()),
        ).thenAnswer((_) async => const Left(OfflineSyncStopped(sent: 3)));
        bloc.add(const HistoryRequested(userId: 'u1', organizationId: ''));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        clearInteractions(mockGetHistoryPaginated);

        bloc.add(const SyncRequested(userId: 'u1'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final state = bloc.state as AttendanceHistoryLoaded;
        expect(state.lastSync?.status, SyncStatus.failure);
        // The three records that arrived show as sent.
        verify(() => mockGetHistoryPaginated(any())).called(1);
      },
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'TAS-843: with no cached history the partial sync does not reload '
      '(no error screen while offline)',
      build: () {
        when(
          () => mockSyncAttendance(any()),
        ).thenAnswer((_) async => const Left(OfflineSyncStopped(sent: 3)));
        return bloc;
      },
      seed: () => AttendanceHistoryLoaded(
        history: tHistory,
        activeAttendance: tAttendance,
      ),
      act: (bloc) async {
        bloc.add(const SyncRequested(userId: 'u1'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      verify: (_) => verifyNever(() => mockGetHistoryPaginated(any())),
    );
  });

  // TAS-628: «تمت المزامنة» lives in the state (lastSync), not in a flag on
  // the screen. [said] plays the screen listener over the emitted states.
  group('TAS-628: sync result in the state', () {
    final page = AttendancePaginationResult(
      items: tHistory,
      hasReachedMax: true,
    );

    List<AttendanceSyncNotice> said(List<AttendanceState> states) {
      var lastSeen = 0;
      final out = <AttendanceSyncNotice>[];
      for (final s in states.whereType<AttendanceHistoryLoaded>()) {
        final notice = attendanceSyncNotice(
          lastSeenId: lastSeen,
          sync: s.lastSync,
        );
        if (s.lastSync != null && s.lastSync!.id > lastSeen) {
          lastSeen = s.lastSync!.id;
        }
        if (notice != AttendanceSyncNotice.none) out.add(notice);
      }
      return out;
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 20));

    const pull = SyncRequested(
      userId: 'u1',
      reloadHistory: true,
      announce: true,
    );

    test('announce is part of SyncRequested (props)', () {
      expect(
        const SyncRequested(userId: 'u1', announce: true),
        isNot(const SyncRequested(userId: 'u1')),
      );
    });

    Future<List<AttendanceState>> pullWhileLoading(
      Either<Failure, AttendanceSyncOutcome> syncResult,
    ) async {
      // The first history read (tab opening) is slow; later reads answer.
      final slowHistory =
          Completer<Either<Failure, AttendancePaginationResult>>();
      var calls = 0;
      when(() => mockGetHistoryPaginated(any())).thenAnswer((_) {
        calls++;
        return calls == 1 ? slowHistory.future : Future.value(Right(page));
      });
      when(() => mockSyncAttendance(any())).thenAnswer((_) async => syncResult);
      final states = <AttendanceState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(const HistoryRequested(userId: 'u1', organizationId: ''));
      await settle();
      expect(bloc.state, AttendanceLoading());
      bloc.add(pull);
      await settle();
      slowHistory.complete(Right(page));
      await settle();
      await sub.cancel();
      return states;
    }

    test('(a) pull to refresh while loading, sync ends before the history: '
        '«تمت المزامنة» once, after the history arrives', () async {
      final states = await pullWhileLoading(
        const Right(AttendanceSyncOutcome.nothing),
      );
      expect(said(states), [AttendanceSyncNotice.done]);
      final last = bloc.state as AttendanceHistoryLoaded;
      expect(last.syncStatus, SyncStatus.success);
      expect(
        last.lastSync,
        const AttendanceSyncResult(
          id: 1,
          status: SyncStatus.success,
          announce: true,
        ),
      );
    });

    test('TAS-841: pull to refresh offline with nothing queued: no «تمت '
        'المزامنة», and the history is still read again', () async {
      final states = await pullWhileLoading(
        const Right(AttendanceSyncOutcome(offline: true)),
      );
      expect(said(states), isEmpty);
      final last = bloc.state as AttendanceHistoryLoaded;
      expect(last.syncStatus, SyncStatus.success);
      expect(
        last.lastSync,
        const AttendanceSyncResult(
          id: 1,
          status: SyncStatus.success,
          announce: true,
          offline: true,
        ),
      );
      // Tab opening + the pull's reload.
      verify(() => mockGetHistoryPaginated(any())).called(2);
    });

    test('(b) same with a failed sync: «فشل المزامنة» once', () async {
      final states = await pullWhileLoading(
        const Left(ServerFailure('offline')),
      );
      expect(said(states), [AttendanceSyncNotice.failed]);
      expect(states.whereType<AttendanceError>(), isEmpty);
    });

    test('(c) the quiet sync ends first: no message for it; the pull says '
        '«تمت المزامنة» for its own result', () async {
      when(
        () => mockGetHistoryPaginated(any()),
      ).thenAnswer((_) async => Right(page));
      final quiet = Completer<Either<Failure, AttendanceSyncOutcome>>();
      final pulled = Completer<Either<Failure, AttendanceSyncOutcome>>();
      var syncs = 0;
      when(() => mockSyncAttendance(any())).thenAnswer((_) {
        syncs++;
        return syncs == 1 ? quiet.future : pulled.future;
      });
      bloc.emit(AttendanceHistoryLoaded(history: tHistory));
      final states = <AttendanceState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(const SyncRequested(userId: 'u1'));
      bloc.add(pull);
      await settle();
      quiet.complete(const Right(AttendanceSyncOutcome.nothing));
      await settle();
      expect(said(states), isEmpty);
      expect(
        (bloc.state as AttendanceHistoryLoaded).syncStatus,
        SyncStatus.inProgress,
        reason: 'the pull is still running',
      );
      pulled.complete(const Right(AttendanceSyncOutcome.nothing));
      await settle();
      await sub.cancel();
      expect(said(states), [AttendanceSyncNotice.done]);
      // TAS-823: one result for the two overlapping syncs, announced
      // because the pull asked to.
      final results = states
          .whereType<AttendanceHistoryLoaded>()
          .map((s) => s.lastSync)
          .whereType<AttendanceSyncResult>()
          .toSet();
      expect(results, {
        const AttendanceSyncResult(
          id: 1,
          status: SyncStatus.success,
          announce: true,
        ),
      });
    });

    group('TAS-823: overlapping syncs that share one run say it once', () {
      const quietSync = SyncRequested(userId: 'u1');
      const networkBack = SyncRequested(
        userId: 'u1',
        reloadHistory: true,
        announce: true,
      );

      /// Both syncs get the same future, as when the repository merges
      /// them into one run (`running.rerun = true; return running.done`).
      Future<List<AttendanceState>> shared(
        SyncRequested first,
        SyncRequested second,
        Either<Failure, AttendanceSyncOutcome> result,
      ) async {
        when(
          () => mockGetHistoryPaginated(any()),
        ).thenAnswer((_) async => Right(page));
        final run = Completer<Either<Failure, AttendanceSyncOutcome>>();
        when(() => mockSyncAttendance(any())).thenAnswer((_) => run.future);
        bloc.emit(AttendanceHistoryLoaded(history: tHistory));
        final states = <AttendanceState>[];
        final sub = bloc.stream.listen(states.add);
        bloc.add(first);
        await settle();
        bloc.add(second);
        await settle();
        run.complete(result);
        await settle();
        await sub.cancel();
        return states;
      }

      const offline = Left<Failure, AttendanceSyncOutcome>(
        ServerFailure('offline'),
      );

      test('(a) quiet first, the pull joins, offline with a queued record: '
          '«فشل المزامنة» once', () async {
        final states = await shared(quietSync, pull, offline);
        expect(said(states), [AttendanceSyncNotice.failed]);
        final last = bloc.state as AttendanceHistoryLoaded;
        expect(last.syncStatus, SyncStatus.failure);
        expect(last.lastSync?.announce, isTrue);
      });

      test('(b) the pull first, quiet joins: «فشل المزامنة» once', () async {
        final states = await shared(pull, quietSync, offline);
        expect(said(states), [AttendanceSyncNotice.failed]);
      });

      test(
        '(c) pull + network back (both announce), online: «تمت» once',
        () async {
          final states = await shared(
            pull,
            networkBack,
            const Right(AttendanceSyncOutcome.nothing),
          );
          expect(said(states), [AttendanceSyncNotice.done]);
        },
      );

      test('(c) pull + network back, failed: «فشل المزامنة» once', () async {
        final states = await shared(pull, networkBack, offline);
        expect(said(states), [AttendanceSyncNotice.failed]);
      });

      test('(d) the quiet sync alone offline: «فشل المزامنة» once', () async {
        when(
          () => mockGetHistoryPaginated(any()),
        ).thenAnswer((_) async => Right(page));
        when(() => mockSyncAttendance(any())).thenAnswer((_) async => offline);
        bloc.emit(AttendanceHistoryLoaded(history: tHistory));
        final states = <AttendanceState>[];
        final sub = bloc.stream.listen(states.add);
        bloc.add(quietSync);
        await settle();
        await sub.cancel();
        expect(said(states), [AttendanceSyncNotice.failed]);
        expect(bloc.state, isA<AttendanceHistoryLoaded>());
        expect(
          (bloc.state as AttendanceHistoryLoaded).lastSync?.announce,
          isFalse,
        );
      });

      test('(g) a refused record inside a group: no «فشل», the history is '
          'read again for each sync', () async {
        final states = await shared(
          quietSync,
          pull,
          const Left(OfflineAttendanceRejected('اترفض')),
        );
        expect(said(states), isEmpty);
        expect(states.whereType<AttendanceError>(), isEmpty);
        final last = bloc.state as AttendanceHistoryLoaded;
        expect(last.syncStatus, SyncStatus.rejected);
        // Reload (and cache drop) stay per call: one read per sync.
        verify(() => mockGetHistoryPaginated(any())).called(2);
      });

      test(
        'a later group gets its own result (the announce does not leak)',
        () async {
          final states = await shared(
            pull,
            quietSync,
            const Right(AttendanceSyncOutcome.nothing),
          );
          expect(said(states), [AttendanceSyncNotice.done]);
          when(
            () => mockSyncAttendance(any()),
          ).thenAnswer((_) async => offline);
          bloc.add(quietSync);
          await settle();
          final last = bloc.state as AttendanceHistoryLoaded;
          expect(last.lastSync?.id, 2);
          expect(last.lastSync?.announce, isFalse);
        },
      );
    });

    test('(d) a history reload in the middle of a sync keeps syncStatus '
        'and lastSync', () async {
      when(
        () => mockGetHistoryPaginated(any()),
      ).thenAnswer((_) async => Right(page));
      final sync = Completer<Either<Failure, AttendanceSyncOutcome>>();
      when(() => mockSyncAttendance(any())).thenAnswer((_) => sync.future);
      bloc.emit(AttendanceHistoryLoaded(history: tHistory));
      bloc.add(pull);
      await settle();
      bloc.add(const HistoryRequested(userId: 'u1', organizationId: ''));
      await settle();
      expect(
        (bloc.state as AttendanceHistoryLoaded).syncStatus,
        SyncStatus.inProgress,
        reason: 'the spinner stays while the sync runs',
      );
      sync.complete(const Right(AttendanceSyncOutcome.nothing));
      await settle();
      bloc.add(const HistoryRequested(userId: 'u1', organizationId: ''));
      await settle();
      final last = bloc.state as AttendanceHistoryLoaded;
      expect(last.syncStatus, SyncStatus.success);
      expect(last.lastSync?.id, 1);
    });

    test('(e) a new bloc that starts from the shared cache does not replay '
        'an old «تمت المزامنة»', () async {
      when(
        () => mockGetHistoryPaginated(any()),
      ).thenAnswer((_) async => Right(page));
      when(
        () => mockSyncAttendance(any()),
      ).thenAnswer((_) async => const Right(AttendanceSyncOutcome.nothing));
      bloc.add(const HistoryRequested(userId: 'u1', organizationId: ''));
      await settle();
      bloc.add(pull);
      await settle();
      expect((bloc.state as AttendanceHistoryLoaded).lastSync, isNotNull);

      final next = AttendanceBloc(
        checkIn: mockCheckIn,
        checkOut: mockCheckOut,
        getHistory: mockGetHistory,
        getHistoryPaginated: mockGetHistoryPaginated,
        syncAttendance: mockSyncAttendance,
      );
      final states = <AttendanceState>[];
      final sub = next.stream.listen(states.add);
      next.add(const HistoryRequested(userId: 'u1', organizationId: ''));
      await settle();
      await sub.cancel();
      await next.close();
      final loaded = states.whereType<AttendanceHistoryLoaded>().toList();
      expect(loaded, isNotEmpty);
      expect(loaded.map((s) => s.lastSync), everyElement(isNull));
      expect(said(states), isEmpty);
    });

    test('load more that ends after a sync keeps the sync result (no '
        'stale inProgress)', () async {
      final slowMore = Completer<Either<Failure, AttendancePaginationResult>>();
      when(
        () => mockGetHistoryPaginated(any()),
      ).thenAnswer((_) => slowMore.future);
      final sync = Completer<Either<Failure, AttendanceSyncOutcome>>();
      when(() => mockSyncAttendance(any())).thenAnswer((_) => sync.future);
      bloc.emit(AttendanceHistoryLoaded(history: tHistory));
      bloc.add(const SyncRequested(userId: 'u1'));
      await settle();
      bloc.add(
        const LoadMoreHistoryRequested(userId: 'u1', organizationId: ''),
      );
      await settle();
      sync.complete(const Left(ServerFailure('offline')));
      await settle();
      slowMore.complete(Right(page));
      await settle();
      final last = bloc.state as AttendanceHistoryLoaded;
      expect(last.syncStatus, SyncStatus.failure);
      expect(last.lastSync?.status, SyncStatus.failure);
    });

    test('a sync that throws does not leave the sync running', () async {
      when(
        () => mockGetHistoryPaginated(any()),
      ).thenAnswer((_) async => Right(page));
      var calls = 0;
      when(() => mockSyncAttendance(any())).thenAnswer((_) async {
        calls++;
        if (calls == 1) throw StateError('prefs');
        return const Right(AttendanceSyncOutcome.nothing);
      });
      bloc.emit(AttendanceHistoryLoaded(history: tHistory));
      bloc.add(const SyncRequested(userId: 'u1'));
      await settle();
      expect(
        (bloc.state as AttendanceHistoryLoaded).syncStatus,
        SyncStatus.failure,
      );
      bloc.add(pull);
      await settle();
      expect(
        (bloc.state as AttendanceHistoryLoaded).syncStatus,
        SyncStatus.success,
      );
    });

    test('pull to refresh keeps the cached history on screen while it '
        'reloads', () async {
      when(
        () => mockGetHistoryPaginated(any()),
      ).thenAnswer((_) async => Right(page));
      when(
        () => mockSyncAttendance(any()),
      ).thenAnswer((_) async => const Right(AttendanceSyncOutcome.nothing));
      bloc.add(const HistoryRequested(userId: 'u1', organizationId: ''));
      await settle();
      final states = <AttendanceState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(pull);
      await settle();
      await sub.cancel();
      expect(states.whereType<AttendanceLoading>(), isEmpty);
      expect(states.whereType<AttendanceError>(), isEmpty);
    });

    blocTest<AttendanceBloc, AttendanceState>(
      '(f) viewOnly (no user): nothing synced, nothing said',
      build: () => bloc,
      seed: () => AttendanceHistoryLoaded(history: tHistory),
      act: (bloc) =>
          bloc.add(const SyncRequested(reloadHistory: true, announce: true)),
      expect: () => const <AttendanceState>[],
      verify: (_) {
        verifyNever(() => mockSyncAttendance(any()));
        verifyNever(() => mockGetHistoryPaginated(any()));
      },
    );

    test('a refused offline record: no «فشل المزامنة» here and no error '
        '(the shell says why); refused with others still waiting: '
        '«فشل» once', () async {
      when(
        () => mockGetHistoryPaginated(any()),
      ).thenAnswer((_) async => Right(page));
      var calls = 0;
      when(() => mockSyncAttendance(any())).thenAnswer((_) async {
        calls++;
        return Left(
          OfflineAttendanceRejected('اترفض', stillQueued: calls == 2),
        );
      });
      bloc.emit(AttendanceHistoryLoaded(history: tHistory));
      final states = <AttendanceState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(pull);
      await settle();
      expect(said(states), isEmpty);
      bloc.add(pull);
      await settle();
      await sub.cancel();
      expect(said(states), [AttendanceSyncNotice.failed]);
      expect(states.whereType<AttendanceError>(), isEmpty);
    });
  });
  group('CheckOutAndCheckInRequested (TAS-337)', () {
    final openAtOldBranch = Attendance(
      id: 'att-old',
      userId: 'user-1',
      organizationId: 'org-1',
      checkInTime: DateTime.now().subtract(const Duration(hours: 1)),
      branchName: 'Old Branch',
    );
    final closedOld = Attendance(
      id: 'att-old',
      userId: 'user-1',
      organizationId: 'org-1',
      checkInTime: openAtOldBranch.checkInTime,
      checkOutTime: DateTime.now(),
      branchName: 'Old Branch',
    );
    final newSession = Attendance(
      id: 'att-new',
      userId: 'user-1',
      organizationId: 'org-1',
      checkInTime: DateTime.now(),
      branchName: 'New Branch',
    );

    blocTest<AttendanceBloc, AttendanceState>(
      'hands check-in a history where the old session is already closed',
      build: () {
        when(
          () => mockCheckOut(any()),
        ).thenAnswer((_) async => Right(closedOld));
        when(
          () => mockCheckIn(any()),
        ).thenAnswer((_) async => Right(newSession));
        return bloc;
      },
      seed: () => AttendanceHistoryLoaded(
        history: [openAtOldBranch],
        activeAttendance: openAtOldBranch,
      ),
      act: (bloc) => bloc.add(
        const CheckOutAndCheckInRequested(
          oldAttendanceId: 'att-old',
          userId: 'user-1',
          companyId: 'co-1',
          organizationId: 'org-1',
          deviceInfo: 'test',
          lat: 30.0,
          long: 31.0,
          branchName: 'New Branch',
        ),
      ),
      expect: () => [
        AttendanceLoading(),
        AttendanceCheckedIn(attendance: newSession),
      ],
      verify: (_) {
        final params =
            verify(() => mockCheckIn(captureAny())).captured.single
                as CheckInParams;
        final history = params.currentHistory!;
        expect(history.where((a) => a.checkOutTime == null), isEmpty);
        expect(history.single.id, 'att-old');
      },
    );
  });

  blocTest<AttendanceBloc, AttendanceState>(
    'TAS-710: check-in fails after the check-out, the old shift shows closed',
    build: () {
      final closed = Attendance(
        id: 'att-old',
        userId: 'user-1',
        organizationId: 'org-1',
        checkInTime: DateTime(2026, 12, 6, 15, 50),
        checkOutTime: DateTime(2026, 12, 6, 17, 51),
      );
      when(() => mockCheckOut(any())).thenAnswer((_) async => Right(closed));
      when(
        () => mockCheckIn(any()),
      ).thenAnswer((_) async => const Left(ServerFailure('refused')));
      return bloc;
    },
    seed: () {
      final open = Attendance(
        id: 'att-old',
        userId: 'user-1',
        organizationId: 'org-1',
        checkInTime: DateTime(2026, 12, 6, 15, 50),
      );
      return AttendanceHistoryLoaded(history: [open], activeAttendance: open);
    },
    act: (bloc) => bloc.add(
      const CheckOutAndCheckInRequested(
        oldAttendanceId: 'att-old',
        userId: 'user-1',
        companyId: 'co-1',
        organizationId: 'org-1',
        deviceInfo: 'test',
        lat: 30.0,
        long: 31.0,
        branchName: 'New Branch',
      ),
    ),
    verify: (bloc) {
      final last = bloc.state as AttendanceHistoryLoaded;
      expect(last.activeAttendance, isNull);
      expect(last.history.single.checkOutTime, isNotNull);
    },
  );

  group('historyWithCheckedOut (TAS-337)', () {
    test('replaces the old session and keeps the others', () {
      final other = tAttendanceWithCheckOut;
      final open = Attendance(
        id: 'x',
        userId: 'u',
        organizationId: 'o',
        checkInTime: DateTime(2026, 11, 25, 9),
      );
      final closed = Attendance(
        id: 'x',
        userId: 'u',
        organizationId: 'o',
        checkInTime: DateTime(2026, 11, 25, 9),
        checkOutTime: DateTime(2026, 11, 25, 10),
      );
      final out = historyWithCheckedOut([open, other], 'x', closed)!;
      expect(out, [closed, other]);
    });

    test('closes the session even if check-out returned no checkOutTime', () {
      final open = Attendance(
        id: 'x',
        userId: 'u',
        organizationId: 'o',
        checkInTime: DateTime(2026, 11, 25, 9),
      );
      final out = historyWithCheckedOut([open], 'x', open)!;
      expect(out.single.checkOutTime, isNotNull);
    });

    test('null history stays null', () {
      expect(historyWithCheckedOut(null, 'x', tAttendance), isNull);
    });
  });
}
