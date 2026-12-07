import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/constants/cloud_functions.dart';

/// TAS-727: asks the server whether a company is only in free chains (e.g.
/// the base chain). Its new delegates are then free and need no payment.
///
/// The answer only picks what the form shows: the server re-checks every
/// free_chain request (verifyFreeChainRequest) and rejects it if the company
/// is in a paid chain. On any error the answer is false (the paid path).
class CompanySubscriptionTerms {
  CompanySubscriptionTerms({FirebaseFunctions? functions})
    : _functionsOverride = functions;

  final FirebaseFunctions? _functionsOverride;

  FirebaseFunctions get _functions =>
      _functionsOverride ??
      FirebaseFunctions.instanceFor(region: 'us-central1');

  Future<bool> freeChainOnly(String companyUID) async {
    final id = companyUID.trim();
    if (id.isEmpty) return false;
    try {
      final result = await _functions
          .httpsCallable(CloudCallableNames.getCompanySubscriptionTerms)
          .call<dynamic>({'companyUID': id});
      final raw = result.data;
      return raw is Map && raw['freeChainOnly'] == true;
    } catch (e) {
      debugPrint('getCompanySubscriptionTerms failed: $e');
      return false;
    }
  }
}
