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

/// Reload once per browser session after a failed deferred load; the
/// second failure shows the update message instead.
class DeferredLoadFailurePolicy {
  DeferredLoadFailurePolicy({required this.store, required this.reload});

  final ReloadFlagStore store;
  final VoidCallback reload;

  /// True when a page reload was started; false means show the message.
  bool onFailure() {
    if (store.hasFlag) return false;
    if (!store.trySetFlag()) return false;
    reload();
    return true;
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
