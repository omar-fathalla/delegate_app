import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/data/delegate_chain_copies.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter/foundation.dart';

/// TAS-667: the steps of deleting a delegate from the profile screen
/// (`_confirmAndDeleteDelegate`).
///
/// TAS-860: there is no `delegate_requests` step. Deleting the last copy
/// fires `onDelegateLinkDeleted`, which closes the delegate's requests
/// (cancel or mark, never delete), so paid requests keep their refund record.
enum DelegateDeleteStep {
  /// 1. `organizations/{o}/companies/{companyUID}/delegates/{uid}`.
  chainCopies,

  /// 2. other copies found by `collectionGroup('delegates')` and `uid`.
  groupCopies,

  /// 4. `notifications` whose `requestId` is the delegate.
  notifications,

  /// 5. `users/{uid}` when its role is a delegate / promoter.
  usersDoc,

  /// 6. Storage `delegate_documents/{uid}`.
  storage,
}

/// TAS-667: which steps each role runs, the same table as the rules test
/// `test/rules/tas667-profile-delete-steps.test.js`. A step the rules deny
/// for a role is never tried, so it never shows as a partial delete.
/// Review this table whenever the rules for these paths change (TAS-666).
///
/// | step          | super admin | chain admin                         |
/// |---------------|-------------|-------------------------------------|
/// | chainCopies   | every chain | own chain only (other chains stay)  |
/// | groupCopies   | by `uid`    | by `uid` + own `organizationUID`    |
/// | notifications | yes         | no (`notifications` delete: super)  |
/// | usersDoc      | yes         | no (`usersDeleteOk`: super)         |
/// | storage       | yes         | no (delete needs a `companyUID`)    |
const Map<UserRole, Set<DelegateDeleteStep>> delegateDeleteStepsByRole = {
  UserRole.superAdmin: {
    DelegateDeleteStep.chainCopies,
    DelegateDeleteStep.groupCopies,
    DelegateDeleteStep.notifications,
    DelegateDeleteStep.usersDoc,
    DelegateDeleteStep.storage,
  },
  UserRole.organizationAdmin: {
    DelegateDeleteStep.chainCopies,
    DelegateDeleteStep.groupCopies,
  },
};

/// Who deletes: the role picks the steps, and a chain admin is scoped to
/// [organizationUID].
class DelegateDeleteCaller {
  const DelegateDeleteCaller({required this.role, this.organizationUID = ''});

  final UserRole role;
  final String organizationUID;

  bool get isChainAdmin => role == UserRole.organizationAdmin;

  Set<DelegateDeleteStep> get steps =>
      delegateDeleteStepsByRole[role] ?? const <DelegateDeleteStep>{};
}

/// A step that could not run: it is reported, the delete is still done.
class DelegateDeleteStepError {
  const DelegateDeleteStepError(this.step, this.error, this.stack);
  final DelegateDeleteStep step;
  final Object error;
  final StackTrace stack;
}

/// The result when the delegate was deleted. [failed] is empty on a full
/// delete; otherwise some data was left (a partial delete).
class DelegateDeleteResult {
  const DelegateDeleteResult(this.failed);
  final List<DelegateDeleteStepError> failed;
  bool get isPartial => failed.isNotEmpty;
}

/// TAS-667: the delete is not done at all (step 1 failed, or nothing could
/// be deleted). The caller shows an error and keeps the screen open.
class DelegateDeleteFailed implements Exception {
  const DelegateDeleteFailed(this.message);
  final String message;
  @override
  String toString() => 'DelegateDeleteFailed: $message';
}

/// How long a delete waits for the server before it counts as queued
/// offline (same idea as TAS-661 `awaitAcceptedWrite`), so the loading
/// dialog never hangs when the connection drops in the middle.
const Duration kDelegateDeleteWriteGrace = Duration(seconds: 10);

Future<void> _acceptedDelete(
  DocumentReference<Map<String, dynamic>> ref,
  Duration grace,
) async {
  final write = ref.delete();
  try {
    await write.timeout(grace);
  } on TimeoutException {
    unawaited(
      write.catchError((Object e) {
        debugPrint('TAS-667 delete ${ref.path}: queued delete refused ($e)');
      }),
    );
  }
}

