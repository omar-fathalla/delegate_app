import 'dart:collection';

import 'photo_permission.dart';

/// TAS-878: a list of photo permissions that remembers whether it came from
/// the local Firestore cache (the server could not be reached) instead of
/// the server. Same idea as `TrackingSessionsSnapshot.isFromCache`.
///
/// It is still a `List`, so the repository and use case signatures stay the
/// same; a plain list (tests, other callers) counts as a server result.
class PhotoPermissionList<T extends PhotoPermission> extends ListBase<T> {
  PhotoPermissionList(List<T> items, {required this.isFromCache})
    : _items = items;

  final List<T> _items;

  /// True when Firestore answered from its local cache, not the server.
  /// Such a result may be incomplete, so it must never wipe a saved list.
  final bool isFromCache;

  /// Whether [list] is a cache result (see [isFromCache]).
  static bool cameFromCache(List<PhotoPermission> list) =>
      list is PhotoPermissionList && list.isFromCache;

  @override
  int get length => _items.length;

  @override
  set length(int value) => _items.length = value;

  @override
  T operator [](int index) => _items[index];

  @override
  void operator []=(int index, T value) => _items[index] = value;

  @override
  void add(T element) => _items.add(element);

  @override
  void addAll(Iterable<T> iterable) => _items.addAll(iterable);
}

/// TAS-878: whether [p] can be used for photos on [now]: approved, not
/// switched off by the supervisor, and [now]'s day is inside its dates.
/// Shared by the datasource (server results) and the bloc (saved and cache
/// results), so a permission that ended yesterday is not offered offline.
bool isPhotoPermissionActiveOn(PhotoPermission p, DateTime now) {
  final todayStart = DateTime(now.year, now.month, now.day);
  final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
  return p.status.toLowerCase() == 'approved' &&
      p.isSupervisorEnabled &&
      !p.startDate.isAfter(todayEnd) &&
      !p.endDate.isBefore(todayStart);
}
