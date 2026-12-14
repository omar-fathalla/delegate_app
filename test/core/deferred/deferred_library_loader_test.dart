// TAS-528: one memoized loader for deferred libraries + reload-once policy.
import 'package:delegate_app/core/deferred/deferred_library_loader.dart';
import 'package:flutter_test/flutter_test.dart';

class _BlockedStore implements ReloadFlagStore {
  @override
  bool get hasFlag => false;
  @override
  bool trySetFlag() => false;
  @override
  void clearFlag() {}
}

void main() {
  group('DeferredLibraryLoader', () {
    test('loads once for concurrent and later calls', () async {
      var calls = 0;
      final loader = DeferredLibraryLoader(() async => calls++);
      await Future.wait([loader.ensureLoaded(), loader.ensureLoaded()]);
      await loader.ensureLoaded();
      expect(calls, 1);
      expect(loader.isLoaded, isTrue);
    });

    test('a failed load is forgotten, so the next call retries', () async {
      var calls = 0;
      final loader = DeferredLibraryLoader(() async {
        calls++;
        if (calls == 1) throw Exception('part returned index.html');
      });
      await expectLater(loader.ensureLoaded(), throwsException);
      expect(loader.isLoaded, isFalse);
      await loader.ensureLoaded();
      expect(calls, 2);
      expect(loader.isLoaded, isTrue);
    });
  });

  group('DeferredLoadFailurePolicy', () {
    test('reloads once, then shows the message (no reload loop)', () {
      var reloads = 0;
      final store = MemoryReloadFlagStore();
      final policy = DeferredLoadFailurePolicy(
        store: store,
        reload: () => reloads++,
      );
      expect(policy.onFailure(), isTrue);
      expect(reloads, 1);
      // Same session after the reload: the part is still broken.
      expect(policy.onFailure(), isFalse);
      expect(policy.onFailure(), isFalse);
      expect(reloads, 1);
    });

    test('a successful load clears the mark for the next deploy', () {
      var reloads = 0;
      final store = MemoryReloadFlagStore();
      final policy = DeferredLoadFailurePolicy(
        store: store,
        reload: () => reloads++,
      );
      policy.onFailure();
      policy.onSuccess();
      expect(store.hasFlag, isFalse);
      expect(policy.onFailure(), isTrue);
      expect(reloads, 2);
    });

    test('never reloads when the mark cannot be stored', () {
      var reloads = 0;
      final policy = DeferredLoadFailurePolicy(
        store: _BlockedStore(),
        reload: () => reloads++,
      );
      expect(policy.onFailure(), isFalse);
      expect(reloads, 0);
    });
  });
}
