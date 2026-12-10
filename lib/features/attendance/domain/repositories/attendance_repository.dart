import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_pagination_result.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_sync_outcome.dart';

abstract class AttendanceRepository {
  Future<Either<Failure, Attendance>> checkIn(
    String userId,
    double lat,
    double long, {
    required String companyId,
    required String organizationId,
    required String deviceInfo,
    String? branchName,
    String? branchId,
    String? branchOrganizationUID,
    String? delegateName,
    String? phoneNumber,
    String? companyName,
    String? personalPhotoURL,
    Map<String, dynamic>? qrProof,
  });
  Future<Either<Failure, Attendance>> checkOut(
    String attendanceId,
    double lat,
    double long, {
    required String userId,
    required String organizationId,
  });
  Future<Either<Failure, List<Attendance>>> getHistory(
    String userId,
    String organizationId, {
    String? nationalityID,
    String? phoneNumber,
  });
  Future<Either<Failure, AttendancePaginationResult>> getHistoryPaginated(
    String userId,
    String organizationId, {
    String? nationalityID,
    String? phoneNumber,
    int limit = 20,
    dynamic lastDoc,
  });

  /// All sessions whose check-in falls in [month], across all organizations.
  Future<Either<Failure, List<Attendance>>> getHistoryForMonth(
    String userId, {
    required DateTime month,
    String? nationalityID,
    String? phoneNumber,
  });

  /// Finds the active attendance session (no checkOutTime) for the delegate.
  Future<Either<Failure, Attendance?>> findActiveAttendance(
    String userId,
    String organizationId,
  );

  /// Synchronizes offline attendance records with the remote server.
  /// TAS-363: sends the attendance [userId] saved on the phone without
  /// network (nothing to do without a user). TAS-841: on success, how many
  /// were sent and whether the queue was empty with no network.
  Future<Either<Failure, AttendanceSyncOutcome>> syncPendingAttendance({
    String? userId,
  });

  /// Saves or updates a branch with its geofence data.
  Future<Either<Failure, void>> saveBranch({
    required String branchName,
    required double latitude,
    required double longitude,
    required double geofenceRadius,
    String? branchId,
    String? organizationUID,
  });
}
