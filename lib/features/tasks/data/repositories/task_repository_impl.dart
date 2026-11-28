import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/exceptions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/repositories/task_repository.dart';

class TaskRepositoryImpl implements TaskRepository {
  final TaskRemoteDataSource remoteDataSource;

  TaskRepositoryImpl({required this.remoteDataSource});

  @override
  Future<Either<Failure, TaskEntity>> createTask(
    String organizationId,
    TaskEntity task,
  ) async {
    try {
      final taskModel = TaskModel.fromEntity(task);
      final result = await remoteDataSource.createTask(
        organizationId,
        taskModel,
      );
      return Right(result);
    } on ServerException catch (e, st) {
      // TAS-451: no raw or English error text (10.2).
      return Left(unexpectedServerFailure(e, st, 'tasks'));
    } catch (e, st) {
      return Left(unexpectedServerFailure(e, st, 'tasks'));
    }
  }

  @override
  Future<Either<Failure, void>> updateTaskStatus(
    String organizationId,
    String taskId,
    TaskStatus newStatus, {
    String? notes,
    String? completedBy,
  }) async {
    try {
      await remoteDataSource.updateTaskStatus(
        organizationId,
        taskId,
        newStatus,
        notes: notes,
        completedBy: completedBy,
      );
      return const Right(null);
    } on ServerException catch (e, st) {
      // TAS-451: no raw or English error text (10.2).
      return Left(unexpectedServerFailure(e, st, 'tasks'));
    } on FirebaseException catch (e, st) {
      // TAS-451 (6.3): «check the internet» only for network codes; any
      // other code (permission-denied…) goes to Crashlytics with a number.
      if (const {
        'unavailable',
        'network-request-failed',
        'deadline-exceeded',
      }.contains(e.code)) {
        return const Left(
          ServerFailure('التحديث ماتسجلش. اتأكد من النت وجرّب تاني'),
        );
      }
      return Left(unexpectedServerFailure(e, st, 'updateTaskStatus'));
    } catch (e, st) {
      return Left(unexpectedServerFailure(e, st, 'updateTaskStatus'));
    }
  }

  @override
  Future<Either<Failure, List<TaskEntity>>> getAdminTasks(
    String organizationId,
    String companyId, {
    TaskStatus? status,
    int? limit,
    dynamic lastDoc,
    String? adminId,
    String? adminRoleName,
  }) async {
    try {
      final tasks = await remoteDataSource.getAdminTasks(
        organizationId,
        companyId,
        status: status,
        limit: limit,
        lastDoc: lastDoc,
        adminId: adminId,
        adminRoleName: adminRoleName,
      );
      return Right(tasks);
    } on ServerException catch (e, st) {
      // TAS-451: no raw or English error text (10.2).
      return Left(unexpectedServerFailure(e, st, 'tasks'));
    } catch (e, st) {
      return Left(unexpectedServerFailure(e, st, 'getAdminTasks'));
    }
  }

  @override
  Future<Either<Failure, List<TaskEntity>>> getDelegateTasks(
    String organizationId,
    String delegateId,
    String companyId,
    String delegateRoleName, {
    TaskStatus? status,
    int? limit,
    dynamic lastDoc,
  }) async {
    try {
      final tasks = await remoteDataSource.getDelegateTasks(
        organizationId,
        delegateId,
        companyId,
        delegateRoleName,
        status: status,
        limit: limit,
        lastDoc: lastDoc,
      );
      return Right(tasks);
    } on ServerException catch (e, st) {
      // TAS-451: no raw or English error text (10.2).
      return Left(unexpectedServerFailure(e, st, 'tasks'));
    } catch (e, st) {
      return Left(unexpectedServerFailure(e, st, 'getDelegateTasks'));
    }
  }

  @override
  Future<Either<Failure, void>> updateTask(
    String organizationId,
    TaskEntity task,
  ) async {
    try {
      await remoteDataSource.updateTask(
        organizationId,
        TaskModel.fromEntity(task),
      );
      return const Right(null);
    } catch (e, st) {
      return Left(unexpectedServerFailure(e, st, 'updateTask'));
    }
  }

  @override
  Future<Either<Failure, void>> deleteTask(
    String organizationId,
    String taskId,
  ) async {
    try {
      await remoteDataSource.deleteTask(organizationId, taskId);
      return const Right(null);
    } on ServerException catch (e, st) {
      // TAS-451: no raw or English error text (10.2).
      return Left(unexpectedServerFailure(e, st, 'tasks'));
    } catch (e) {
      return Left(ServerFailure('حدث خطأ أثناء حذف المهمة.'));
    }
  }
}
