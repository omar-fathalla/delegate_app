// TAS-1024: after a phone change the app must show the new number
// everywhere it reads the signed-in delegate from: the running session
// (CurrentSession / AuthBloc), the saved copy, and the saved copies of the
// other chains (a chain switch without a new sign-in reads those).
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';

/// [delegate] with [newPhone] as its number.
DelegateModel delegateWithPhone(DelegateModel delegate, String newPhone) {
  final json = delegate.toLocalJson();
  json['phoneNumber'] = newPhone;
  if (json['phone'] is String && (json['phone'] as String).trim().isNotEmpty) {
    json['phone'] = newPhone;
  }
  return DelegateModel.fromJson(json, delegate.uid);
}

/// The same person: same id, or the same national ID (the chain list on the
/// profile screen groups copies the same way).
bool _samePerson(DelegateModel a, DelegateModel b) =>
    a.uid == b.uid ||
    (a.nationalityID.trim().isNotEmpty &&
        a.nationalityID.trim() == b.nationalityID.trim());

/// Writes [newPhone] into the session, the saved copy and the saved chain
/// copies of the same person. Returns the updated [current] for the AuthBloc.
Future<DelegateModel> applyChangedPhone(
  AuthLocalDataSource local,
  DelegateModel current,
  String newPhone,
) async {
  final updated = delegateWithPhone(current, newPhone);
  await local.refreshCachedDelegateData(updated);
  final copies = local.getCachedAllDelegatesData();
  if (copies.isNotEmpty) {
    await local.cacheAllDelegatesData([
      for (final copy in copies)
        _samePerson(copy, current) ? delegateWithPhone(copy, newPhone) : copy,
    ]);
  }
  return updated;
}
