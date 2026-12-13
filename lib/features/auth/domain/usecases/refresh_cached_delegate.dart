import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-831: a chain switch, its undo, or fresh chain/company names on the
/// home screen. Unlike [CacheDelegate] it never creates the saved copy, so a
/// user who did not choose «تذكرني» is not remembered. It needs a running
/// session (not after logout); the chain the user picked is taken as is.
class RefreshCachedDelegate {
  RefreshCachedDelegate(this.local);

  final AuthLocalDataSource local;

  Future<void> call(Delegate delegate) async {
    if (delegate is! DelegateModel) {
      // No saved copy for a plain entity, but the session still follows.
      if (CurrentSession.delegate != null) CurrentSession.set(delegate);
      return;
    }
    try {
      await local.refreshCachedDelegateData(delegate, samePersonOnly: false);
    } catch (_) {
      // Cache only: the in-memory session already moved.
    }
  }
}
