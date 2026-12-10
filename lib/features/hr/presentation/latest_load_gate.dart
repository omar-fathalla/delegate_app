/// TAS-819: only the newest of overlapping loads may change the screen.
///
/// The HR attendance tab loads a day in several awaited steps; the person
/// can pick another day (or reload) before the first load ends. Each load
/// takes a ticket; a load whose ticket is no longer the newest stops at its
/// next check and never writes its records, its error, or the end of the
/// spinner.
class LatestLoadGate {
  int _generation = 0;

  /// Starts a load and returns its ticket.
  int begin() => ++_generation;

  /// Whether [ticket] belongs to the newest load.
  bool isLatest(int ticket) => ticket == _generation;

  /// Runs [load] under a new ticket. [load] gets a `stale` check to call
  /// after each await and returns null when it stopped early. [apply] (the
  /// result) and [fail] (an error) run only when this is still the newest
  /// load and [isMounted]. Returns whether [apply] ran.
  Future<bool> run<T extends Object>({
    required Future<T?> Function(bool Function() stale) load,
    required void Function(T result) apply,
    required void Function(Object error) fail,
    required bool Function() isMounted,
  }) async {
    final ticket = begin();
    bool stale() => !isMounted() || !isLatest(ticket);
    final T? result;
    try {
      result = await load(stale);
    } catch (e) {
      if (!stale()) fail(e);
      return false;
    }
    if (result == null || stale()) return false;
    // Outside the try: an error in [apply] is not a load error.
    apply(result);
    return true;
  }
}
