import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-710: how far the doc's check-in may be from the shift's and still be
/// the same shift. Both come from the same trusted time at check-in; two
/// real shifts are much further apart.
const sameShiftTolerance = Duration(minutes: 5);

/// TAS-710 / TAS-714: true when the `delegate_tracking` doc is this shift's
/// session (its `checkInTime` matches [shiftCheckInTime]) and says checked
/// out at or after that time. Only server-side times are compared, never
/// the phone's clock.
///
/// A doc still holding an earlier shift (a later offline check-in does not
/// write it, and a pending check-out can land with a later server time)
/// decides nothing, and so does an unknown check-in time, a missing or
/// mistyped `checkInTime`, or a check-out the server has not stamped yet.
bool shiftClosedOnServer(
  Map<String, dynamic> data,
  DateTime? shiftCheckInTime,
) {
  if (shiftCheckInTime == null) return false;
  final status = data['currentStatus'];
  if (status is! String || !status.contains('checked_out')) return false;
  final checkOut = _asDate(data['checkOutTime']);
  final docCheckIn = _asDate(data['checkInTime']);
  if (checkOut == null || docCheckIn == null) return false;
  if (docCheckIn.difference(shiftCheckInTime).abs() > sameShiftTolerance) {
    return false;
  }
  return !checkOut.isBefore(shiftCheckInTime);
}

DateTime? _asDate(Object? raw) => raw is Timestamp
    ? raw.toDate()
    : raw is DateTime
    ? raw
    : null;
