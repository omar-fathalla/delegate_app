import 'package:equatable/equatable.dart';

class NotificationEntity extends Equatable {
  final String id;
  final String delegateUid;
  final String organizationId;
  final String companyId;
  final String title;
  final String body;
  final String type;
  final String? taskId;
  final String? penaltyId;

  /// TAS-584: the photo-permission request a `photo_permission` alert is about.
  final String? permissionId;

  /// TAS-1106: the guide video a `help_video` alert is about (null: several).
  final String? videoId;
  final bool isRead;
  final DateTime createdAt;
  final List<String> deletedBy;
  final String? senderName;
  final String? senderRole;

  const NotificationEntity({
    required this.id,
    required this.delegateUid,
    required this.organizationId,
    required this.companyId,
    required this.title,
    required this.body,
    required this.type,
    this.taskId,
    this.penaltyId,
    this.permissionId,
    this.videoId,
    required this.isRead,
    required this.createdAt,
    this.deletedBy = const [],
    this.senderName,
    this.senderRole,
  });

  @override
  List<Object?> get props => [
    id,
    delegateUid,
    organizationId,
    companyId,
    title,
    body,
    type,
    taskId,
    permissionId,
    videoId,
    penaltyId,
    isRead,
    createdAt,
    deletedBy,
    senderName,
    senderRole,
  ];
}
