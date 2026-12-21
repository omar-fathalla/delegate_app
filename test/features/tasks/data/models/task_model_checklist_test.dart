import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-1105: checklist fields on the task document.
void main() {
  final created = Timestamp.fromDate(DateTime(2026, 12, 21));
  Map<String, dynamic> base() => {
    'title': 't',
    'description': 'd',
    'priority': 'low',
    'status': 'pending',
    'assignedTo': 'del-1',
    'assignedToName': 'Del',
    'companyId': 'c1',
    'createdBy': 'sup',
    'createdByName': 'Sup',
    'dueDate': created,
    'createdAt': created,
  };

  Future<TaskModel> read(Map<String, dynamic> data) async {
    final db = FakeFirebaseFirestore();
    final ref = db.collection('tasks').doc('t1');
    await ref.set(data);
    return TaskModel.fromFirestore(await ref.get());
  }

  test('an old task without steps reads as no steps and writes none', () async {
    final m = await read(base());
    expect(m.checklist, isEmpty);
    expect(m.requireAllChecklistItems, isFalse);
    expect(m.checklistAllowsDone, isTrue);
    final out = m.toFirestore();
    expect(out.containsKey('checklist'), isFalse);
    expect(out.containsKey('checklistIds'), isFalse);
    expect(out.containsKey('requireAllChecklistItems'), isFalse);
    expect(out.containsKey('checklistDone'), isFalse);
  });

  test('null and malformed checklist fields never throw', () async {
    final m = await read({...base(), 'checklist': null, 'checklistDone': 'x'});
    expect(m.checklist, isEmpty);
    final m2 = await read({
      ...base(),
      'checklist': [
        {'id': 'sa', 'title': 'A'},
        'junk',
        {'id': '', 'title': 'no id'},
        {'id': 'sa', 'title': 'duplicate'},
        {'id': 'sb'},
      ],
      'checklistDone': {
        'sa': {'at': 'not a time', 'by': 5},
      },
    });
    expect(m2.checklist.map((i) => i.id), ['sa']);
    expect(m2.checklist.single.isCompleted, isFalse);
  });

  test(
    'steps and ticks round-trip; ticks are never in a whole-doc save',
    () async {
      final at = DateTime(2026, 12, 21, 10, 12);
      final m = await read({
        ...base(),
        'checklist': [
          {'id': 'sa', 'title': 'A'},
          {'id': 'sb', 'title': 'B'},
        ],
        'checklistIds': ['sa', 'sb'],
        'requireAllChecklistItems': true,
        'checklistDone': {
          'sa': {'at': Timestamp.fromDate(at), 'by': 'del-1'},
        },
      });
      expect(m.checklist.length, 2);
      expect(m.checklist.first.completedAt, at);
      expect(m.checklist.first.completedBy, 'del-1');
      expect(m.checklist.last.isCompleted, isFalse);
      expect(m.requireAllChecklistItems, isTrue);
      expect(m.checklistAllowsDone, isFalse);

      final out = m.toFirestore();
      expect(out['checklist'], [
        {'id': 'sa', 'title': 'A'},
        {'id': 'sb', 'title': 'B'},
      ]);
      expect(out['checklistIds'], ['sa', 'sb']);
      expect(out['requireAllChecklistItems'], isTrue);
      expect(out.containsKey('checklistDone'), isFalse);
      expect(out.containsKey('checklistLastItem'), isFalse);
    },
  );

  test('a tick update touches one key and names it', () {
    const at = 'NOW';
    const del = 'DEL';
    expect(
      TaskModel.checklistDoneUpdate(
        itemId: 'sa',
        done: true,
        by: 'del-1',
        at: at,
        deleteSentinel: del,
      ),
      {
        'checklistDone.sa': {'at': at, 'by': 'del-1'},
        'checklistLastItem': 'sa',
      },
    );
    expect(
      TaskModel.checklistDoneUpdate(
        itemId: 'sa',
        done: false,
        by: 'del-1',
        at: at,
        deleteSentinel: del,
      ),
      {'checklistDone.sa': del, 'checklistLastItem': 'sa'},
    );
  });

  group('rules of «تم» and the 20-step cap', () {
    const a = TaskChecklistItem(id: 'sa', title: 'A');
    final aDone = a.copyWith(completedAt: DateTime(2026), completedBy: 'd');

    test('required: only when every step is done', () {
      expect(
        checklistAllowsCompletion(items: [a, aDone], requireAll: true),
        isFalse,
      );
      expect(
        checklistAllowsCompletion(items: [aDone], requireAll: true),
        isTrue,
      );
    });
    test('not required, or no steps: always', () {
      expect(checklistAllowsCompletion(items: [a], requireAll: false), isTrue);
      expect(
        checklistAllowsCompletion(items: const [], requireAll: true),
        isTrue,
      );
    });
    test('normalize trims, drops blanks and caps at 20', () {
      final items = [
        const TaskChecklistItem(id: 'x', title: '  '),
        for (var i = 0; i < 25; i++)
          TaskChecklistItem(id: 's$i', title: ' $i '),
      ];
      final out = normalizeChecklist(items);
      expect(out.length, kMaxTaskChecklistItems);
      expect(out.first.title, '0');
      expect(out.first.id, 's0');
    });
    test('new ids are field-path safe and unique', () {
      final taken = <String>{};
      for (var i = 0; i < 50; i++) {
        final id = newChecklistItemId(taken);
        expect(RegExp(r'^[a-z0-9]+$').hasMatch(id), isTrue);
        expect(taken.add(id), isTrue);
      }
    });
    test('progress counts done steps', () {
      final p = checklistProgress([a, aDone, aDone]);
      expect((p.done, p.total), (2, 3));
    });
  });

  test('the entity keeps the steps through copyWith', () {
    final t = TaskEntity(
      uid: 't',
      title: 't',
      description: '',
      priority: TaskPriority.low,
      status: TaskStatus.pending,
      assignedTo: 'd',
      assignedToName: 'D',
      companyId: 'c',
      createdBy: 's',
      createdByName: 'S',
      dueDate: DateTime(2026),
      createdAt: DateTime(2026),
      checklist: const [TaskChecklistItem(id: 'sa', title: 'A')],
      requireAllChecklistItems: true,
    );
    final c = t.copyWith(status: TaskStatus.inProgress);
    expect(c.checklist, t.checklist);
    expect(c.requireAllChecklistItems, isTrue);
  });
}
