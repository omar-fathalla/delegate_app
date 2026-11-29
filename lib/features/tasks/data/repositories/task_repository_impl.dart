import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/messages/delegate_problem.dart';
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
    } catch (e, st) {
      return Left(taskWriteFailure(e, st, 'updateTaskStatus'));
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
      // TAS-467 review: the same split as updateTaskStatus.
      return Left(taskWriteFailure(e, st, 'updateTask'));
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

/// A failed task save (TAS-451 6.3, TAS-467): a network code is «التحديث
/// ماتسجلش، اتأكد من النت» with the delegate message; anything else is
/// recorded with a problem number. One place for updateTaskStatus,
/// updateTask and the shared-task save.
Failure taskWriteFailure(Object error, StackTrace stack, String where) {
  if (error is FirebaseException && isNetworkFirestoreCode(error.code)) {
    return const DelegateProblemFailure(
      'التحديث ماتسجلش. اتأكد من النت وجرّب تاني',
      DelegateMessage.taskUpdateFailed,
    );
  }
  return unexpectedServerFailure(error, stack, where);
}
