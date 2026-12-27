// TAS-1144: the fraud log screen reads one period of security_audit_logs
// instead of the whole collection (42,859 logs for the super admin).
import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-732: types written to `security_audit_logs` by a supervisor's own
/// action (pausing / resuming tracking, clearing the fake-GPS flag). They
/// are a trail of staff actions, not fraud attempts.
const staffActionAuditTypes = {
  'geofence_tracking_toggle',
  'geofence_tracking_bulk_toggle',
  'mock_location_review',
};

/// TAS-732: true for an audit entry that records a staff action, which the
/// fraud log neither lists nor counts.
bool isStaffActionAuditLog(Map<String, dynamic> log) =>
    staffActionAuditTypes.contains((log['type'] ?? '').toString());

/// The longest period the screen reads at once.
const fraudLogMaxDays = 31;

enum FraudLogPeriodKind { today, last7Days, last30Days, custom }

/// Whole days on the device clock: `start <= timestamp < next`.
class FraudLogPeriod {
  const FraudLogPeriod._(this.kind, this.start, this.next);

  factory FraudLogPeriod.today(DateTime now) =>
      FraudLogPeriod._lastDays(FraudLogPeriodKind.today, now, 1);

  factory FraudLogPeriod.last7Days(DateTime now) =>
      FraudLogPeriod._lastDays(FraudLogPeriodKind.last7Days, now, 7);

  factory FraudLogPeriod.last30Days(DateTime now) =>
      FraudLogPeriod._lastDays(FraudLogPeriodKind.last30Days, now, 30);

  /// From [first] to [last], both included.
  factory FraudLogPeriod.custom(DateTime first, DateTime last) =>
      FraudLogPeriod._(
        FraudLogPeriodKind.custom,
        DateTime(first.year, first.month, first.day),
        DateTime(last.year, last.month, last.day + 1),
      );

  factory FraudLogPeriod._lastDays(
    FraudLogPeriodKind kind,
    DateTime now,
    int days,
  ) => FraudLogPeriod._(
    kind,
    DateTime(now.year, now.month, now.day - (days - 1)),
    DateTime(now.year, now.month, now.day + 1),
  );

  final FraudLogPeriodKind kind;
  final DateTime start;
  final DateTime next;

  DateTime get lastDay => DateTime(next.year, next.month, next.day - 1);

  /// Calendar days; UTC so a daylight-saving change does not drop an hour.
  int get days => DateTime.utc(
    next.year,
    next.month,
    next.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

  bool contains(DateTime time) => !time.isBefore(start) && time.isBefore(next);
}

/// When the attempt happened: `timestamp`, else the legacy text fields.
DateTime? auditLogTime(Map<String, dynamic> log) {
  final ts = log['timestamp'];
  if (ts is Timestamp) return ts.toDate();
  final text = log['realTimestamp'] ?? log['createdAt'];
  return text == null ? null : DateTime.tryParse(text.toString());
}

/// The reads of the fraud log for one viewer. A company viewer passes
/// [companyUID], a chain viewer [organizationUID]; both null reads every
/// company (super admin and technical support only, the rules agree).
class FraudLogQueries {
  const FraudLogQueries(
    this.firestore, {
    this.companyUID,
    this.organizationUID,
  });

  final FirebaseFirestore firestore;
  final String? companyUID;
  final String? organizationUID;

  Query<Map<String, dynamic>> get _scope {
    final logs = firestore.collection('security_audit_logs');
    if (companyUID != null) {
      return logs.where('companyUID', isEqualTo: companyUID);
    }
    if (organizationUID != null) {
      return logs.where('organizationUID', isEqualTo: organizationUID);
    }
    return logs;
  }

  /// No descending `orderBy`: the deployed indexes are scope + `timestamp`
  /// ascending (TAS-803), and the screen sorts what it shows.
  Query<Map<String, dynamic>> inPeriod(FraudLogPeriod period) => _scope
      .where('timestamp', isGreaterThanOrEqualTo: period.start)
      .where('timestamp', isLessThan: period.next);

  /// All attempts ever recorded, without reading them.
  Future<int> countAll() async {
    final counts = await Future.wait([
      _scope.count().get(),
      _scope
          .where('type', whereIn: staffActionAuditTypes.toList())
          .count()
          .get(),
    ]);
    return (counts[0].count ?? 0) - (counts[1].count ?? 0);
  }

  /// On how many different days this delegate has an attempt, ever. This is
  /// what a penalty quotes, so it never comes from the shown period, nor
  /// from the local cache (which may hold a part only). Logs under another
  /// uid with the same [phone] are the same person, as on the screen.
  Future<int> delegateFraudDays(String delegateUid, {String phone = ''}) async {
    Future<QuerySnapshot<Map<String, dynamic>>> read(String field, String id) =>
        _scope
            .where(field, isEqualTo: id)
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 10));
    final results = await Future.wait([
      read('delegateUid', delegateUid),
      if (phone.isNotEmpty) read('delegatePhone', phone),
    ]);
    final days = <DateTime>{};
    for (final doc in results.expand((r) => r.docs)) {
      final log = doc.data();
      if (isStaffActionAuditLog(log)) continue;
      final at = auditLogTime(log);
      if (at != null) days.add(DateTime(at.year, at.month, at.day));
    }
    return days.length;
  }
}
