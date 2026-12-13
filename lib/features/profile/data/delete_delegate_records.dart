import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/data/delegate_chain_copies.dart';

/// The Firestore part of deleting a delegate from the profile screen
/// (`_confirmAndDeleteDelegate`), moved out of the widget so it can be tested.
///
/// TAS-860: it never reads or deletes `delegate_requests`. Deleting the last
/// copy fires `onDelegateLinkDeleted`, which closes the delegate's requests
/// (cancel or mark, never delete), so paid requests keep their refund record.
/// The app used to hard-delete every request it found by uid, national ID or
/// phone, paid and approved ones included, often before the trigger ran.
///
/// Same steps and error handling as before: the chain copies (an error here
/// is thrown), then, each best effort, other copies found by `uid`, the
/// request's notifications, and `users/{uid}` when its role is a delegate.
Future<void> deleteDelegateRecords(
  FirebaseFirestore firestore, {
  required String uid,
  required String companyUID,
}) async {
  // 1. Delete from organizations subcollection
  if (companyUID.isNotEmpty) {
    // TAS-536: every chain copy read in parallel, same docs as before.
    final copies = await findDelegateChainCopies(
      firestore,
      companyUID: companyUID,
      uid: uid,
    );
    // TAS-860: deleted one after the other, not in parallel. Each delete
    // fires onDelegateLinkDeleted, which closes the requests only when it
    // sees no copy left; two parallel deletes could each still see the
    // other copy, and then no trigger would close them (the app no longer
    // deletes the requests itself).
    for (final c in copies) {
      await c.reference.delete();
    }
  }

  // 2. CollectionGroup query deletion to ensure no orphan doc exists
  try {
    final groupQuery = await firestore
        .collectionGroup('delegates')
        .where('uid', isEqualTo: uid)
        .get();
    for (final doc in groupQuery.docs) {
      await doc.reference.delete();
    }
  } catch (_) {}

  // 3. delegate_requests: left to onDelegateLinkDeleted (TAS-860).

  // 4. Delete associated notifications
  try {
    final notifs = await firestore
        .collection('notifications')
        .where('requestId', isEqualTo: uid)
        .get();
    for (final n in notifs.docs) {
      await n.reference.delete();
    }
  } catch (_) {}

  // 5. Delete from users collection if role is delegate/promoter
  try {
    final userDoc = firestore.collection('users').doc(uid);
    final uSnap = await userDoc.get();
    if (uSnap.exists) {
      final role = uSnap.data()?['role']?.toString().toLowerCase();
      if (role == 'delegate' || role == 'promoter' || role == null) {
        await userDoc.delete();
      }
    }
  } catch (_) {}
}
