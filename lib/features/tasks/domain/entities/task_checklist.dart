import 'package:equatable/equatable.dart';

/// TAS-1105: most steps a sender may put on one task. The rules allow the
/// same number (`checklistIds.size() <= 20`).
const int kMaxTaskChecklistItems = 20;

/// One ordered step of a field task.
///
/// The sender owns [id] and [title] (`checklist` on the task document). The
/// assigned delegate owns the completion, stored apart in the map
/// `checklistDone.{id}` = `{at, by}`, so the rules can check one key per write
/// instead of every item of a list.
class TaskChecklistItem extends Equatable {
  const TaskChecklistItem({
    required this.id,
    required this.title,
    this.completedAt,
    this.completedBy,
  });

  final String id;
  final String title;
  final DateTime? completedAt;
  final String? completedBy;

  bool get isCompleted => completedAt != null;

  TaskChecklistItem copyWith({
    String? title,
    DateTime? completedAt,
    String? completedBy,
    bool clearCompletion = false,
  }) {
    return TaskChecklistItem(
      id: id,
      title: title ?? this.title,
      completedAt: clearCompletion ? null : (completedAt ?? this.completedAt),
      completedBy: clearCompletion ? null : (completedBy ?? this.completedBy),
    );
  }

  @override
  List<Object?> get props => [id, title, completedAt, completedBy];
}

/// Completed / total of [items].
({int done, int total}) checklistProgress(List<TaskChecklistItem> items) =>
    (done: items.where((i) => i.isCompleted).length, total: items.length);

/// Whether «تم» may be pressed: always when the sender did not require every
/// step, otherwise only once each step is checked. The rules enforce the same.
bool checklistAllowsCompletion({
  required List<TaskChecklistItem> items,
  required bool requireAll,
}) {
  if (!requireAll || items.isEmpty) return true;
  return items.every((i) => i.isCompleted);
}

/// Steps the sender typed, trimmed, blanks dropped, capped at
/// [kMaxTaskChecklistItems]. Ids are kept for existing steps.
List<TaskChecklistItem> normalizeChecklist(List<TaskChecklistItem> items) {
  final out = <TaskChecklistItem>[];
  for (final item in items) {
    final title = item.title.trim();
    if (title.isEmpty) continue;
    out.add(item.copyWith(title: title));
    if (out.length == kMaxTaskChecklistItems) break;
  }
  return out;
}

/// A short id for a new step: letters and digits only, so it is safe as a
/// Firestore map key and in a field path (`checklistDone.<id>`).
String newChecklistItemId(Set<String> taken) {
  const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  var seed = DateTime.now().microsecondsSinceEpoch;
  while (true) {
    final b = StringBuffer('s');
    var n = seed;
    for (var i = 0; i < 8; i++) {
      b.write(alphabet[n % alphabet.length]);
      n ~/= alphabet.length;
    }
    final id = b.toString();
    if (!taken.contains(id)) return id;
    seed += 7919;
  }
}
