import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tCreatedAt = DateTime(2023, 1, 1);
  final tDueDate = DateTime(2023, 1, 2);
  final tCompletedAt = DateTime(2023, 1, 3);

  final tTaskModel = TaskModel(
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
    dueDate: tDueDate,
    createdAt: tCreatedAt,
    completedAt: tCompletedAt,
    completedBy: 'delegate456',
    notes: 'Task completed successfully',
  );

  test('should be a subclass of TaskEntity', () {
    expect(tTaskModel, isA<TaskEntity>());
  });

  group('fromEntity', () {
    test('should return a valid model from entity', () {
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
        dueDate: tDueDate,
        createdAt: tCreatedAt,
        completedAt: tCompletedAt,
        completedBy: 'delegate456',
        notes: 'Task completed successfully',
      );

      final result = TaskModel.fromEntity(tTaskEntity);

      expect(result, equals(tTaskModel));
    });
  });

  group('fromFirestore', () {
    final data = {
      'title': 'Test Task',
      'description': 'Task description',
      'priority': 'high',
      'status': 'completed',
      'assignedTo': 'delegate456',
      'assignedToName': 'Delegate Name',
      'companyId': 'company789',
      'createdBy': 'admin123',
      'createdByName': 'Admin Name',
      'dueDate': Timestamp.fromDate(tDueDate),
      'createdAt': Timestamp.fromDate(tCreatedAt),
      'completedAt': Timestamp.fromDate(tCompletedAt),
      'completedBy': 'delegate456',
      'notes': 'Task completed successfully',
    };
    Future<TaskModel> read(Map<String, dynamic> data) async {
      final ref = FakeFirebaseFirestore().doc('organizations/o1/tasks/task123');
      await ref.set(data);
      return TaskModel.fromFirestore(await ref.get());
    }

    test('the document, and the chain it is in', () async {
      final result = await read(data);
      expect(result.organizationId, 'o1');
      expect(result.chainIds, isEmpty);
      expect(result.toFirestore(), tTaskModel.toFirestore());
      expect(result.uid, 'task123');
    });

    test('the chains of a task for several (TAS-1194)', () async {
      final chains = ['o1', 'o2'];
      final result = await read({...data, 'chainIds': chains});
      expect(result.chainIds, chains);
      expect(result.toFirestore()['chainIds'], chains);
      expect((await read({...data, 'chainIds': 'bad'})).chainIds, isEmpty);
    });
  });

  group('toFirestore', () {
    test('should return a JSON map containing the proper data', () {
      final result = tTaskModel.toFirestore();

      final expectedMap = {
        'title': 'Test Task',
        'description': 'Task description',
        'priority': 'high',
        'status': 'completed',
        'assignedTo': 'delegate456',
        'assignedToName': 'Delegate Name',
        'companyId': 'company789',
        'createdBy': 'admin123',
        'createdByName': 'Admin Name',
        'dueDate': Timestamp.fromDate(tDueDate),
        'createdAt': Timestamp.fromDate(tCreatedAt),
        'completedAt': Timestamp.fromDate(tCompletedAt),
        'completedBy': 'delegate456',
        'notes': 'Task completed successfully',
      };

      expect(result, equals(expectedMap));
    });
  });
}
