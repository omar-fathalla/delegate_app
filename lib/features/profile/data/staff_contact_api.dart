// TAS-49: a staff member's phone and email in users/{uid} are set by the
// updateOwnStaffContact callable, not by the client (the rules refuse it).
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

class StaffContactApi {
  StaffContactApi({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFunctions _functions;

  /// Sets users/{uid}.phoneNumber after the server checks the number is not
  /// used by another account. Returns the stored (normalized) number.
  Future<String> updatePhone(String phone) async {
    final res = await _functions
        .httpsCallable('updateOwnStaffContact')
        .call<Map<String, dynamic>>({'field': 'phone', 'value': phone});
    return (res.data['phoneNumber'] ?? phone).toString();
  }

  /// Copies the confirmed Firebase Auth email into users/{uid}.email.
  Future<void> syncEmail() async {
    await _functions.httpsCallable('updateOwnStaffContact').call<Map<String, dynamic>>({'field': 'email'});
  }
}

/// True when the confirmed Auth email differs from the users doc (the user
/// confirmed a new address through verifyBeforeUpdateEmail).
bool staffEmailNeedsSync(String? authEmail, Object? storedEmail) {
  final auth = (authEmail ?? '').trim().toLowerCase();
  if (auth.isEmpty) return false;
  final stored = (storedEmail ?? '').toString().trim().toLowerCase();
  return auth != stored;
}

/// Message for an updateOwnStaffContact failure (texts in the ARB files).
String staffContactErrorMessage(Object error, AppLocalizations l10n) {
  if (error is FirebaseFunctionsException) {
    final details = error.details;
    final reason = details is Map ? details['reason']?.toString() : null;
    switch (reason) {
      case 'phone_taken':
        return l10n.staffContactPhoneTaken;
      case 'bad_phone':
        return l10n.staffContactBadPhone;
      case 'not_staff':
      case 'delegate_token':
        return l10n.staffContactStaffOnly;
      case 'rate_limited': // TAS-504: 5 number attempts per hour
        return l10n.staffContactRateLimited;
    }
    if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
      return l10n.staffContactNoConnection;
    }
  }
  return l10n.staffContactUpdateFailed;
}
