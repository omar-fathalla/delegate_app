part of 'notification_bloc.dart';

abstract class NotificationState extends Equatable {
  const NotificationState();

  @override
  List<Object?> get props => [];
}

class NotificationInitial extends NotificationState {}

class NotificationLoading extends NotificationState {}

/// TAS-661: which delete a [NotificationDeleteResult] reports.
enum NotificationDeleteKind { single, all }

/// TAS-661: the outcome of one delete, read once by the screen (snackbar)
/// and then cleared with [NotificationDeleteResultShown]. It rides on
/// [NotificationLoaded] instead of a [NotificationError], so a failed delete
/// never replaces the list with an error screen.
class NotificationDeleteResult extends Equatable {
  /// Unique per delete, so two equal outcomes in a row still differ.
  final int id;
  final NotificationDeleteKind kind;
  final bool succeeded;

  const NotificationDeleteResult({
    required this.id,
    required this.kind,
    required this.succeeded,
  });

  @override
  List<Object?> get props => [id, kind, succeeded];
}

class NotificationLoaded extends NotificationState {
  final List<NotificationEntity> notifications;
  final int unreadCount;

  /// TAS-661: one-time delete outcome; null once it was shown.
  final NotificationDeleteResult? deleteResult;

  /// TAS-825: one-time «تعليم الكل كمقروء» failure (a unique id per
  /// failure); null once it was shown. A success shows nothing: the list
  /// and the button already changed.
  final int? markAllReadFailureId;

  const NotificationLoaded({
    required this.notifications,
    required this.unreadCount,
    this.deleteResult,
    this.markAllReadFailureId,
  });

  /// [deleteResult] and [markAllReadFailureId] are not carried over: any
  /// later state drops them, so each outcome is delivered once.
  NotificationLoaded copyWith({
    List<NotificationEntity>? notifications,
    int? unreadCount,
    NotificationDeleteResult? deleteResult,
    int? markAllReadFailureId,
  }) {
    return NotificationLoaded(
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
      deleteResult: deleteResult,
      markAllReadFailureId: markAllReadFailureId,
    );
  }

  @override
  List<Object?> get props => [
    notifications,
    unreadCount,
    deleteResult,
    markAllReadFailureId,
  ];
}

class NotificationError extends NotificationState {
  final String message;

  const NotificationError(this.message);

  @override
  List<Object?> get props => [message];
}
