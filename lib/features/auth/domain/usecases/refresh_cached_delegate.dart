import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-831: an update of the signed-in user outside login (chain switch, its
/// undo, fresh chain/company names). Unlike [CacheDelegate] it never creates
/// the saved copy, so a user who did not choose «تذكرني» is not remembered.
class RefreshCachedDelegate {
  RefreshCachedDelegate(this.local);

  final AuthLocalDataSource local;

  Future<void> call(Delegate delegate) async {
    if (delegate is! DelegateModel) return;
    try {
      await local.refreshCachedDelegateData(delegate);
    } catch (_) {
      // Cache only: the in-memory session already moved.
    }
  }
}
