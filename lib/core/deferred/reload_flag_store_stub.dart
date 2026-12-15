import 'deferred_library_loader.dart';

/// No page to reload outside the browser: the mark can never be written,
/// so a failed load shows the message instead of waiting on a reload.
ReloadFlagStore createSessionReloadFlagStore() => _NoReloadStore();

/// Outside the browser there is no `navigator.onLine`.
bool browserIsOnline() => true;

class _NoReloadStore implements ReloadFlagStore {
  @override
  bool get hasFlag => false;

  @override
  bool trySetFlag() => false;

  @override
  void clearFlag() {}
}
