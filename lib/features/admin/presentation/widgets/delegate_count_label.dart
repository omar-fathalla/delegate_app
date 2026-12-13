import 'package:flutter/widgets.dart';

/// TAS-557: text for a live delegate count: «…» while counting, «—» when the
/// count failed or there is none, otherwise the number.
String delegateCountLabel(AsyncSnapshot<int> snap) {
  if (snap.hasError) return '—';
  if (snap.connectionState == ConnectionState.waiting) return '…';
  final n = snap.data;
  return n == null ? '—' : n.toString();
}
