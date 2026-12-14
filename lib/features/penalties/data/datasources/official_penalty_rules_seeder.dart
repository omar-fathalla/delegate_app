import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';

/// TAS-880: adds the official schedule items that are missing from
/// `penalty_rules`, and never touches an item that is already there.
///
/// Before this, both seeders wrote every `standard_N` again with a plain
/// `set`, so a sync undid the super admin's edits (fine, title, category,
/// confidentiality) and reset `createdAt`.
///
/// Runs in one transaction: it reads every `standard_N` from the server first,
/// then creates only the missing ones. Two super admins (or the auto-seed and
/// the sync button) running at the same time cannot overwrite each other, and
/// with no network the transaction fails instead of pretending to succeed.
///
/// Returns how many items were added. Errors are thrown, never swallowed.
Future<int> seedMissingOfficialPenaltyRules(
  FirebaseFirestore firestore, {
  required String createdBy,
}) {
  final rulesRef = firestore.collection('penalty_rules');
  return firestore.runTransaction<int>((tx) async {
    final missing = <StandardViolation>[];
    for (final v in officialViolationsSchedule) {
      final snap = await tx.get(rulesRef.doc('standard_${v.id}'));
      if (!snap.exists) missing.add(v);
    }
    final now = DateTime.now();
    for (final v in missing) {
      final docRef = rulesRef.doc('standard_${v.id}');
      final model = PenaltyRuleModel(
        id: docRef.id,
        title: v.title,
        defaultFine: v.defaultFine,
        repeatedFine: v.repeatedFine,
        isConfidential: false,
        category: v.category,
        createdAt: now,
        updatedAt: now,
        createdBy: createdBy,
      );
      tx.set(docRef, model.toJson());
    }
    return missing.length;
  });
}

/// TAS-880: whether the settings page may seed an empty `penalty_rules` by
/// itself. Only once per page life, and never on a cache snapshot (an empty
/// cache does not mean the server is empty).
bool shouldAutoSeedPenaltyRules({
  required bool snapshotIsEmpty,
  required bool snapshotIsFromCache,
  required bool alreadyAttempted,
}) => snapshotIsEmpty && !snapshotIsFromCache && !alreadyAttempted;
