import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_notification_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_all_notifications_for_user.dart';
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
class MockMarkAllNotificationsRead extends Mock implements MarkAllNotificationsRead {}
class MockDeleteNotificationForUser extends Mock implements DeleteNotificationForUser {}
class MockDeleteAllNotificationsForUser extends Mock implements DeleteAllNotificationsForUser {}

class FakeGetNotificationsParams extends Fake implements GetNotificationsParams {}
class FakeGetUnreadCountParams extends Fake implements GetUnreadCountParams {}
class FakeMarkNotificationReadParams extends Fake implements MarkNotificationReadParams {}
class FakeMarkAllNotificationsReadParams extends Fake implements MarkAllNotificationsReadParams {}
class FakeDeleteNotificationForUserParams extends Fake implements DeleteNotificationForUserParams {}
class FakeDeleteAllNotificationsForUserParams extends Fake implements DeleteAllNotificationsForUserParams {}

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
    )
  ];

  test('initial state should be NotificationInitial', () {
    expect(bloc.state, equals(NotificationInitial()));
  });

  blocTest<NotificationBloc, NotificationState>(
    'should emit [NotificationLoading, NotificationLoaded] when LoadNotifications is successful',
    build: () {
      when(() => mockGetNotifications(any()))
          .thenAnswer((_) async => Right(tNotificationList));
      return bloc;
    },
    act: (bloc) => bloc.add(const LoadNotifications(delegateUid: 'del1', organizationId: 'org1')),
    expect: () => [
      NotificationLoading(),
      NotificationLoaded(notifications: tNotificationList, unreadCount: 1),
    ],
  );

  blocTest<NotificationBloc, NotificationState>(
    'should emit [NotificationLoading, NotificationError] when LoadNotifications fails',
    build: () {
      when(() => mockGetNotifications(any()))
          .thenAnswer((_) async => const Left(ServerFailure('Error')));
      return bloc;
    },
    act: (bloc) => bloc.add(const LoadNotifications(delegateUid: 'del1', organizationId: 'org1')),
    expect: () => [
      NotificationLoading(),
      const NotificationError('Error'),
    ],
  );

  blocTest<NotificationBloc, NotificationState>(
    'should emit NotificationLoaded with updated count on UnreadCountUpdated',
    build: () => bloc,
    act: (bloc) => bloc.add(const UnreadCountUpdated(5)),
    expect: () => [
      const NotificationLoaded(notifications: [], unreadCount: 5),
    ],
  );

  blocTest<NotificationBloc, NotificationState>(
    'should call markNotificationRead and reload notifications on MarkAsRead',
    build: () {
      when(() => mockMarkNotificationRead(any()))
          .thenAnswer((_) async => const Right(null));
      when(() => mockGetNotifications(any()))
          .thenAnswer((_) async => Right(tNotificationList));
      return bloc;
    },
    act: (bloc) => bloc.add(const MarkAsRead(notificationId: 'notif1', delegateUid: 'del1', organizationId: 'org1')),
    expect: () => [
      NotificationLoading(),
      NotificationLoaded(notifications: tNotificationList, unreadCount: 1),
    ],
    verify: (_) {
      verify(() => mockMarkNotificationRead(any())).called(1);
      verify(() => mockGetNotifications(any())).called(1);
    },
  );

  blocTest<NotificationBloc, NotificationState>(
    'should call markAllNotificationsRead and reload notifications on MarkAllAsRead',
    build: () {
      when(() => mockMarkAllNotificationsRead(any()))
          .thenAnswer((_) async => const Right(null));
      when(() => mockGetNotifications(any()))
          .thenAnswer((_) async => Right(tNotificationList));
      return bloc;
    },
    act: (bloc) => bloc.add(const MarkAllAsRead(delegateUid: 'del1', organizationId: 'org1')),
    expect: () => [
      NotificationLoading(),
      NotificationLoaded(notifications: tNotificationList, unreadCount: 1),
    ],
    verify: (_) {
      verify(() => mockMarkAllNotificationsRead(any())).called(1);
      verify(() => mockGetNotifications(any())).called(1);
    },
  );

  blocTest<NotificationBloc, NotificationState>(
    'should clear state immediately and call deleteAllNotificationsForUser on DeleteAllNotificationsRequested',
    build: () {
      when(() => mockDeleteAllNotificationsForUser(any()))
          .thenAnswer((_) async => const Right(null));
      return bloc;
    },
    act: (bloc) => bloc.add(const DeleteAllNotificationsRequested(
      delegateUid: 'del1',
      organizationId: 'org1',
      notificationIds: ['1', '2'],
    )),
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
        when(() => mockDeleteNotificationForUser(any()))
            .thenAnswer((_) async => const Right(null));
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
        when(() => mockDeleteNotificationForUser(any()))
            .thenAnswer((_) async => const Left(ServerFailure('permission-denied')));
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
        when(() => mockDeleteNotificationForUser(any()))
            .thenAnswer((_) async => const Left(ServerFailure('x')));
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
        when(() => mockDeleteAllNotificationsForUser(any()))
            .thenAnswer((_) async => const Left(ServerFailure('denied')));
        return bloc;
      },
      seed: () => seeded,
      act: (bloc) => bloc.add(const DeleteAllNotificationsRequested(
        delegateUid: 'del1',
        organizationId: 'org1',
        notificationIds: ['a', 'b', 'c'],
      )),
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
