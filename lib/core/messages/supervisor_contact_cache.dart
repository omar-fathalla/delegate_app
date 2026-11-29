import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The supervisors' phone numbers from the last signed-in session, kept on
/// the phone (TAS-449). «كلّم المشرف» is most needed when the delegate is
/// signed out (refused sign-in, forced sign-out), and `getMySupervisorCards`
/// needs a delegate token, so it cannot be asked then. The callable is never
/// opened to signed-out callers (TAS-55): only what this phone already
/// received is kept.
class SupervisorContactCache {
  SupervisorContactCache._();

  static const prefsKey = 'delegate_msg.supervisor_phones';

  /// Keeps the numbers of [phones] (first one is called first). An empty
  /// list leaves the last known numbers in place.
  static Future<void> save(
    List<String> phones, {
    SharedPreferences? prefs,
  }) async {
    final clean = [
      for (final p in phones)
        if (p.trim().isNotEmpty) p.trim(),
    ];
    if (clean.isEmpty) return;
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      await p.setString(prefsKey, jsonEncode(clean));
    } catch (_) {}
  }

  /// The first saved supervisor number, or null.
  static Future<String?> firstPhone({SharedPreferences? prefs}) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      final raw = p.getString(prefsKey);
      if (raw == null) return null;
      final list = jsonDecode(raw);
      if (list is List && list.isNotEmpty && list.first is String) {
        return list.first as String;
      }
    } catch (_) {}
    return null;
  }
}
