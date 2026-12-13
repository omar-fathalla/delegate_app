import 'package:flutter/foundation.dart';

import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-548: the signed-in user for this run of the app, kept in memory.
///
/// The saved delegate (`cachedDelegate`) is only written when «تذكرني» is on,
/// so code that needs the current user (the TAS-484 marketing company scope,
/// the organization of the search screens) reads this first and falls back to
/// the saved copy. Filled on every [AuthAuthenticated] and on every
/// `cacheDelegateData` (chain switch, its undo, profile edits); cleared with
/// the saved copy on logout.
class CurrentSession {
  CurrentSession._();

  static Delegate? _delegate;

  static Delegate? get delegate => _delegate;

  static void set(Delegate delegate) => _delegate = delegate;

  static void clear() => _delegate = null;

  /// The in-memory user, else [fallback] (the saved copy).
  static Delegate? orFallback(Delegate? Function() fallback) =>
      _delegate ?? fallback();

  @visibleForTesting
  static void reset() => _delegate = null;
}

/// TAS-831: [next] is the same person as the signed-in [current]: the same
/// profile, or another chain copy of it (same phone or national ID).
bool isSameSignedInPerson(Delegate current, Delegate next) {
  if (current.uid.isNotEmpty && current.uid == next.uid) return true;
  if (current.phoneNumber.isNotEmpty && current.phoneNumber == next.phoneNumber) {
    return true;
  }
  return current.nationalityID.isNotEmpty &&
      current.nationalityID == next.nationalityID;
}
