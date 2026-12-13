// TAS-803: the HR attendance tab reads one day of a company's
// security_audit_logs instead of every log the company ever had.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:delegate_app/features/hr/domain/attendance_integrity.dart';
import 'package:flutter/foundation.dart';

/// Reads the documents of one query; injected in tests.
typedef AuditDocsReader = Future<Iterable<Map<String, dynamic>>> Function();

/// Records that the day query failed and the full-company read ran instead.
typedef AuditFallbackReporter = void Function(Object error, StackTrace stack);

/// Start of [day] (device time) and the start of the next day: a log counts
/// when `start <= at < next`, so a log stamped 23:59:59.500 stays on its day.
({DateTime start, DateTime next}) hrAuditDayBounds(DateTime day) => (
  start: DateTime(day.year, day.month, day.day),
  next: DateTime(day.year, day.month, day.day + 1),
);

/// The security_audit_logs of one company or chain for [day], grouped by
/// delegate.
///
/// [scopeField] is `companyUID` (company roles) or `organizationUID` (chain
/// roles, TAS-852) and [scopeValue] its id; the HR tab picks them from the
/// viewer's [AttendanceViewerScope] (see `hrDayQueryPlan`).
///
/// Reads `scopeField == X && start <= timestamp < next` (indexes
/// `security_audit_logs: companyUID ASC, timestamp ASC` and
/// `organizationUID ASC, timestamp ASC`). If that query fails (for example
/// `failed-precondition` while the index is not READY), it falls back to
/// the old read of the whole scope and reports the error as a non-fatal, so
/// a missing index never shows a clean day silently and never stays hidden
/// either.
Future<Map<String, List<DatedAuditLog>>> loadHrDayAuditLogs({
  required FirebaseFirestore firestore,
  required String scopeField,
  required String scopeValue,
  required DateTime day,
}) {
  assert(
    scopeField == 'companyUID' || scopeField == 'organizationUID',
    'security_audit_logs is read by companyUID or organizationUID only',
  );
  if (scopeValue.trim().isEmpty) {
    // TAS-852: an empty id is refused by the rules; never send it.
    throw ArgumentError.value(scopeValue, 'scopeValue', 'empty scope id');
  }
  final bounds = hrAuditDayBounds(day);
  final byCompany = firestore
      .collection('security_audit_logs')
      .where(scopeField, isEqualTo: scopeValue);
  return loadHrDayAuditLogsWith(
    day: day,
    readDay: () async =>
        (await byCompany
                .where('timestamp', isGreaterThanOrEqualTo: bounds.start)
                .where('timestamp', isLessThan: bounds.next)
                .get())
            .docs
            .map((d) => d.data()),
    readCompany: () async => (await byCompany.get()).docs.map((d) => d.data()),
    onFallback: _reportFallback,
  );
}

void _reportFallback(Object error, StackTrace stack) {
  debugPrint('HR: security audit day query failed, reading all: $error');
  CrashlyticsService.recordError(
    error,
    stack,
    reason: 'TAS-803 security_audit_logs day query fallback',
  ).ignore();
}

/// [loadHrDayAuditLogs] with the two reads injected. Both paths go through
/// [groupHrDayAuditLogs], so the day filter is the same. Only a legacy log
/// with no [Timestamp] `timestamp` is found by the fallback alone; every
/// writer has set `timestamp: serverTimestamp()` since the collection began
/// (TAS-803 description), so the day query misses nothing real.
@visibleForTesting
Future<Map<String, List<DatedAuditLog>>> loadHrDayAuditLogsWith({
  required DateTime day,
  required AuditDocsReader readDay,
  required AuditDocsReader readCompany,
  required AuditFallbackReporter onFallback,
}) async {
  Iterable<Map<String, dynamic>> docs;
  try {
    docs = await readDay();
  } catch (e, st) {
    onFallback(e, st);
    docs = await readCompany();
  }
  return groupHrDayAuditLogs(docs, day);
}

/// Keeps the logs of [day] and groups them by `delegateUid`. The time is
/// `timestamp` (a [Timestamp]), else `realTimestamp`, else `createdAt`. A
/// `pending_review` log with no time at all still counts (legacy shape; the
/// day query never returns it, only the fallback can).
Map<String, List<DatedAuditLog>> groupHrDayAuditLogs(
  Iterable<Map<String, dynamic>> docs,
  DateTime day,
) {
  final bounds = hrAuditDayBounds(day);
  final Map<String, List<DatedAuditLog>> byDelegate = {};
  for (final data in docs) {
    final delegateUid = (data['delegateUid'] ?? '').toString();
    if (delegateUid.isEmpty) continue;

    DateTime? at;
    final ts = data['timestamp'];
    if (ts is Timestamp) {
      at = ts.toDate();
    } else if (data['realTimestamp'] != null) {
      at = DateTime.tryParse(data['realTimestamp'].toString());
    } else if (data['createdAt'] != null) {
      at = DateTime.tryParse(data['createdAt'].toString());
    }

    if (at != null) {
      if (!at.isBefore(bounds.start) && at.isBefore(bounds.next)) {
        byDelegate
            .putIfAbsent(delegateUid, () => [])
            .add(DatedAuditLog(data, at));
      }
    } else if (data['status'] == 'pending_review') {
      byDelegate
          .putIfAbsent(delegateUid, () => [])
          .add(DatedAuditLog(data, null));
    }
  }
  return byDelegate;
}
