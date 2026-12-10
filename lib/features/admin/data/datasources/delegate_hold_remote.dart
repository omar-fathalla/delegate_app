import 'package:cloud_functions/cloud_functions.dart';

/// A rejected `setDelegateHold` call. [reason] is a stable code: the server's
/// `details.reason`, else the SDK error code, else [delegateHoldUnknownReason].
/// The screen turns it into the person's language (TAS-826); there is no
/// display text here.
class DelegateHoldException implements Exception {
  DelegateHoldException(this.reason);
  final String reason;

  @override
  String toString() => 'DelegateHoldException($reason)';
}

/// Reason used when the failure carries no code at all.
const String delegateHoldUnknownReason = 'unknown';

/// The stable reason code of a callable failure. Never the SDK's own message,
/// which is free text (e.g. a network error), not a code.
String delegateHoldReasonOf(FirebaseFunctionsException e) {
  final details = e.details;
  if (details is Map) {
    final reason = details['reason']?.toString().trim() ?? '';
    if (reason.isNotEmpty) return reason;
  }
  final code = e.code.trim();
  return code.isEmpty ? delegateHoldUnknownReason : code;
}

/// Client for the named callable `setDelegateHold` (us-central1).
class DelegateHoldRemote {
  DelegateHoldRemote({FirebaseFunctions? functions})
    : _functions =
          functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFunctions _functions;

  Future<Map<String, dynamic>> setDelegateHold({
    required String uid,
    required String organizationUID,
    required String companyUID,
    required String op,
    String hold = 'admin_suspend',
    String? note,
  }) async {
    try {
      final result = await _functions.httpsCallable('setDelegateHold').call({
        'uid': uid,
        'orgId': organizationUID,
        'companyId': companyUID,
        'hold': hold,
        'op': op,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      });
      final raw = result.data;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return const {};
    } on FirebaseFunctionsException catch (e) {
      throw DelegateHoldException(delegateHoldReasonOf(e));
    } catch (_) {
      throw DelegateHoldException(delegateHoldUnknownReason);
    }
  }
}
