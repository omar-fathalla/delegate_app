import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';

abstract class NotificationRepository {
  Future<Either<Failure, List<NotificationEntity>>> getNotifications(
    String delegateUid,
    String organizationId, {
    String? phoneNumber,
    String? userRole,
    DateTime? accountCreatedAt,
  });

  Future<List<NotificationEntity>> getCachedNotifications(String delegateUid);

  Stream<int> getUnreadCount(
    String delegateUid,
    String organizationId, {
    String? phoneNumber,
    String? userRole,
    DateTime? accountCreatedAt,
  });

  Future<Either<Failure, void>> markAsRead(String notificationId);

  /// TAS-825: [notificationIds] are the unread notifications the user sees.
  Future<Either<Failure, void>> markAllAsRead(
    String delegateUid,
    String organizationId, {
    required List<String> notificationIds,
  });

  Future<Either<Failure, void>> deleteNotificationForUser(
    String notificationId,
    String userUid,
  );

  Future<Either<Failure, void>> deleteAllNotificationsForUser({
    required List<String> notificationIds,
    required String userUid,
    String? phoneNumber,
  });
}
