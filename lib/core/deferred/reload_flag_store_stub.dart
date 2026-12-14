import 'deferred_library_loader.dart';

/// No sessionStorage outside the browser; deferred loads never fail there.
ReloadFlagStore createSessionReloadFlagStore() => MemoryReloadFlagStore();
