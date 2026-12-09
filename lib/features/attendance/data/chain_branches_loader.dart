import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/models/branch_model.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/domain/attendance_branch_chain_guard.dart';
import 'package:delegate_app/features/attendance/domain/geofence_helpers.dart';
import 'package:flutter/foundation.dart';

/// Loads the branches of one chain from both places they are stored
/// (`organizations/{org}/branches` and the root `branches` collection),
/// merged the same way everywhere (TAS-416): the attendance screen and the
/// home «chains and branches» sheet.
///
/// A failing read of one place does not hide the other. [failed] is true
/// only when both reads failed, so the caller can tell «no branches» from
/// «could not load».
class ChainBranchesLoader {
  ChainBranchesLoader([FirebaseFirestore? db]) : _db = db;

  final FirebaseFirestore? _db;

  FirebaseFirestore get _firestore => _db ?? FirebaseFirestore.instance;

  Future<ChainBranches> load(String orgId) async {
    final nested = <Branch>[];
    final root = <Branch>[];
    var failures = 0;

    try {
      final snap = await _firestore
          .collection('organizations')
          .doc(orgId)
          .collection('branches')
          .get();
      for (final doc in snap.docs) {
        // The path is the chain: a stale organizationUID in the doc must
        // not attribute the branch to another chain (TAS-333).
        nested.add(
          BranchModel.fromMap({
            ...doc.data(),
            'organizationUID': orgId,
          }, id: doc.id),
        );
      }
    } catch (e, st) {
      failures++;
      debugPrint('ChainBranchesLoader: nested branches failed: $e\n$st');
    }

    // Always also read the root branches: a stub nested doc (name only, no
    // coordinates) must not hide the geo-enabled root branch.
    try {
      final snap = await _firestore
          .collection('branches')
          .where('organizationUID', isEqualTo: orgId)
          .get();
      for (final doc in snap.docs) {
        root.add(BranchModel.fromMap(doc.data(), id: doc.id));
      }
    } catch (e, st) {
      failures++;
      debugPrint('ChainBranchesLoader: root branches failed: $e\n$st');
    }

    return ChainBranches(
      keepMemberChainBranches(mergeOrgBranches(nested, root), {orgId}),
      failed: failures == 2,
      partial: failures == 1,
    );
  }
}

class ChainBranches {
  const ChainBranches(
    this.branches, {
    this.failed = false,
    this.partial = false,
  });

  final List<Branch> branches;

  /// Both reads failed: «could not load», not «no branches».
  final bool failed;

  /// Exactly one of the two reads failed, so [branches] may miss some of
  /// the chain's branches (TAS-758: do not use it to drop ids).
  final bool partial;
}
