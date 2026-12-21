import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_notification_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_all_notifications_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_cached_notifications.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_notifications.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_unread_count.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_all_notifications_read.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_notification_read.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockGetNotifications extends Mock implements GetNotifications {}

class MockGetUnreadCount extends Mock implements GetUnreadCount {}

class MockMarkNotificationRead extends Mock implements MarkNotificationRead {}

class MockMarkAllNotificationsRead extends Mock
    implements MarkAllNotificationsRead {}

class MockDeleteNotificationForUser extends Mock
    implements DeleteNotificationForUser {}

class MockDeleteAllNotificationsForUser extends Mock
    implements DeleteAllNotificationsForUser {}

class FakeGetNotificationsParams extends Fake
    implements GetNotificationsParams {}

class FakeGetUnreadCountParams extends Fake implements GetUnreadCountParams {}

class FakeMarkNotificationReadParams extends Fake
    implements MarkNotificationReadParams {}

class FakeMarkAllNotificationsReadParams extends Fake
    implements MarkAllNotificationsReadParams {}

class FakeDeleteNotificationForUserParams extends Fake
    implements DeleteNotificationForUserParams {}

class FakeDeleteAllNotificationsForUserParams extends Fake
    implements DeleteAllNotificationsForUserParams {}

void main() {
  late NotificationBloc bloc;
  late MockGetNotifications mockGetNotifications;
  late MockGetUnreadCount mockGetUnreadCount;
  late MockMarkNotificationRead mockMarkNotificationRead;
  late MockMarkAllNotificationsRead mockMarkAllNotificationsRead;
  late MockDeleteNotificationForUser mockDeleteNotificationForUser;
  late MockDeleteAllNotificationsForUser mockDeleteAllNotificationsForUser;

  setUpAll(() {
    registerFallbackValue(FakeGetNotificationsParams());
    registerFallbackValue(FakeGetUnreadCountParams());
    registerFallbackValue(FakeMarkNotificationReadParams());
    registerFallbackValue(FakeMarkAllNotificationsReadParams());
    registerFallbackValue(FakeDeleteNotificationForUserParams());
    registerFallbackValue(FakeDeleteAllNotificationsForUserParams());
  });

  setUp(() {
    mockGetNotifications = MockGetNotifications();
    mockGetUnreadCount = MockGetUnreadCount();
    mockMarkNotificationRead = MockMarkNotificationRead();
    mockMarkAllNotificationsRead = MockMarkAllNotificationsRead();
    mockDeleteNotificationForUser = MockDeleteNotificationForUser();
    mockDeleteAllNotificationsForUser = MockDeleteAllNotificationsForUser();

    bloc = NotificationBloc(
      getNotifications: mockGetNotifications,
      getUnreadCount: mockGetUnreadCount,
      markNotificationRead: mockMarkNotificationRead,
      markAllNotificationsRead: mockMarkAllNotificationsRead,
      deleteNotificationForUser: mockDeleteNotificationForUser,
      deleteAllNotificationsForUser: mockDeleteAllNotificationsForUser,
    );
  });

  final tNotificationList = [
    NotificationEntity(
      id: '1',
      delegateUid: 'del1',
      organizationId: 'org1',
      companyId: 'comp1',
      title: 'Title',
      body: 'Body',
      type: 'general',
      isRead: false,
      createdAt: DateTime(2023),
    ),
  ];

  test('initial state should be NotificationInitial', () {
    expect(bloc.state, equals(NotificationInitial()));
  });

  blocTest<NotificationBloc, NotificationState>(
    'should emit [NotificationLoading, NotificationLoaded] when LoadNotifications is successful',
    build: () {
      when(
        () => mockGetNotifications(any()),
      ).thenAnswer((_) async => Right(tNotificationList));
      return bloc;
    },
    act: (bloc) => bloc.add(
      const LoadNotifications(delegateUid: 'del1', organizationId: 'org1'),
    ),
    expect: () => [
      NotificationLoading(),
      NotificationLoaded(notifications: tNotificationList, unreadCount: 1),
    ],
  );

  blocTest<NotificationBloc, NotificationState>(
    'should emit [NotificationLoading, NotificationError] when LoadNotifications fails',
    build: () {
      when(
        () => mockGetNotifications(any()),
      ).thenAnswer((_) async => const Left(ServerFailure('Error')));
      return bloc;
    },
    act: (bloc) => bloc.add(
      const LoadNotifications(delegateUid: 'del1', organizationId: 'org1'),
    ),
    expect: () => [NotificationLoading(), const NotificationError('Error')],
  );

  blocTest<NotificationBloc, NotificationState>(
    'should emit NotificationLoaded with updated count on UnreadCountUpdated',
    build: () => bloc,
    act: (bloc) => bloc.add(const UnreadCountUpdated(5)),
    expect: () => [const NotificationLoaded(notifications: [], unreadCount: 5)],
  );

  blocTest<NotificationBloc, NotificationState>(
    'should call markNotificationRead and reload notifications on MarkAsRead',
    build: () {
      when(
        () => mockMarkNotificationRead(any()),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => mockGetNotifications(any()),
      ).thenAnswer((_) async => Right(tNotificationList));
      return bloc;
    },
    act: (bloc) => bloc.add(
      const MarkAsRead(
        notificationId: 'notif1',
        delegateUid: 'del1',
        organizationId: 'org1',
      ),
    ),
    expect: () => [
      NotificationLoading(),
      NotificationLoaded(notifications: tNotificationList, unreadCount: 1),
    ],
    verify: (_) {
      verify(() => mockMarkNotificationRead(any())).called(1);
      verify(() => mockGetNotifications(any())).called(1);
    },
  );

  group('TAS-825: mark all read', () {
    NotificationEntity n(String id, {bool read = false}) => NotificationEntity(
      id: id,
      delegateUid: 'del1',
      organizationId: 'org1',
      companyId: 'comp1',
      title: 'T$id',
      body: 'B',
      type: 'general',
      isRead: read,
      createdAt: DateTime(2023),
    );
    final a = n('a');
    final b = n('b');
    final c = n('c', read: true);
    final allRead = [n('a', read: true), n('b', read: true), c];
    final seeded = NotificationLoaded(notifications: [a, b, c], unreadCount: 2);
    const markAll = MarkAllAsRead(
      delegateUid: 'del1',
      organizationId: 'org1',
      notificationIds: ['a', 'b'],
    );

    blocTest<NotificationBloc, NotificationState>(
      'optimistic: list read and count 0 at once; the ids reach the use case',
      build: () {
        when(
          () => mockMarkAllNotificationsRead(any()),
        ).thenAnswer((_) async => const Right(null));
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) => bloc.add(markAll),
      expect: () => [
        NotificationLoaded(notifications: allRead, unreadCount: 0),
      ],
      verify: (_) {
        final params =
            verify(
                  () => mockMarkAllNotificationsRead(captureAny()),
                ).captured.single
                as MarkAllNotificationsReadParams;
        expect(params.notificationIds, ['a', 'b']);
        verifyNever(() => mockGetNotifications(any()));
      },
    );

    blocTest<NotificationBloc, NotificationState>(
      'failure: list and count back as they were, failure shown once',
      build: () {
        when(() => mockMarkAllNotificationsRead(any())).thenAnswer(
          (_) async => const Left(ServerFailure('permission-denied')),
        );
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) async {
        bloc.add(markAll);
        await Future<void>.delayed(Duration.zero);
        final id = (bloc.state as NotificationLoaded).markAllReadFailureId!;
        bloc.add(NotificationMarkAllReadFailureShown(id));
      },
      expect: () => [
        NotificationLoaded(notifications: allRead, unreadCount: 0),
        NotificationLoaded(
          notifications: [a, b, c],
          unreadCount: 2,
          markAllReadFailureId: 1,
        ),
        NotificationLoaded(notifications: [a, b, c], unreadCount: 2),
      ],
      verify: (bloc) => expect(bloc.state, isNot(isA<NotificationError>())),
    );

    blocTest<NotificationBloc, NotificationState>(
      'failure after a delete meanwhile: the deleted card stays deleted, '
      'only the marked ones go back to unread',
      build: () {
        final gate = Completer<Either<Failure, void>>();
        when(
          () => mockMarkAllNotificationsRead(any()),
        ).thenAnswer((_) => gate.future);
        when(() => mockDeleteNotificationForUser(any())).thenAnswer((_) async {
          gate.complete(const Left(ServerFailure('permission-denied')));
          return const Right(null);
        });
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) async {
        bloc.add(markAll);
        await Future<void>.delayed(Duration.zero);
        bloc.add(
          const DeleteNotificationRequested(
            notificationId: 'b',
            delegateUid: 'del1',
            organizationId: 'org1',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
      },
      verify: (bloc) {
        final s = bloc.state as NotificationLoaded;
        expect(s.notifications.map((n) => n.id), ['a', 'c']);
        expect(s.notifications.first.isRead, isFalse);
        expect(s.unreadCount, 1);
      },
    );

    blocTest<NotificationBloc, NotificationState>(
      'a reload after it counts from the list (cache and remote), '
      'not the old unread count',
      build: () {
        when(
          () => mockMarkAllNotificationsRead(any()),
        ).thenAnswer((_) async => const Right(null));
        when(
          () => mockGetNotifications(any()),
        ).thenAnswer((_) async => Right(allRead));
        final withCache = NotificationBloc(
          getNotifications: mockGetNotifications,
          getCachedNotifications: _FakeGetCached(allRead),
          getUnreadCount: mockGetUnreadCount,
          markNotificationRead: mockMarkNotificationRead,
          markAllNotificationsRead: mockMarkAllNotificationsRead,
          deleteNotificationForUser: mockDeleteNotificationForUser,
          deleteAllNotificationsForUser: mockDeleteAllNotificationsForUser,
        );
        return withCache;
      },
      act: (bloc) async {
        // An old count first (a header-style subscription), then the list.
        bloc.add(const UnreadCountUpdated(5));
        await Future<void>.delayed(Duration.zero);
        bloc.add(
          const LoadNotifications(delegateUid: 'del1', organizationId: 'org1'),
        );
      },
      skip: 1,
      expect: () => [
        // Cache emit, then remote: both 0, never the stale 5.
        NotificationLoaded(notifications: allRead, unreadCount: 0),
      ],
      verify: (bloc) =>
          expect((bloc.state as NotificationLoaded).unreadCount, 0),
    );

    blocTest<NotificationBloc, NotificationState>(
      'MarkAsRead: the reload takes the count from the new list',
      build: () {
        when(
          () => mockMarkNotificationRead(any()),
        ).thenAnswer((_) async => const Right(null));
        when(
          () => mockGetNotifications(any()),
        ).thenAnswer((_) async => Right([n('a', read: true), b, c]));
        return bloc;
      },
      act: (bloc) async {
        bloc.add(const UnreadCountUpdated(2));
        await Future<void>.delayed(Duration.zero);
        bloc.add(
          const MarkAsRead(
            notificationId: 'a',
            delegateUid: 'del1',
            organizationId: 'org1',
          ),
        );
      },
      verify: (bloc) =>
          expect((bloc.state as NotificationLoaded).unreadCount, 1),
    );

    blocTest<NotificationBloc, NotificationState>(
      'an UnreadCountUpdated that lands after the tap does not bring the '
      'old count back',
      build: () {
        when(
          () => mockGetNotifications(any()),
        ).thenAnswer((_) async => Right([a, b, c]));
        when(
          () => mockMarkAllNotificationsRead(any()),
        ).thenAnswer((_) async => const Right(null));
        return bloc;
      },
      act: (bloc) async {
        bloc.add(
          const LoadNotifications(delegateUid: 'del1', organizationId: 'org1'),
        );
        await Future<void>.delayed(Duration.zero);
        bloc.add(markAll);
        await Future<void>.delayed(Duration.zero);
        // The second full fetch (old count) arrives late.
        bloc.add(const UnreadCountUpdated(2));
      },
      expect: () => [
        NotificationLoading(),
        seeded,
        NotificationLoaded(notifications: allRead, unreadCount: 0),
      ],
      verify: (bloc) =>
          expect((bloc.state as NotificationLoaded).unreadCount, 0),
    );
  });

  blocTest<NotificationBloc, NotificationState>(
    'should clear state immediately and call deleteAllNotificationsForUser on DeleteAllNotificationsRequested',
    build: () {
      when(
        () => mockDeleteAllNotificationsForUser(any()),
      ).thenAnswer((_) async => const Right(null));
      return bloc;
    },
    act: (bloc) => bloc.add(
      const DeleteAllNotificationsRequested(
        delegateUid: 'del1',
        organizationId: 'org1',
        notificationIds: ['1', '2'],
      ),
    ),
    expect: () => [
      const NotificationLoaded(notifications: [], unreadCount: 0),
      // TAS-661: the outcome follows once the delete is accepted.
      const NotificationLoaded(
        notifications: [],
        unreadCount: 0,
        deleteResult: NotificationDeleteResult(
          id: 1,
          kind: NotificationDeleteKind.all,
          succeeded: true,
        ),
      ),
    ],
    verify: (_) {
      verify(() => mockDeleteAllNotificationsForUser(any())).called(1);
    },
  );

  group('TAS-661: delete result', () {
    NotificationEntity n(String id, {bool read = false}) => NotificationEntity(
      id: id,
      delegateUid: 'del1',
      organizationId: 'org1',
      companyId: 'comp1',
      title: 'T$id',
      body: 'B',
      type: 'general',
      isRead: read,
      createdAt: DateTime(2023),
    );
    final a = n('a');
    final b = n('b');
    final c = n('c', read: true);
    final seeded = NotificationLoaded(notifications: [a, b, c], unreadCount: 2);
    const deleteB = DeleteNotificationRequested(
      notificationId: 'b',
      delegateUid: 'del1',
      organizationId: 'org1',
    );

    blocTest<NotificationBloc, NotificationState>(
      'success: card removed, then a one-time success result',
      build: () {
        when(
          () => mockDeleteNotificationForUser(any()),
        ).thenAnswer((_) async => const Right(null));
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) => bloc.add(deleteB),
      expect: () => [
        NotificationLoaded(notifications: [a, c], unreadCount: 1),
        NotificationLoaded(
          notifications: [a, c],
          unreadCount: 1,
          deleteResult: const NotificationDeleteResult(
            id: 1,
            kind: NotificationDeleteKind.single,
            succeeded: true,
          ),
        ),
      ],
    );

    blocTest<NotificationBloc, NotificationState>(
      'Left: card back in its place, count restored, no NotificationError',
      build: () {
        when(() => mockDeleteNotificationForUser(any())).thenAnswer(
          (_) async => const Left(ServerFailure('permission-denied')),
        );
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) => bloc.add(deleteB),
      expect: () => [
        NotificationLoaded(notifications: [a, c], unreadCount: 1),
        NotificationLoaded(
          notifications: [a, b, c],
          unreadCount: 2,
          deleteResult: const NotificationDeleteResult(
            id: 1,
            kind: NotificationDeleteKind.single,
            succeeded: false,
          ),
        ),
      ],
      verify: (bloc) => expect(bloc.state, isNot(isA<NotificationError>())),
    );

    blocTest<NotificationBloc, NotificationState>(
      'the result is cleared once shown',
      build: () {
        when(
          () => mockDeleteNotificationForUser(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('x')));
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) async {
        bloc.add(deleteB);
        await Future<void>.delayed(Duration.zero);
        bloc.add(const NotificationDeleteResultShown(1));
      },
      skip: 2,
      expect: () => [seeded],
    );

    blocTest<NotificationBloc, NotificationState>(
      'delete all Left: the list and count come back with a failure result',
      build: () {
        when(
          () => mockDeleteAllNotificationsForUser(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('denied')));
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) => bloc.add(
        const DeleteAllNotificationsRequested(
          delegateUid: 'del1',
          organizationId: 'org1',
          notificationIds: ['a', 'b', 'c'],
        ),
      ),
      expect: () => [
        const NotificationLoaded(notifications: [], unreadCount: 0),
        NotificationLoaded(
          notifications: [a, b, c],
          unreadCount: 2,
          deleteResult: const NotificationDeleteResult(
            id: 1,
            kind: NotificationDeleteKind.all,
            succeeded: false,
          ),
        ),
      ],
    );
  });
}

class _FakeGetCached extends Fake implements GetCachedNotifications {
  _FakeGetCached(this.list);
  final List<NotificationEntity> list;

  @override
  Future<List<NotificationEntity>> call(String delegateUid) async => list;
}
