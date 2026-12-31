import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore fakeFirestore;
  late TaskRemoteDataSourceImpl dataSource;

  setUp(() {
    fakeFirestore = FakeFirebaseFirestore();
    dataSource = TaskRemoteDataSourceImpl(firestore: fakeFirestore);
  });

  final tTaskModel = TaskModel(
    uid:
        'test_task_1', // UID is ignored during creation as it generates a new one, but we can set it for updating
    title: 'Test Task',
    description: 'Description',
    priority: TaskPriority.high,
    status: TaskStatus.pending,
    assignedTo: 'delegate123',
    assignedToName: 'Delegate',
    companyId: 'company123',
    createdBy: 'admin123',
    createdByName: 'Admin',
    dueDate: DateTime(2023, 1, 2),
    createdAt: DateTime(2023, 1, 1),
  );

  // TAS-1167: the blocs pass the last task's createdAt or id. Both used to be
  // ignored, so «load more» read the first page again, forever.
  group('the next page', () {
    setUp(() async {
      for (var i = 0; i < 5; i++) {
        await fakeFirestore
            .doc('organizations/org123/tasks/t$i')
            .set(
              TaskModel.fromEntity(
                tTaskModel.copyWith(createdAt: DateTime(2026, 1, 10 - i)),
              ).toFirestore(),
            );
      }
    });

    // The fake's startAfter ignores a descending order and returns nothing, so
    // this only proves that the first page does not come back.
    test('of the staff list is not the first page again', () async {
      final first = await dataSource.getAdminTasks(
        'org123',
        'company123',
        limit: 2,
      );
      final next = await dataSource.getAdminTasks(
        'org123',
        'company123',
        limit: 2,
        lastDoc: first.last.createdAt,
      );
      expect(first.map((t) => t.uid), ['t0', 't1']);
      expect(
        next.map((t) => t.uid),
        isNot(anyOf(contains('t0'), contains('t1'))),
      );
    });

    test(
      'of the delegate list starts after the last task, deleted or not',
      () async {
        Future<List<String>> page(Object? last) async => [
          for (final t in await dataSource.getDelegateTasks(
            'org123',
            'delegate123',
            'company123',
            'delegate',
            limit: 2,
            lastDoc: last,
          ))
            t.uid,
        ];
        expect(await page(null), ['t0', 't1']);
        final last = await fakeFirestore
            .collection('organizations/org123/tasks')
            .doc('t1')
            .get();
        expect(await page(last), ['t2', 't3']);
        // TAS-1180: the cursor is a time, so no document has to be there still.
        // (The fake's startAfter by value ignores the descending order.)
        expect(
          await page((last.data()!['createdAt'] as Timestamp).toDate()),
          isNot(anyOf(contains('t0'), contains('t1'))),
        );
      },
    );
  });

  group('createTask', () {
    test(
      'should add task to firestore and return model with generated ID',
      () async {
        // Act
        final result = await dataSource.createTask('org123', tTaskModel);

        // Assert
        expect(result.title, equals(tTaskModel.title));
        expect(result.uid, isNotEmpty);

        final doc = await fakeFirestore
            .collection('organizations')
            .doc('org123')
            .collection('tasks')
            .doc(result.uid)
            .get();

        expect(doc.exists, isTrue);
        expect(doc.data()!['title'], equals('Test Task'));
      },
    );
    // TAS-1105: the create path rebuilt the model field by field and left
    // the checklist out, so a task sent with steps was saved without them.
    test('keeps the checklist steps and the require-all flag', () async {
      final withSteps = TaskModel.fromEntity(
        tTaskModel.copyWith(
          checklist: const [
            TaskChecklistItem(id: 'sa1', title: 'Check shelf'),
            TaskChecklistItem(id: 'sb2', title: 'Count stock'),
            TaskChecklistItem(id: 'sc3', title: 'Take photo'),
          ],
          requireAllChecklistItems: true,
        ),
      );

      final result = await dataSource.createTask('org123', withSteps);

      final data =
          (await fakeFirestore
                  .collection('organizations')
                  .doc('org123')
                  .collection('tasks')
                  .doc(result.uid)
                  .get())
              .data()!;
      expect(data['checklist'], [
        {'id': 'sa1', 'title': 'Check shelf'},
        {'id': 'sb2', 'title': 'Count stock'},
        {'id': 'sc3', 'title': 'Take photo'},
      ]);
      expect(data['checklistIds'], ['sa1', 'sb2', 'sc3']);
      expect(data['requireAllChecklistItems'], isTrue);
      expect(data.containsKey('checklistDone'), isFalse);
      expect(result.checklist.map((i) => i.title), [
        'Check shelf',
        'Count stock',
        'Take photo',
      ]);
    });
  });

  group('updateTaskStatus', () {
    test('should update status, notes, and completed fields', () async {
      // Arrange
      final docRef = fakeFirestore
          .collection('organizations')
          .doc('org123')
          .collection('tasks')
          .doc('task_to_update');
      await docRef.set(tTaskModel.toFirestore());

      // Act
      await dataSource.updateTaskStatus(
        'org123',
        'task_to_update',
        TaskStatus.completed,
        notes: 'Done',
        completedBy: 'delegate123',
      );

      // Assert
      final doc = await docRef.get();
      expect(doc.data()!['status'], equals('completed'));
      expect(doc.data()!['notes'], equals('Done'));
      expect(doc.data()!['completedBy'], equals('delegate123'));
      expect(doc.data()!['completedAt'], isNotNull);
    });
  });

  group('getAdminTasks', () {
    test('should return tasks ordered by createdAt for a company', () async {
      // Arrange
      final colRef = fakeFirestore
          .collection('organizations')
          .doc('org123')
          .collection('tasks');
      await colRef.add({
        ...tTaskModel.toFirestore(),
        'createdAt': Timestamp.fromDate(DateTime(2023, 1, 1)),
      });
      await colRef.add({
        ...tTaskModel.toFirestore(),
        'createdAt': Timestamp.fromDate(DateTime(2023, 1, 2)),
      });

      // Act
      final result = await dataSource.getAdminTasks('org123', 'company123');

      // Assert
      expect(result.length, equals(2));
      // Should be descending order
      expect(result[0].createdAt.isAfter(result[1].createdAt), isTrue);
    });

    test('should filter by status if provided', () async {
      // Arrange
      final colRef = fakeFirestore
          .collection('organizations')
          .doc('org123')
          .collection('tasks');
      await colRef.add({...tTaskModel.toFirestore(), 'status': 'pending'});
      await colRef.add({...tTaskModel.toFirestore(), 'status': 'completed'});

      // Act
      final result = await dataSource.getAdminTasks(
        'org123',
        'company123',
        status: TaskStatus.completed,
      );

      // Assert
      expect(result.length, equals(1));
      expect(result.first.status, equals(TaskStatus.completed));
    });
  });

  group('getDelegateTasks', () {
    test(
      'should return tasks assigned to delegate or all/branches for a company',
      () async {
        // Arrange
        final colRef = fakeFirestore
            .collection('organizations')
            .doc('org123')
            .collection('tasks');
        await colRef.add({
          ...tTaskModel.toFirestore(),
          'assignedTo': 'delegate123',
        });
        await colRef.add({...tTaskModel.toFirestore(), 'assignedTo': 'all'});
        await colRef.add({
          ...tTaskModel.toFirestore(),
          'assignedTo': 'other_delegate',
        }); // Shouldn't be returned

        // Act
        final result = await dataSource.getDelegateTasks(
          'org123',
          'delegate123',
          'company123',
          'marketing',
        );

        // Assert
        expect(result.length, equals(2));
      },
    );
  });

  group('updateTask', () {
    test('should update all fields of a task', () async {
      // Arrange
      final docRef = fakeFirestore
          .collection('organizations')
          .doc('org123')
          .collection('tasks')
          .doc('task_to_edit');
      await docRef.set(tTaskModel.toFirestore());

      final updatedModel = TaskModel(
        uid: 'task_to_edit',
        title: 'Updated Title',
        description: 'Updated Desc',
        priority: TaskPriority.low,
        status: TaskStatus.inProgress,
        assignedTo: 'delegate123',
        assignedToName: 'Delegate',
        companyId: 'company123',
        createdBy: 'admin123',
        createdByName: 'Admin',
        dueDate: DateTime(2023, 1, 2),
        createdAt: DateTime(2023, 1, 1),
      );

      // Act
      await dataSource.updateTask('org123', updatedModel);

      // Assert
      final doc = await docRef.get();
      expect(doc.data()!['title'], equals('Updated Title'));
      expect(doc.data()!['status'], equals('inProgress'));
    });

    // TAS-1108: finishing from the details screen goes through updateTask.
    group('finish time (TAS-1108)', () {
      DocumentReference<Map<String, dynamic>> ref() => fakeFirestore
          .collection('organizations')
          .doc('org123')
          .collection('tasks')
          .doc('t');

      Future<Map<String, dynamic>> saveOver(
        Map<String, dynamic> stored,
        TaskEntity sent,
      ) async {
        await ref().set({...tTaskModel.toFirestore(), ...stored});
        await dataSource.updateTask(
          'org123',
          TaskModel.fromEntity(sent.copyWith(uid: 't')),
        );
        return (await ref().get()).data()!;
      }

      final storedAt = Timestamp.fromDate(DateTime(2023, 1, 1, 9));

      test('moving to completed writes the server time, no name', () async {
        final start = DateTime.now().subtract(const Duration(seconds: 5));
        // The phone's own clock (wrong here) is never what is stored.
        final data = await saveOver(
          {'status': 'inProgress'},
          tTaskModel.copyWith(
            status: TaskStatus.completed,
            completedAt: DateTime(2001),
          ),
        );
        expect(data['status'], 'completed');
        final at = (data['completedAt'] as Timestamp).toDate();
        expect(at.isAfter(start), isTrue, reason: '$at');
        expect(data['completedBy'], isNull);
      });

      test('notes saved after the finish keep the stored time', () async {
        final data = await saveOver(
          {
            'status': 'completed',
            'completedAt': storedAt,
            'completedBy': 'someone',
          },
          tTaskModel.copyWith(
            status: TaskStatus.completed,
            completedAt: DateTime(2023, 1, 5),
            notes: 'late note',
          ),
        );
        expect(data['notes'], 'late note');
        expect(data['completedAt'], storedAt);
        expect(data['completedBy'], 'someone');
      });

      test('an old finished task without a time gets none on a note', () async {
        final data = await saveOver({
          'status': 'completed',
          'completedAt': null,
        }, tTaskModel.copyWith(status: TaskStatus.completed, notes: 'n'));
        expect(data['notes'], 'n');
        expect(data['completedAt'], isNull);
      });

      test('a task the sender reopens loses its finish time', () async {
        final data = await saveOver(
          {
            'status': 'completed',
            'completedAt': storedAt,
            'completedBy': 'someone',
          },
          tTaskModel.copyWith(
            completedAt: storedAt.toDate(),
            completedBy: 'someone',
          ),
        );
        expect(data['status'], 'pending');
        expect(data['completedAt'], isNull);
        expect(data['completedBy'], isNull);
      });
    });
  });

  group('deleteTask', () {
    test('should delete task document from firestore', () async {
      // Arrange
      final docRef = fakeFirestore
          .collection('organizations')
          .doc('org123')
          .collection('tasks')
          .doc('task_to_delete');
      await docRef.set(tTaskModel.toFirestore());

      // Act
      await dataSource.deleteTask('org123', 'task_to_delete');

      // Assert
      final doc = await docRef.get();
      expect(doc.exists, isFalse);
    });
  });
}