/// The delete of a delegate from the profile screen, moved out of the widget
/// so it can be tested.
///
/// * Step 1 (chain copies) is the delete itself: an error there throws and
///   nothing else runs. A chain admin reads and deletes the copies in his
///   own chain only; copies in other chains are not his and stay.
/// * Every later step the role is allowed is tried; its error is collected
///   in [DelegateDeleteResult.failed], since the delegate is already gone
///   from the chains (step 2 included: a retry would find no copy).
/// * When there is no step 1 (empty `companyUID`), step 2 is the delete:
///   its error throws.
/// * [deleteStorage] runs step 6 (Storage); null skips it.
Future<DelegateDeleteResult> deleteDelegateRecords(
  FirebaseFirestore firestore, {
  required String uid,
  required String companyUID,
  required DelegateDeleteCaller caller,
  Future<void> Function()? deleteStorage,
  Duration writeGrace = kDelegateDeleteWriteGrace,
}) async {
  final steps = caller.steps;
  final org = caller.organizationUID.trim();
  if (steps.isEmpty || uid.trim().isEmpty) {
    throw DelegateDeleteFailed('role ${caller.role.name} cannot delete');
  }
  if (caller.isChainAdmin && org.isEmpty) {
    throw const DelegateDeleteFailed('chain admin without organizationUID');
  }
  final failed = <DelegateDeleteStepError>[];
  final hasChainStep =
      companyUID.isNotEmpty && steps.contains(DelegateDeleteStep.chainCopies);

  // 1. Chain copies. Errors are thrown.
  if (hasChainStep) {
    final copies = await findDelegateChainCopies(
      firestore,
      companyUID: companyUID,
      uid: uid,
      organizationUIDs: caller.isChainAdmin ? [org] : null,
    );
    // TAS-860: one after the other, not in parallel. Each delete fires
    // onDelegateLinkDeleted, which closes the requests only when it sees no
    // copy left; two parallel deletes could each still see the other copy.
    for (final c in copies) {
      await _acceptedDelete(c.reference, writeGrace);
    }
  }

  Future<void> run(
    DelegateDeleteStep step,
    Future<void> Function() body,
  ) async {
    if (!steps.contains(step)) return;
    try {
      await body();
    } catch (e, st) {
      failed.add(DelegateDeleteStepError(step, e, st));
    }
  }

  // 2. Other copies by uid. A chain admin only lists his chain's copies:
  // the rules are not filters, so the unscoped query is denied for him.
  Future<void> groupCopies() async {
    Query<Map<String, dynamic>> q = firestore
        .collectionGroup('delegates')
        .where('uid', isEqualTo: uid);
    if (caller.isChainAdmin) {
      q = q.where('organizationUID', isEqualTo: org);
    }
    final group = await q.get();
    for (final doc in group.docs) {
      await _acceptedDelete(doc.reference, writeGrace);
    }
  }

  if (hasChainStep) {
    await run(DelegateDeleteStep.groupCopies, groupCopies);
  } else if (steps.contains(DelegateDeleteStep.groupCopies)) {
    // No chain copy to delete: this step is the delete.
    await groupCopies();
  } else {
    throw const DelegateDeleteFailed('nothing to delete');
  }

  // 3. delegate_requests: left to onDelegateLinkDeleted (TAS-860).

  // 4. Notifications of the delegate's request.
  await run(DelegateDeleteStep.notifications, () async {
    final notifs = await firestore
        .collection('notifications')
        .where('requestId', isEqualTo: uid)
        .get();
    for (final n in notifs.docs) {
      await _acceptedDelete(n.reference, writeGrace);
    }
  });

  // 5. users/{uid} when its role is a delegate / promoter.
  await run(DelegateDeleteStep.usersDoc, () async {
    final userDoc = firestore.collection('users').doc(uid);
    final uSnap = await userDoc.get();
    if (!uSnap.exists) return;
    final role = uSnap.data()?['role']?.toString().toLowerCase();
    if (role == 'delegate' || role == 'promoter' || role == null) {
      await _acceptedDelete(userDoc, writeGrace);
    }
  });

  // 6. Storage.
  if (deleteStorage != null) {
    await run(DelegateDeleteStep.storage, deleteStorage);
  }

  return DelegateDeleteResult(failed);
}
