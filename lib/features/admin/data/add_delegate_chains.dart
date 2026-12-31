import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/admin/data/company_chains.dart';

/// TAS-1189: where a company can add a delegate. «فتح الله ماركت» is the base
/// chain; «الشركات العامة» is every other chain the company has joined.
class AddDelegateChains {
  const AddDelegateChains({
    required this.base,
    required this.inBase,
    required this.general,
  });

  /// [joined]: the chains the company has a record in.
  factory AddDelegateChains.from({
    required BaseChain base,
    required Iterable<CompanyChainOption> joined,
  }) {
    final others = joined.where((c) => c.uid != base.uid).toList()
      ..sort(compareChainNames);
    return AddDelegateChains(
      base: base,
      inBase: joined.any((c) => c.uid == base.uid),
      general: others,
    );
  }

  final BaseChain base;
  final bool inBase;

  /// The company's chains except the base one, by name.
  final List<CompanyChainOption> general;

  bool get hasGeneral => general.isNotEmpty;

  /// The one chain a «الشركات العامة» request is sent on: the staff member's
  /// own chain when it is one of [general] (chain-scoped screens then show the
  /// delegate at once), else the first by name. After approval the auto-link
  /// adds the rest, so one request never writes a doc per chain.
  CompanyChainOption? registrationChain(String staffOrganizationUID) {
    final own = staffOrganizationUID.trim();
    for (final c in general) {
      if (c.uid == own) return c;
    }
    return general.isEmpty ? null : general.first;
  }
}

/// Reads the base chain and the company's chains. Any failed read throws: a
/// chain that could not be read must not show as «not registered».
Future<AddDelegateChains> loadAddDelegateChains({
  required FirebaseFirestore firestore,
  required String companyUID,
}) async {
  final co = companyUID.trim();
  if (co.isEmpty) throw StateError('companyUID is empty');
  final (base, orgs) = await (
    loadBaseChain(firestore),
    firestore.collection('organizations').get(),
  ).wait;
  if (base == null) throw StateError('no base chain in config/subscriptions');
  final joined = await Future.wait(
    orgs.docs.map(
      (d) async =>
          (await d.reference.collection('companies').doc(co).get()).exists,
    ),
  );
  return AddDelegateChains.from(
    base: base,
    joined: [
      for (final (i, d) in orgs.docs.indexed)
        if (joined[i])
          CompanyChainOption(
            uid: d.id,
            name: (d.data()['name'] ?? d.data()['title'] ?? d.id)
                .toString()
                .trim(),
            joined: true,
          ),
    ],
  );
}
