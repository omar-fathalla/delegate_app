import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-548: the signed-in user for this run of the app, kept in memory.
///
/// The saved delegate (`cachedDelegate`) is only written when «تذكرني» is on,
/// so code that needs the current user (the TAS-484 marketing company scope,
/// the organization of the search screens) reads this first and falls back to
/// the saved copy. Filled on every [AuthAuthenticated] and on every
/// `cacheDelegateData` / `refreshCachedDelegateData` (chain switch, its undo,
/// profile edits; TAS-831: only while a session runs); cleared with
/// the saved copy on logout.
class CurrentSession {
  CurrentSession._();

  static Delegate? _delegate;

  static final StreamController<Delegate> _changes =
      StreamController<Delegate>.broadcast(sync: false);

  static Delegate? get delegate => _delegate;

  /// TAS-1040: every [set] (a chain switch by hand or by location, its
  /// undo, a profile refresh). `AuthBloc` follows it so its state and the
  /// live status listener move with the chain copy in use.
  static Stream<Delegate> get changes => _changes.stream;

  static void set(Delegate delegate) {
    _delegate = delegate;
    if (_changes.hasListener) _changes.add(delegate);
  }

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
  final phone = _phoneKey(current.phoneNumber);
  if (phone.isNotEmpty && phone == _phoneKey(next.phoneNumber)) return true;
  return current.nationalityID.isNotEmpty &&
      current.nationalityID == next.nationalityID;
}

/// +201000000001, 201000000001 and 01000000001 are the same phone: the
/// chain copies are matched by a normalized phone (`getDelegatesByPhone`).
String _phoneKey(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return digits.length <= 10 ? digits : digits.substring(digits.length - 10);
}
