import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_local_data_source.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:delegate_app/features/notifications/data/models/notification_model.dart';
import 'package:delegate_app/features/notifications/data/repositories/notification_repository_impl.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockNotificationRemoteDataSource extends Mock
    implements NotificationRemoteDataSource {}

class MockNotificationLocalDataSource extends Mock
    implements NotificationLocalDataSource {}

void main() {
  late NotificationRepositoryImpl repository;
  late MockNotificationRemoteDataSource mockRemoteDataSource;

  setUp(() {
    mockRemoteDataSource = MockNotificationRemoteDataSource();
    repository = NotificationRepositoryImpl(
      remoteDataSource: mockRemoteDataSource,
    );
  });

  final tNotificationModel = NotificationModel(
    id: 'notification123',
    delegateUid: 'delegate123',
    organizationId: 'org123',
    companyId: 'company123',
    title: 'Test Notification',
    body: 'Notification body',
    type: 'general',
    taskId: 'task123',
    isRead: false,
    createdAt: DateTime(2023, 1, 1),
  );

  group('getNotifications', () {
    test('should return list of NotificationEntity on success', () async {
      when(
        () => mockRemoteDataSource.getNotifications(any(), any()),
      ).thenAnswer((_) async => [tNotificationModel]);

      final result = await repository.getNotifications('delegate123', 'org123');

      result.fold(
        (l) => fail('Should be Right'),
        (r) => expect(r, equals([tNotificationModel])),
      );
    });

    test('should return ServerFailure on ServerException', () async {
      when(
        () => mockRemoteDataSource.getNotifications(any(), any()),
      ).thenThrow(Exception('Failed to get notifications'));

      final result = await repository.getNotifications('delegate123', 'org123');

      expect(result, isA<Left<Failure, List<NotificationEntity>>>());
    });
  });

  group('getUnreadCount', () {
    test('should return stream of int', () {
      when(
        () => mockRemoteDataSource.getUnreadCount(any(), any()),
      ).thenAnswer((_) => Stream.value(2));

      final result = repository.getUnreadCount('delegate123', 'org123');

      expect(result, emits(2));
    });
  });

  group('markAsRead', () {
    test('should return void on success', () async {
      when(
        () => mockRemoteDataSource.markAsRead(any()),
      ).thenAnswer((_) async => {});

      final result = await repository.markAsRead('notif123');

      expect(result, equals(const Right(null)));
    });

    test('should return ServerFailure on exception', () async {
      when(() => mockRemoteDataSource.markAsRead(any())).thenThrow(Exception());

      final result = await repository.markAsRead('notif123');

      expect(result, isA<Left<Failure, void>>());
    });
  });

  group('markAllAsRead', () {
    test('should return void on success', () async {
      when(
        () => mockRemoteDataSource.markAllAsRead(
          any(),
          any(),
          notificationIds: any(named: 'notificationIds'),
        ),
      ).thenAnswer((_) async => {'n1'});

      final result = await repository.markAllAsRead(
        'delegate123',
        'org123',
        notificationIds: ['n1'],
      );

      expect(result, equals(const Right(null)));
    });

    test('should return ServerFailure on exception', () async {
      when(
        () => mockRemoteDataSource.markAllAsRead(
          any(),
          any(),
          notificationIds: any(named: 'notificationIds'),
        ),
      ).thenThrow(Exception());

      final result = await repository.markAllAsRead(
        'delegate123',
        'org123',
        notificationIds: ['n1'],
      );

      expect(result, isA<Left<Failure, void>>());
    });
  });

  // TAS-825: the cache changes only after the remote accepted, and only for
  // the ids it marked.
  group('TAS-825: markAllAsRead and the cache', () {
    late MockNotificationLocalDataSource local;
    late NotificationRepositoryImpl withCache;

    setUpAll(() => registerFallbackValue(<String>{}));

    setUp(() {
      local = MockNotificationLocalDataSource();
      withCache = NotificationRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
        localDataSource: local,
      );
      when(
        () => local.markAllAsReadInCache(any(), any()),
      ).thenAnswer((_) async {});
    });

    test('remote refuses: Left, the cache is not touched', () async {
      when(
        () => mockRemoteDataSource.markAllAsRead(
          any(),
          any(),
          notificationIds: any(named: 'notificationIds'),
        ),
      ).thenThrow(Exception('permission-denied'));

      final result = await withCache.markAllAsRead(
        'del1',
        'org1',
        notificationIds: ['n1', 'n2'],
      );

      expect(result, isA<Left<Failure, void>>());
      verifyNever(() => local.markAllAsReadInCache(any(), any()));
    });

    test(
      'remote accepts: only the ids it marked are marked in the cache',
      () async {
        when(
          () => mockRemoteDataSource.markAllAsRead(
            any(),
            any(),
            notificationIds: any(named: 'notificationIds'),
          ),
        ).thenAnswer((_) async => {'n1'});

        final result = await withCache.markAllAsRead(
          'del1',
          'org1',
          notificationIds: ['n1', 'gone'],
        );

        expect(result, equals(const Right(null)));
        verify(() => local.markAllAsReadInCache('del1', {'n1'})).called(1);
      },
    );
  });
}
