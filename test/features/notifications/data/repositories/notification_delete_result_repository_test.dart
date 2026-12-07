import 'package:dartz/dartz.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_local_data_source.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:delegate_app/features/notifications/data/models/notification_model.dart';
import 'package:delegate_app/features/notifications/data/repositories/notification_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-661: the local cache changes only after the remote accepted the
/// delete; a refused delete leaves the cache as it was.
class _MockRemote extends Mock implements NotificationRemoteDataSource {}

void main() {
  late _MockRemote remote;
  late NotificationLocalDataSourceImpl local;
  late NotificationRepositoryImpl repository;

  NotificationModel model(String id) => NotificationModel(
    id: id,
    delegateUid: 'del-1',
    organizationId: 'org',
    companyId: 'co',
    title: 't',
    body: 'b',
    type: 'general',
    isRead: false,
    createdAt: DateTime(2026, 11, 30),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    local = NotificationLocalDataSourceImpl(
      sharedPreferences: await SharedPreferences.getInstance(),
    );
    await local.cacheNotifications('del-1', [model('n1'), model('n2')]);
    remote = _MockRemote();
    repository = NotificationRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
    );
  });

  Future<List<String>> cachedIds() async =>
      (await local.getCachedNotifications('del-1')).map((n) => n.id).toList();

  test('single delete refused: Left and the cache is unchanged', () async {
    when(
      () => remote.deleteNotificationForUser('n1', 'del-1'),
    ).thenThrow(Exception('permission-denied'));
    final result = await repository.deleteNotificationForUser('n1', 'del-1');
    expect(result.isLeft(), isTrue);
    expect(await cachedIds(), ['n1', 'n2']);
  });

  test('single delete accepted: Right and the card leaves the cache', () async {
    when(
      () => remote.deleteNotificationForUser('n1', 'del-1'),
    ).thenAnswer((_) async {});
    final result = await repository.deleteNotificationForUser('n1', 'del-1');
    expect(result, const Right<dynamic, void>(null));
    expect(await cachedIds(), ['n2']);
  });

  test('delete all refused: Left and the cache is unchanged', () async {
    when(
      () => remote.deleteAllNotificationsForUser(
        any(),
        any(),
        phoneNumber: any(named: 'phoneNumber'),
      ),
    ).thenThrow(Exception('denied'));
    final result = await repository.deleteAllNotificationsForUser(
      notificationIds: const ['n1', 'n2'],
      userUid: 'del-1',
    );
    expect(result.isLeft(), isTrue);
    expect(await cachedIds(), ['n1', 'n2']);
  });

  test('delete all accepted: the cache is cleared', () async {
    when(
      () => remote.deleteAllNotificationsForUser(
        any(),
        any(),
        phoneNumber: any(named: 'phoneNumber'),
      ),
    ).thenAnswer((_) async {});
    final result = await repository.deleteAllNotificationsForUser(
      notificationIds: const ['n1', 'n2'],
      userUid: 'del-1',
    );
    expect(result.isRight(), isTrue);
    expect(await cachedIds(), isEmpty);
  });
}
