import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'deferred_library_loader.dart';

ReloadFlagStore createSessionReloadFlagStore() => _SessionStorageFlagStore();

/// `navigator.onLine`; true when unknown.
bool browserIsOnline() {
  try {
    final navigator = globalContext.getProperty<JSObject?>('navigator'.toJS);
    return navigator?.getProperty<JSBoolean?>('onLine'.toJS)?.toDart ?? true;
  } catch (_) {
    return true;
  }
}

/// The mark survives the reload (same tab) and ends with the tab.
class _SessionStorageFlagStore implements ReloadFlagStore {
  static const _key = 'tashil.deferredLoadReloaded';

  JSObject? get _storage {
    try {
      return globalContext.getProperty<JSObject?>('sessionStorage'.toJS);
    } catch (_) {
      return null;
    }
  }

  @override
  bool get hasFlag {
    try {
      final value = _storage?.callMethod<JSString?>('getItem'.toJS, _key.toJS);
      return value != null;
    } catch (_) {
      // Unreadable storage: act as if we already reloaded (never loop).
      return true;
    }
  }

  @override
  bool trySetFlag() {
    final storage = _storage;
    if (storage == null) return false;
    try {
      storage.callMethod<JSAny?>(
        'setItem'.toJS,
        _key.toJS,
        DateTime.now().millisecondsSinceEpoch.toString().toJS,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void clearFlag() {
    try {
      _storage?.callMethod<JSAny?>('removeItem'.toJS, _key.toJS);
    } catch (_) {}
  }
}
