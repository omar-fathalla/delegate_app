part of 'photo_permission_bloc.dart';

abstract class PhotoPermissionState extends Equatable {
  const PhotoPermissionState();

  @override
  List<Object?> get props => [];
}

class PhotoPermissionInitial extends PhotoPermissionState {}

class PhotoPermissionLoading extends PhotoPermissionState {}

/// TAS-978: a permission request is on its way. Not a list load: screens
/// keep the list they show (no spinner). It also sits between two results,
/// so a second failure with the same text still reaches the listener.
class PhotoPermissionRequestInProgress extends PhotoPermissionState {}

class PhotoPermissionUploadInProgress extends PhotoPermissionState {}

class PhotoPermissionsLoaded extends PhotoPermissionState {
  final List<PhotoPermission> permissions;
  const PhotoPermissionsLoaded({required this.permissions});

  @override
  List<Object?> get props => [permissions];
}

class OngoingPermissionsLoaded extends PhotoPermissionState {
  final List<PhotoPermission> permissions;
  const OngoingPermissionsLoaded({required this.permissions});

  @override
  List<Object?> get props => [permissions];
}

/// TAS-990: what a photo permission action did. The bloc emits only the
/// kind; every screen shows it in the app language through
/// `photoPermissionActionText` (the Arabic text is the text the bloc used
/// to send, so Maestro flows still match).
enum PhotoPermissionActionResult {
  /// A new request was sent (TAS-758).
  requested,
  approvedActive,
  approvedWaitingSupervisor,
  rejected,
  enabled,
  paused,
  photoDeleted,
  permissionDeleted,
  branchesUpdated,
  datesUpdated,
}

class PermissionActionSuccess extends PhotoPermissionState {
  final PhotoPermission permission;
  final PhotoPermissionActionResult result;

  const PermissionActionSuccess({
    required this.permission,
    required this.result,
  });

  /// TAS-758: a new request was sent.
  bool get requested => result == PhotoPermissionActionResult.requested;

  @override
  List<Object?> get props => [permission, result];
}

class CapturedPhotosLoaded extends PhotoPermissionState {
  final List<CapturedPhoto> photos;
  const CapturedPhotosLoaded({required this.photos});

  @override
  List<Object?> get props => [photos];
}

class PhotoUploadSuccess extends PhotoPermissionState {
  final CapturedPhoto photo;
  final bool isOffline;

  const PhotoUploadSuccess({required this.photo, this.isOffline = false});

  @override
  List<Object?> get props => [photo, isOffline];
}

class PhotoPermissionActionSuccess extends PhotoPermissionState {
  /// TAS-990: the kind only; screens translate it.
  final PhotoPermissionActionResult result;

  const PhotoPermissionActionSuccess({required this.result});

  @override
  List<Object?> get props => [result];
}

class PhotoPermissionError extends PhotoPermissionState {
  final String message;

  /// TAS-467: the delegate's message (camera batch, reports tab). Staff
  /// screens keep reading [message].
  final DelegateProblemFailure? problem;

  /// TAS-856: the request was refused because the company already has an
  /// active or pending permission ([message] is then only a code).
  final bool alreadyExists;

  const PhotoPermissionError({
    required this.message,
    this.problem,
    this.alreadyExists = false,
  });

  @override
  List<Object?> get props => [message, problem, alreadyExists];
}

/// Mutation failure that must not replace an already-loaded list.
/// An action on an item failed: a snackbar, never a load failure, so the
/// screen keeps its list (TAS-1065).
class PhotoPermissionActionFailure extends PhotoPermissionState {
  final String message;

  /// The action that failed, so screens show their own translated line
  /// (TAS-1065). Null keeps [message].
  final PhotoPermissionActionResult? action;

  /// TAS-978: set when the server was not reached, so screens show the
  /// network line in the app language instead of the Arabic [message].
  final ServerUnreachableReason? unreachable;

  const PhotoPermissionActionFailure({
    required this.message,
    this.action,
    this.unreachable,
  });

  @override
  List<Object?> get props => [message, action, unreachable];
}

class PhotoDeleteSuccess extends PhotoPermissionState {}

class PhotoBatchUploadInProgress extends PhotoPermissionState {
  final int current;
  final int total;

  const PhotoBatchUploadInProgress({
    required this.current,
    required this.total,
  });

  @override
  List<Object?> get props => [current, total];
}

class PhotoBatchUploadSuccess extends PhotoPermissionState {
  final int uploadedCount;
  final bool isOffline;

  /// TAS-467 (5.4): photos that were neither uploaded nor saved on the
  /// phone. The camera keeps them so the delegate can try again.
  final List<File> failedFiles;

  /// The problem number recorded for [failedFiles], for support.
  final String? problemCode;

  const PhotoBatchUploadSuccess({
    required this.uploadedCount,
    this.isOffline = false,
    this.failedFiles = const [],
    this.problemCode,
  });

  @override
  List<Object?> get props => [
    uploadedCount,
    isOffline,
    failedFiles,
    problemCode,
  ];
}
