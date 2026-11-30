import 'entities/attendance.dart';

/// TAS-618: the duration a session card shows (home «آخر النشاط» and the
/// attendance tab), one rule for both screens:
///
/// * closed, or closed by itself after 11.5 h: `hh:mm`;
/// * forgotten (TAS-362, unpaid until HR sets the check-out): `00:00`;
/// * still open: `--:--` (no live counter here; the open state is a
///   «نشط» label on the card, so the short value never squeezes the
///   branch name on a 360dp phone).
///
/// Digits only; the screens wrap it in `Bidi.ltr` inside Arabic.
String sessionDurationLabel(Attendance session) {
  final out = session.effectiveCheckOutTime;
  if (out != null) {
    final diff = out.difference(session.checkInTime);
    final hours = diff.inHours;
    final minutes = diff.inMinutes.remainder(60);
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}';
  }
  if (session.isMissingCheckOut) return '00:00';
  return '--:--';
}
