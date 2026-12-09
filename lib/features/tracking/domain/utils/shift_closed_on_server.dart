import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-710: how far the doc's check-in may be from the shift's and still be
/// the same shift. Both come from the same trusted time at check-in; two
/// real shifts are much further apart.
const sameShiftTolerance = Duration(minutes: 5);

/// TAS-710 / TAS-714: true when the `delegate_tracking` doc is this shift's
/// session and says checked out at or after its check-in. Only server-side
/// times are compared, never the phone's clock.
///
/// The doc is this shift's unless it is older than [shiftCheckInTime] by
/// more than [sameShiftTolerance] (TAS-778): a newer doc holds this shift
/// with the server's check-in time, which is then the one compared.
///
/// A doc older than that (an earlier shift: an offline check-in writes the
/// doc only once it reaches the server, TAS-773) decides nothing, and so
/// does an unknown check-in time, a missing or mistyped `checkInTime`, or a
/// check-out the server has not stamped yet.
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
  // TAS-778: only an older doc is another shift. A newer one is this shift
  // with the server's check-in time (offline check-in, untrusted clock), so
  // its check-out closes it.
  if (_docOlder(docCheckIn, shiftCheckInTime)) return false;
  final shiftStart =
      newerDocCheckIn(data, shiftCheckInTime) ?? shiftCheckInTime;
  return !checkOut.isBefore(shiftStart);
}

/// TAS-773: true when the `delegate_tracking` doc holds another shift than
/// the one the engine tracks: its `checkInTime` is older than
/// [shiftCheckInTime] by more than [sameShiftTolerance]. That happens after
/// an offline check-in, which writes the doc only once it reaches the
/// server, so until then the doc still has the last shift's branch. A point
/// must not judge the delegate against that branch.
///
/// A newer doc is not another shift (TAS-778): it holds this shift with the
/// server's time while the engine started with the phone's, and the engine
/// takes that time ([newerDocCheckIn]).
///
/// An unknown shift time or a doc without `checkInTime` decides nothing.
bool docOnOtherShift(Map<String, dynamic> data, DateTime? shiftCheckInTime) {
  if (shiftCheckInTime == null) return false;
  final docCheckIn = _asDate(data['checkInTime']);
  if (docCheckIn == null) return false;
  return _docOlder(docCheckIn, shiftCheckInTime);
}

/// TAS-778: the doc's `checkInTime` when it is newer than [shiftCheckInTime]
/// by more than [sameShiftTolerance], else null. The engine adopts it before
/// its guards run.
DateTime? newerDocCheckIn(
  Map<String, dynamic> data,
  DateTime? shiftCheckInTime,
) {
  if (shiftCheckInTime == null) return null;
  final docCheckIn = _asDate(data['checkInTime']);
  if (docCheckIn == null) return null;
  return docCheckIn.difference(shiftCheckInTime) > sameShiftTolerance
      ? docCheckIn
      : null;
}

bool _docOlder(DateTime docCheckIn, DateTime shiftCheckInTime) =>
    shiftCheckInTime.difference(docCheckIn) > sameShiftTolerance;

DateTime? _asDate(Object? raw) => raw is Timestamp
    ? raw.toDate()
    : raw is DateTime
    ? raw
    : null;
