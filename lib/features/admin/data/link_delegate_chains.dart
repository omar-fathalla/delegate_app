import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/company_chain_registration.dart';
import 'package:delegate_app/features/admin/domain/entities/chain_selection.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// Chain list of a delegate's company (HR web delegates tab). The old
/// per-delegate «ربط بسلاسل إضافية» request (add_organization) is retired:
/// TAS-254 moved chains to the company, TAS-700 refuses new requests in the
/// rules and removed the submit code.

/// A company chain the delegate can be linked to. [alreadyLinked] is only
/// ever true when [fetchLinkableChains] is called with `includeLinked`.
class LinkableChain {
  const LinkableChain({
    required this.uid,
    required this.name,
    this.alreadyLinked = false,
    this.companyRegistered = true,
  });

  final String uid;
  final String name;
  final bool alreadyLinked;

  /// False when the company is not in this chain yet; approving the request
  /// registers it there.
  final bool companyRegistered;

  ChainOption get option => ChainOption(uid: uid, name: name);
}

/// Every chain [delegate] can be linked to: all organizations except the
/// hidden Fathalla chain (product decision 2026-11-17: any company may
/// request any chain; approval registers the company there). An
/// organization admin still only sees their own chain.
///
/// [LinkableChain.companyRegistered] tells whether the company is already
/// in the chain (shown as a hint). By default chains the delegate is
/// already on are left out (the mobile sheet). With [includeLinked] they
/// are returned with `alreadyLinked`.
Future<List<LinkableChain>> fetchLinkableChains({
  required FirebaseFirestore firestore,
  required Delegate delegate,
  required Delegate supervisor,
  bool includeLinked = false,
}) async {
  final snap = await firestore.collection('organizations').get();

  final currentOrgUID = delegate.organizationUID.trim().toLowerCase();
  final currentOrgName = delegate.organizationName.trim().toLowerCase();
  final allKnownOrgNames = delegate.allOrganizationNames
      .map((n) => n.trim().toLowerCase())
      .toSet();
  final alreadyUids = {currentOrgUID}..removeWhere((id) => id.isEmpty);

  final companyUID =
      (supervisor.companyUID.isNotEmpty
              ? supervisor.companyUID
              : delegate.companyUID)
          .trim();
  final role = supervisor.role;
  final isGlobal = role == UserRole.superAdmin;
  if (companyUID.isEmpty && !isGlobal) return const [];

  final candidates = <(String, String, bool)>[];
  for (final doc in snap.docs) {
    final data = doc.data();
    final uid = doc.id;
    final name = (data['name'] ?? data['title'] ?? doc.id).toString();
    if (isHiddenChain(uid: uid, name: name)) continue;
    final nameKey = name.trim().toLowerCase();
    final linked =
        alreadyUids.contains(uid.trim().toLowerCase()) ||
        nameKey == currentOrgName ||
        allKnownOrgNames.contains(nameKey);
    if (linked && !includeLinked) continue;
    candidates.add((uid, name, linked));
  }

  final registered = await Future.wait(
    candidates.map((c) async {
      if (companyUID.isEmpty) return true;
      try {
        final cDoc = await firestore
            .collection('organizations')
            .doc(c.$1)
            .collection('companies')
            .doc(companyUID)
            .get();
        return cDoc.exists;
      } catch (_) {
        return false;
      }
    }),
  );

  final orgs = <LinkableChain>[
    for (var i = 0; i < candidates.length; i++)
      LinkableChain(
        uid: candidates[i].$1,
        name: candidates[i].$2,
        alreadyLinked: candidates[i].$3,
        companyRegistered: registered[i],
      ),
  ];
  if (role == UserRole.organizationAdmin) {
    final ownOrg = supervisor.organizationUID.trim();
    orgs.removeWhere((o) => o.uid.trim() != ownOrg);
  }
  return orgs;
}
