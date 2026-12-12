part of 'attendance_bloc.dart';

abstract class AttendanceState extends Equatable {
  const AttendanceState();

  @override
  List<Object?> get props => [];
}

class AttendanceInitial extends AttendanceState {}

class AttendanceLoading extends AttendanceState {}

class AttendanceCheckedIn extends AttendanceState {
  final Attendance attendance;

  const AttendanceCheckedIn({required this.attendance});

  @override
  List<Object> get props => [attendance];
}

class AttendanceCheckedOut extends AttendanceState {
  final Attendance attendance;

  const AttendanceCheckedOut({required this.attendance});

  @override
  List<Object> get props => [attendance];
}

/// [rejected] (TAS-790): the queue was sent and the server refused a record;
/// the delegate shell says why, the attendance tab says nothing.
enum SyncStatus { initial, inProgress, success, failure, rejected }

/// TAS-628: how one sync ended. [id] grows with every sync of this bloc, so
/// the tab says each result once, whatever emits came in between; [announce]
/// is the one from the [SyncRequested] that started it. [offline] (TAS-841):
/// a success that sent nothing because the queue was empty and the phone had
/// no network.
class AttendanceSyncResult extends Equatable {
  const AttendanceSyncResult({
    required this.id,
    required this.status,
    required this.announce,
    this.offline = false,
  });

  final int id;
  final SyncStatus status;
  final bool announce;
  final bool offline;

  @override
  List<Object?> get props => [id, status, announce, offline];
}

class AttendanceHistoryLoaded extends AttendanceState {
  final List<Attendance> history;
  final Attendance? activeAttendance;
  final SyncStatus syncStatus;

  /// TAS-628: the last sync that ended (null: none yet in this bloc).
  final AttendanceSyncResult? lastSync;
  final dynamic lastDoc;
  final bool isLoadingMore;
  final bool hasReachedMax;

  const AttendanceHistoryLoaded({
    required this.history,
    this.activeAttendance,
    this.syncStatus = SyncStatus.initial,
    this.lastSync,
    this.lastDoc,
    this.hasReachedMax = false,
    this.isLoadingMore = false,
  });

  AttendanceHistoryLoaded copyWith({
    List<Attendance>? history,
    Attendance? activeAttendance,
    SyncStatus? syncStatus,
    AttendanceSyncResult? lastSync,
    dynamic lastDoc,
    bool? hasReachedMax,
    bool? isLoadingMore,
  }) {
    return AttendanceHistoryLoaded(
      history: history ?? this.history,
      activeAttendance: activeAttendance ?? this.activeAttendance,
      syncStatus: syncStatus ?? this.syncStatus,
      lastSync: lastSync ?? this.lastSync,
      lastDoc: lastDoc ?? this.lastDoc,
      hasReachedMax: hasReachedMax ?? this.hasReachedMax,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }

  @override
  List<Object?> get props => [
    history,
    activeAttendance,
    syncStatus,
    lastSync,
    lastDoc,
    hasReachedMax,
    isLoadingMore,
  ];
}

class AttendanceError extends AttendanceState {
  final String message;

  /// TAS-397: the refusal was «outside the branch's geofence», so the screen
  /// offers «الفرع مكانه غلط؟» next to the message.
  final bool outsideGeofence;

  /// TAS-451: the delegate message to show instead of [message].
  final DelegateProblemFailure? problem;

  const AttendanceError({
    required this.message,
    this.outsideGeofence = false,
    this.problem,
  });

  /// [message] plus the delegate message when [failure] carries one.
  factory AttendanceError.fromFailure(Failure failure) => AttendanceError(
    message: failure.message,
    problem: failure is DelegateProblemFailure ? failure : null,
  );

  @override
  List<Object> get props => [message, outsideGeofence, problem ?? ''];
}
