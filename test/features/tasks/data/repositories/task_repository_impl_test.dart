import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/messages/delegate_problem.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/exceptions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/data/repositories/task_repository_impl.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockTaskRemoteDataSource extends Mock implements TaskRemoteDataSource {}

class FakeTaskModel extends Fake implements TaskModel {}

void main() {
  late TaskRepositoryImpl repository;
  late MockTaskRemoteDataSource mockRemoteDataSource;

  setUpAll(() {
    registerFallbackValue(FakeTaskModel());
    registerFallbackValue(TaskStatus.pending);
  });

  setUp(() {
    mockRemoteDataSource = MockTaskRemoteDataSource();
    repository = TaskRepositoryImpl(remoteDataSource: mockRemoteDataSource);
  });

  final tTaskEntity = TaskEntity(
    uid: 'task123',
    title: 'Test Task',
    description: 'Task description',
    priority: TaskPriority.high,
    status: TaskStatus.completed,
    assignedTo: 'delegate456',
    assignedToName: 'Delegate Name',
    companyId: 'company789',
    createdBy: 'admin123',
    createdByName: 'Admin Name',
    dueDate: DateTime(2023, 1, 2),
    createdAt: DateTime(2023, 1, 1),
  );

  final tTaskModel = TaskModel.fromEntity(tTaskEntity);

  group('createTask', () {
    test(
      'should return created TaskEntity when remote data source is successful',
      () async {
        // Arrange
        when(
          () => mockRemoteDataSource.createTask(any(), any()),
        ).thenAnswer((_) async => tTaskModel);

        // Act
        final result = await repository.createTask('org123', tTaskEntity);

        // Assert
        expect(result, equals(Right<Failure, TaskEntity>(tTaskModel)));
        verify(
          () => mockRemoteDataSource.createTask('org123', any()),
        ).called(1);
      },
    );

    test(
      'should return ServerFailure when remote data source throws ServerException',
      () async {
        // Arrange
        when(
          () => mockRemoteDataSource.createTask(any(), any()),
        ).thenThrow(ServerException('Error creating task'));

        // Act
        final result = await repository.createTask('org123', tTaskEntity);

        // Assert
        // TAS-451: the raw text never reaches the person (10.2).
        final failure = (result as Left).value as ServerFailure;
        expect(failure.message, contains('حصلت مشكلة'));
        expect(failure.message, isNot(contains('Error creating task')));
      },
    );
  });

  group('updateTaskStatus', () {
    test('should return void when update is successful', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.updateTaskStatus(
          any(),
          any(),
          any(),
          notes: any(named: 'notes'),
          completedBy: any(named: 'completedBy'),
        ),
      ).thenAnswer((_) async => Future.value());

      // Act
      final result = await repository.updateTaskStatus(
        'org123',
        'task123',
        TaskStatus.completed,
      );

      // Assert
      expect(result, equals(const Right(null)));
    });

    test('should return ServerFailure when update fails', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.updateTaskStatus(
          any(),
          any(),
          any(),
          notes: any(named: 'notes'),
          completedBy: any(named: 'completedBy'),
        ),
      ).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );

      // Act
      final result = await repository.updateTaskStatus(
        'org123',
        'task123',
        TaskStatus.completed,
      );

      // Assert
      // TAS-451 (6.3): a network code says «check the internet».
      // TAS-467: the delegate message (6.3), same text.
      final f = (result as Left).value as DelegateProblemFailure;
      expect(f.problem, DelegateMessage.taskUpdateFailed);
      expect(f.message, 'التحديث ماتسجلش. اتأكد من النت وجرّب تاني');
    });

    test(
      'TAS-451 review: permission-denied gets a problem number, not «check the internet»',
      () async {
        when(
          () => mockRemoteDataSource.updateTaskStatus(
            any(),
            any(),
            any(),
            notes: any(named: 'notes'),
            completedBy: any(named: 'completedBy'),
          ),
        ).thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
        final result = await repository.updateTaskStatus(
          'org123',
          'task123',
          TaskStatus.completed,
        );
        final failure = (result as Left).value as ServerFailure;
        expect(failure.message, contains('حصلت مشكلة'));
        expect(failure.message, isNot(contains('النت')));
      },
    );
  });

  group('getAdminTasks', () {
    test('should return list of TaskEntity on success', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.getAdminTasks(
          any(),
          any(),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          lastDoc: any(named: 'lastDoc'),
        ),
      ).thenAnswer((_) async => [tTaskModel]);

      // Act
      final result = await repository.getAdminTasks('org123', 'company123');

      // Assert
      result.fold(
        (l) => fail('Should return Right'),
        (r) => expect(r, equals([tTaskModel])),
      );
    });

    test('should return ServerFailure on ServerException', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.getAdminTasks(
          any(),
          any(),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          lastDoc: any(named: 'lastDoc'),
        ),
      ).thenThrow(ServerException('Failed to get tasks'));

      // Act
      final result = await repository.getAdminTasks('org123', 'company123');

      // Assert
      // TAS-451: the raw text never reaches the person (10.2).
      final failure = (result as Left).value as ServerFailure;
      expect(failure.message, contains('حصلت مشكلة'));
      expect(failure.message, isNot(contains('Failed to get tasks')));
    });
  });

  group('getDelegateTasks', () {
    test('should return list of TaskEntity on success', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.getDelegateTasks(
          any(),
          any(),
          any(),
          any(),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          lastDoc: any(named: 'lastDoc'),
        ),
      ).thenAnswer((_) async => [tTaskModel]);

      // Act
      final result = await repository.getDelegateTasks(
        'org123',
        'delegate123',
        'company123',
        'marketing',
      );

      // Assert
      result.fold(
        (l) => fail('Should return Right'),
        (r) => expect(r, equals([tTaskModel])),
      );
    });
  });

  group('updateTask', () {
    test('should return void on success', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.updateTask(any(), any()),
      ).thenAnswer((_) async => Future.value());

      // Act
      final result = await repository.updateTask('org123', tTaskEntity);

      // Assert
      expect(result, equals(const Right(null)));
    });

    // TAS-467 review: updateTask splits network / other like updateTaskStatus.
    test('network code -> the delegate message, no number', () async {
      when(() => mockRemoteDataSource.updateTask(any(), any())).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
      final result = await repository.updateTask('org123', tTaskEntity);
      final f = (result as Left).value;
      expect(f, isA<DelegateProblemFailure>());
      expect(
        (f as DelegateProblemFailure).problem,
        DelegateMessage.taskUpdateFailed,
      );
    });

    test(
      'permission-denied -> a problem number, not «check the internet»',
      () async {
        when(() => mockRemoteDataSource.updateTask(any(), any())).thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
        final result = await repository.updateTask('org123', tTaskEntity);
        final f = (result as Left).value as ServerFailure;
        expect(f, isNot(isA<DelegateProblemFailure>()));
        expect(f.message, contains('حصلت مشكلة'));
      },
    );
  });

  group('deleteTask', () {
    test('should return void on success', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.deleteTask(any(), any()),
      ).thenAnswer((_) async => Future.value());

      // Act
      final result = await repository.deleteTask('org123', 'task123');

      // Assert
      expect(result, equals(const Right(null)));
    });

    test('should return ServerFailure on general exception', () async {
      // Arrange
      when(
        () => mockRemoteDataSource.deleteTask(any(), any()),
      ).thenThrow(Exception());

      // Act
      final result = await repository.deleteTask('org123', 'task123');

      // Assert
      expect(
        result,
        equals(const Left(ServerFailure('حدث خطأ أثناء حذف المهمة.'))),
      );
    });
  });
}
