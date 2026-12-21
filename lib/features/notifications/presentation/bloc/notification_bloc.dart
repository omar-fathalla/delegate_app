import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_cached_notifications.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_notification_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_all_notifications_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_notifications.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_unread_count.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_all_notifications_read.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_notification_read.dart';
import 'package:equatable/equatable.dart';
import 'package:delegate_app/features/notifications/domain/notification_account_cutoff.dart';

part 'notification_event.dart';
part 'notification_state.dart';

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  final GetNotifications getNotifications;
  final GetCachedNotifications? getCachedNotifications;
  final GetUnreadCount getUnreadCount;
  final MarkNotificationRead markNotificationRead;
  final MarkAllNotificationsRead markAllNotificationsRead;
  final DeleteNotificationForUser deleteNotificationForUser;
  final DeleteAllNotificationsForUser deleteAllNotificationsForUser;

  StreamSubscription<int>? _unreadCountSubscription;
  int _currentUnreadCount = 0;
  String? _currentUserRole;
  DateTime? _currentAccountCreatedAt;
  int _deleteResultSeq = 0;

  /// TAS-1017: single deletes still waiting for the server.
  int _deletesInFlight = 0;
  Completer<void>? _deletesSettled;

  /// Completes once no single delete is waiting for the server, so its
  /// result (the card and the unread count back on failure) has been
  /// emitted. [close] drops any state emitted after it, so a caller that
  /// closes the bloc right after sending a delete waits for this first.
  Future<void> get deletesSettled => _deletesInFlight == 0
      ? Future<void>.value()
      : (_deletesSettled ??= Completer<void>()).future;

  /// TAS-825: set by the first list from the server. After it the count
  /// comes from the list, so a late [UnreadCountUpdated] (one fetch started
  /// before «تعليم الكل») cannot put the old number back.
  bool _remoteListLoaded = false;

  NotificationBloc({
    required this.getNotifications,
    this.getCachedNotifications,
    required this.getUnreadCount,
    required this.markNotificationRead,
    required this.markAllNotificationsRead,
    required this.deleteNotificationForUser,
    required this.deleteAllNotificationsForUser,
  }) : super(NotificationInitial()) {
    on<LoadNotifications>(_onLoadNotifications);
    on<SubscribeToUnreadCount>(_onSubscribeToUnreadCount);
    on<UnreadCountUpdated>(_onUnreadCountUpdated);
    on<MarkAsRead>(_onMarkAsRead);
    on<MarkAllAsRead>(_onMarkAllAsRead);
    on<DeleteNotificationRequested>(_onDeleteNotification);
    on<DeleteAllNotificationsRequested>(_onDeleteAllNotifications);
    on<NotificationDeleteResultShown>(_onDeleteResultShown);
    on<NotificationMarkAllReadFailureShown>(_onMarkAllReadFailureShown);
  }

  Future<void> _onLoadNotifications(
    LoadNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (event.userRole != null) _currentUserRole = event.userRole;
    if (event.accountCreatedAt != null) {
      _currentAccountCreatedAt = event.accountCreatedAt;
    }

    final role = event.userRole ?? _currentUserRole;
    final isDelegate =
        role != null &&
        role.toLowerCase().contains('delegate') &&
        !role.toLowerCase().contains('supervisor') &&
        !role.toLowerCase().contains('admin');
    final createdAt = event.accountCreatedAt ?? _currentAccountCreatedAt;

    // 1. Instant Cache-First Load (0 ms)
    List<NotificationEntity> cachedList = [];
    if (getCachedNotifications != null) {
      try {
        cachedList = await getCachedNotifications!(event.delegateUid);
        if (cachedList.isNotEmpty) {
          if (isDelegate) {
            cachedList = cachedList.where((n) {
              final isAttendance =
                  n.type == 'attendance_check_in' ||
                  n.type == 'attendance_check_out';
              return !isAttendance;
            }).toList();
          }
          cachedList = cachedList
              .where(
                (n) => !shouldHideNotificationForAccountAge(
                  notificationCreatedAt: n.createdAt,
                  sessionCreatedAt: createdAt,
                ),
              )
              .toList();

          if (cachedList.isNotEmpty) {
            // TAS-825: the count always comes from the list on screen.
            _currentUnreadCount = cachedList.where((n) => !n.isRead).length;
            emit(
              NotificationLoaded(
                notifications: cachedList,
                unreadCount: _currentUnreadCount,
              ),
            );
          }
        }
      } catch (_) {}
    }

    if (cachedList.isEmpty) {
      emit(NotificationLoading());
    }

    // 2. Background Remote Sync (Stale-While-Revalidate)
    final result = await getNotifications(
      GetNotificationsParams(
        delegateUid: event.delegateUid,
        organizationId: event.organizationId,
        phoneNumber: event.phoneNumber,
        userRole: role,
        accountCreatedAt: createdAt,
      ),
    );

    result.fold(
      (failure) {
        if (cachedList.isEmpty) {
          emit(NotificationError(failure.message));
        }
      },
      (notifications) {
        _remoteListLoaded = true;
        _currentUnreadCount = notifications.where((n) => !n.isRead).length;
        emit(
          NotificationLoaded(
            notifications: notifications,
            unreadCount: _currentUnreadCount,
          ),
        );
      },
    );
  }

  Future<void> _onSubscribeToUnreadCount(
    SubscribeToUnreadCount event,
    Emitter<NotificationState> emit,
  ) async {
    if (event.userRole != null) _currentUserRole = event.userRole;
    if (event.accountCreatedAt != null) {
      _currentAccountCreatedAt = event.accountCreatedAt;
    }

    await _unreadCountSubscription?.cancel();

    _unreadCountSubscription =
        getUnreadCount(
          GetUnreadCountParams(
            delegateUid: event.delegateUid,
            organizationId: event.organizationId,
            phoneNumber: event.phoneNumber,
            userRole: event.userRole ?? _currentUserRole,
            accountCreatedAt:
                event.accountCreatedAt ?? _currentAccountCreatedAt,
          ),
        ).listen((count) {
          add(UnreadCountUpdated(count));
        });
  }

  void _onUnreadCountUpdated(
    UnreadCountUpdated event,
    Emitter<NotificationState> emit,
  ) {
    // TAS-825: the list is the source of truth once it came from the server.
    if (_remoteListLoaded) return;
    _currentUnreadCount = event.count;
    if (state is NotificationLoaded) {
      emit((state as NotificationLoaded).copyWith(unreadCount: event.count));
    } else {
      emit(
        NotificationLoaded(notifications: const [], unreadCount: event.count),
      );
    }
  }

  Future<void> _onMarkAsRead(
    MarkAsRead event,
    Emitter<NotificationState> emit,
  ) async {
    await markNotificationRead(
      MarkNotificationReadParams(notificationId: event.notificationId),
    );

    // Reload notifications
    add(
      LoadNotifications(
        delegateUid: event.delegateUid,
        organizationId: event.organizationId,
        phoneNumber: event.phoneNumber,
        userRole: _currentUserRole,
        accountCreatedAt: _currentAccountCreatedAt,
      ),
    );
  }

  // TAS-825: optimistic, like «حذف الكل» (TAS-661): the list turns read and
  // the button hides at once; on failure the list goes back to what it was
  // and the failure is a one-time field the screen shows once.
  Future<void> _onMarkAllAsRead(
    MarkAllAsRead event,
    Emitter<NotificationState> emit,
  ) async {
    final before = state is NotificationLoaded
        ? state as NotificationLoaded
        : null;
    final unreadBefore = _currentUnreadCount;
    final ids = event.notificationIds.toSet();

    if (before != null) {
      final optimistic = before.notifications
          .map((n) => ids.contains(n.id) ? _readCopy(n) : n)
          .toList();
      _currentUnreadCount = optimistic.where((n) => !n.isRead).length;
      emit(
        before.copyWith(
          notifications: optimistic,
          unreadCount: _currentUnreadCount,
        ),
      );
    }

    final result = await markAllNotificationsRead(
      MarkAllNotificationsReadParams(
        delegateUid: event.delegateUid,
        organizationId: event.organizationId,
        notificationIds: event.notificationIds,
      ),
    );

    result.fold((_) {
      // Put back only what this tap changed, on the list as it is now (a
      // delete or a reload may have happened meanwhile).
      final current = state;
      if (current is! NotificationLoaded) {
        _currentUnreadCount = unreadBefore;
        return;
      }
      final original = {
        for (final n in before?.notifications ?? const <NotificationEntity>[])
          if (!n.isRead && ids.contains(n.id)) n.id: n,
      };
      final restored = current.notifications
          .map((n) => original[n.id] ?? n)
          .toList();
      _currentUnreadCount = restored.where((n) => !n.isRead).length;
      emit(
        NotificationLoaded(
          notifications: restored,
          unreadCount: _currentUnreadCount,
          markAllReadFailureId: ++_deleteResultSeq,
        ),
      );
    }, (_) {});
  }

  static NotificationEntity _readCopy(NotificationEntity n) => n.isRead
      ? n
      : NotificationEntity(
          id: n.id,
          delegateUid: n.delegateUid,
          organizationId: n.organizationId,
          companyId: n.companyId,
          title: n.title,
          body: n.body,
          type: n.type,
          taskId: n.taskId,
          penaltyId: n.penaltyId,
          permissionId: n.permissionId,
          isRead: true,
          createdAt: n.createdAt,
          deletedBy: n.deletedBy,
          senderName: n.senderName,
          senderRole: n.senderRole,
        );

  void _onMarkAllReadFailureShown(
    NotificationMarkAllReadFailureShown event,
    Emitter<NotificationState> emit,
  ) {
    final current = state;
    if (current is NotificationLoaded &&
        current.markAllReadFailureId == event.failureId) {
      emit(current.copyWith());
    }
  }

  NotificationDeleteResult _deleteResult(
    NotificationDeleteKind kind, {
    required bool succeeded,
  }) => NotificationDeleteResult(
    id: ++_deleteResultSeq,
    kind: kind,
    succeeded: succeeded,
  );

  // TAS-661: optimistic removal, then the real result. On failure the card
  // goes back to where it was (and the unread count with it); the outcome is
  // a one-time field on NotificationLoaded, never a NotificationError.
  Future<void> _onDeleteNotification(
    DeleteNotificationRequested event,
    Emitter<NotificationState> emit,
  ) async {
    _deletesInFlight++;
    try {
      await _deleteNotification(event, emit);
    } finally {
      if (--_deletesInFlight == 0) {
        _deletesSettled?.complete();
        _deletesSettled = null;
      }
    }
  }

  Future<void> _deleteNotification(
    DeleteNotificationRequested event,
    Emitter<NotificationState> emit,
  ) async {
    NotificationEntity? removed;
    var removedAt = -1;
    if (state is NotificationLoaded) {
      final currentList = (state as NotificationLoaded).notifications;
      removedAt = currentList.indexWhere((n) => n.id == event.notificationId);
      if (removedAt >= 0) removed = currentList[removedAt];
      final updatedList = currentList
          .where((n) => n.id != event.notificationId)
          .toList();
      emit(
        (state as NotificationLoaded).copyWith(
          notifications: updatedList,
          unreadCount: updatedList.where((n) => !n.isRead).length,
        ),
      );
    }

    final result = await deleteNotificationForUser(
      DeleteNotificationForUserParams(
        notificationId: event.notificationId,
        userUid: event.delegateUid,
      ),
    );

    final current = state;
    if (current is! NotificationLoaded) return;
    result.fold(
      (_) {
        final restored = [...current.notifications];
        if (removed != null && !restored.any((n) => n.id == removed!.id)) {
          restored.insert(removedAt.clamp(0, restored.length), removed);
        }
        emit(
          current.copyWith(
            notifications: restored,
            unreadCount: restored.where((n) => !n.isRead).length,
            deleteResult: _deleteResult(
              NotificationDeleteKind.single,
              succeeded: false,
            ),
          ),
        );
      },
      (_) => emit(
        current.copyWith(
          deleteResult: _deleteResult(
            NotificationDeleteKind.single,
            succeeded: true,
          ),
        ),
      ),
    );
  }

  Future<void> _onDeleteAllNotifications(
    DeleteAllNotificationsRequested event,
    Emitter<NotificationState> emit,
  ) async {
    final before = state is NotificationLoaded
        ? state as NotificationLoaded
        : null;
    final unreadBefore = _currentUnreadCount;

    // 1. Instant Optimistic UI Clear (0 ms)
    _currentUnreadCount = 0;
    emit(const NotificationLoaded(notifications: [], unreadCount: 0));

    // 2. Perform Firestore soft-deletion
    final result = await deleteAllNotificationsForUser(
      DeleteAllNotificationsForUserParams(
        notificationIds: event.notificationIds,
        userUid: event.delegateUid,
        phoneNumber: event.phoneNumber,
      ),
    );

    // 3. TAS-661: report the result; on failure put the list back.
    final current = state is NotificationLoaded
        ? state as NotificationLoaded
        : const NotificationLoaded(notifications: [], unreadCount: 0);
    result.fold(
      (_) {
        _currentUnreadCount = unreadBefore;
        emit(
          NotificationLoaded(
            notifications: before?.notifications ?? current.notifications,
            unreadCount: before?.unreadCount ?? current.unreadCount,
            deleteResult: _deleteResult(
              NotificationDeleteKind.all,
              succeeded: false,
            ),
          ),
        );
      },
      (_) => emit(
        current.copyWith(
          deleteResult: _deleteResult(
            NotificationDeleteKind.all,
            succeeded: true,
          ),
        ),
      ),
    );
  }

  void _onDeleteResultShown(
    NotificationDeleteResultShown event,
    Emitter<NotificationState> emit,
  ) {
    final current = state;
    if (current is NotificationLoaded &&
        current.deleteResult?.id == event.resultId) {
      emit(current.copyWith());
    }
  }

  @override
  Future<void> close() {
    _unreadCountSubscription?.cancel();
    return super.close();
  }
}
