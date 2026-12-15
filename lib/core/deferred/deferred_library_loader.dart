// One loader for every deferred library on web (TAS-528).
//
// After a new deploy an old tab can ask for a part file that no longer
// exists; the hosting rewrite answers with index.html, so `loadLibrary()`
// fails. The loader forgets a failed load (the next attempt starts fresh)
// and [DeferredLoadFailurePolicy] reloads the page once per session.
import 'dart:async';

import 'package:flutter/foundation.dart';

/// Memoizes one `loadLibrary()` (plus the library's setup, e.g. its DI
/// registrations). A failed load is dropped, so the next call retries.
class DeferredLibraryLoader {
  DeferredLibraryLoader(this._load);

  final Future<void> Function() _load;
  Future<void>? _pending;
  bool _loaded = false;

  /// True once the library and its setup finished.
  bool get isLoaded => _loaded;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _pending ??= _run();
  }

  Future<void> _run() async {
    try {
      await _load();
      _loaded = true;
    } catch (_) {
      _pending = null;
      rethrow;
    }
  }
}

/// Where the "already reloaded once" mark lives (sessionStorage on web).
abstract interface class ReloadFlagStore {
  bool get hasFlag;

  /// False when the mark could not be written (storage blocked): the
  /// policy then never reloads, so a broken part can never loop.
  bool trySetFlag();

  void clearFlag();
}

/// What the view does after a failed deferred load.
enum DeferredFailureAction {
  /// A page reload was started (first failure this session).
  reload,

  /// Already reloaded once (or cannot reload): show the update message.
  showUpdate,

  /// The browser is offline: not a new deploy; offer a retry, no reload.
  offline,
}

/// Reload once per browser session after a failed deferred load; the
/// second failure shows the update message instead. An offline browser
/// never reloads (the reload would only show the browser's error page).
class DeferredLoadFailurePolicy {
  DeferredLoadFailurePolicy({
    required this.store,
    required this.reload,
    bool Function()? isOnline,
  }) : isOnline = isOnline ?? _alwaysOnline;

  static bool _alwaysOnline() => true;

  final ReloadFlagStore store;
  final VoidCallback reload;
  final bool Function() isOnline;

  DeferredFailureAction onFailure() {
    if (!isOnline()) return DeferredFailureAction.offline;
    if (store.hasFlag) return DeferredFailureAction.showUpdate;
    if (!store.trySetFlag()) return DeferredFailureAction.showUpdate;
    reload();
    return DeferredFailureAction.reload;
  }

  /// A load worked: a later failure (next deploy) may reload once again.
  void onSuccess() => store.clearFlag();
}

/// Session store used by tests and on platforms without sessionStorage.
class MemoryReloadFlagStore implements ReloadFlagStore {
  bool _flag = false;

  @override
  bool get hasFlag => _flag;

  @override
  bool trySetFlag() => _flag = true;

  @override
  void clearFlag() => _flag = false;
}
