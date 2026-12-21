import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'package:delegate_app/core/constants.dart';

/// TAS-1104: a delegate's request to correct one past day of attendance
/// (a missed check-out, a wrong time, or a whole day with no record), and
/// HR's answer. Written only by the server callables
/// (`functions/src/attendance_regularization.ts`); the app reads them.
const String kAttendanceRegularizationCollection =
    'attendance_regularization_requests';

enum RegularizationStatus { pending, approved, rejected, cancelled }

RegularizationStatus _status(Object? v) => switch (v) {
  'approved' => RegularizationStatus.approved,
  'rejected' => RegularizationStatus.rejected,
  'cancelled' => RegularizationStatus.cancelled,
  _ => RegularizationStatus.pending,
};

DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;
String _str(Object? v) => v is String ? v.trim() : '';

class AttendanceRegularizationRequest {
  const AttendanceRegularizationRequest({
    required this.id,
    required this.companyUID,
    required this.organizationUID,
    required this.delegateUID,
    required this.delegateName,
    required this.status,
    required this.day,
    required this.zone,
    required this.requestedCheckIn,
    required this.requestedCheckOut,
    required this.reason,
    this.attendanceSessionId,
    this.branchName = '',
    this.originalCheckIn,
    this.originalCheckOut,
    this.attachmentPath,
    this.createdAt,
    this.reviewedByName = '',
    this.reviewedAt,
    this.reviewNote = '',
  });

  factory AttendanceRegularizationRequest.fromMap(
    String id,
    Map<String, dynamic> d,
  ) => AttendanceRegularizationRequest(
    id: id,
    companyUID: _str(d['companyUID']),
    organizationUID: _str(d['organizationUID']),
    delegateUID: _str(d['delegateUID']),
    delegateName: _str(d['delegateName']),
    status: _status(d['status']),
    day: _str(d['day']),
    zone: _str(d['zone']),
    requestedCheckIn: _date(d['requestedCheckIn']) ?? DateTime(2000),
    requestedCheckOut: _date(d['requestedCheckOut']) ?? DateTime(2000),
    reason: _str(d['reason']),
    attendanceSessionId: _str(d['attendanceSessionId']).isEmpty
        ? null
        : _str(d['attendanceSessionId']),
    branchName: _str(d['branchName']),
    originalCheckIn: _date(d['originalCheckIn']),
    originalCheckOut: _date(d['originalCheckOut']),
    attachmentPath: _str(d['attachmentPath']).isEmpty
        ? null
        : _str(d['attachmentPath']),
    createdAt: _date(d['createdAt']),
    reviewedByName: _str(d['reviewedByName']),
    reviewedAt: _date(d['reviewedAt']),
    reviewNote: _str(d['reviewNote']),
  );

  final String id;
  final String companyUID;
  final String organizationUID;
  final String delegateUID;
  final String delegateName;
  final RegularizationStatus status;

  /// The day in the company's zone, `YYYY-MM-DD`.
  final String day;

  /// IANA zone of the company when the request was made.
  final String zone;
  final DateTime requestedCheckIn;
  final DateTime requestedCheckOut;
  final String reason;

  /// The session being corrected; null for a day with no record.
  final String? attendanceSessionId;
  final String branchName;
  final DateTime? originalCheckIn;
  final DateTime? originalCheckOut;
  final String? attachmentPath;
  final DateTime? createdAt;
  final String reviewedByName;
  final DateTime? reviewedAt;
  final String reviewNote;

  bool get isPending => status == RegularizationStatus.pending;
}

/// Sorts pending first, then the newest request first.
List<AttendanceRegularizationRequest> sortRegularizations(
  Iterable<AttendanceRegularizationRequest> items,
) {
  final list = items.toList();
  list.sort((a, b) {
    final p = (a.isPending ? 0 : 1).compareTo(b.isPending ? 0 : 1);
    if (p != 0) return p;
    final at = a.createdAt ?? DateTime(2000);
    final bt = b.createdAt ?? DateTime(2000);
    return bt.compareTo(at);
  });
  return list;
}

/// The union of two live lists by request id (the newer copy wins), sorted.
/// Emits once both have emitted; an error on either is passed on.
Stream<List<AttendanceRegularizationRequest>> mergeRegularizationStreams(
  Stream<List<AttendanceRegularizationRequest>> a,
  Stream<List<AttendanceRegularizationRequest>> b,
) {
  late StreamController<List<AttendanceRegularizationRequest>> c;
  StreamSubscription<List<AttendanceRegularizationRequest>>? sa;
  StreamSubscription<List<AttendanceRegularizationRequest>>? sb;
  List<AttendanceRegularizationRequest>? la;
  List<AttendanceRegularizationRequest>? lb;
  void emit() {
    if (la == null || lb == null) return;
    final byId = <String, AttendanceRegularizationRequest>{
      for (final r in lb!) r.id: r,
      for (final r in la!) r.id: r,
    };
    c.add(sortRegularizations(byId.values));
  }

  c = StreamController(
    onListen: () {
      sa = a.listen((v) {
        la = v;
        emit();
      }, onError: c.addError);
      sb = b.listen((v) {
        lb = v;
        emit();
      }, onError: c.addError);
    },
    onCancel: () async {
      await sa?.cancel();
      await sb?.cancel();
    },
  );
  return c.stream;
}

/// One of the delegate's own sessions on a day, for the form's session menu.
class RegularizationSession {
  const RegularizationSession({
    required this.id,
    required this.checkIn,
    this.checkOut,
    this.branchName = '',
  });
  final String id;
  final DateTime checkIn;
  final DateTime? checkOut;
  final String branchName;
}

/// Pairs the delegate's attendance docs into sessions (check-out found by
/// `checkOutTime`, `checkOutDocId` or a check-out's `relatedCheckInId`).
/// Only [companyId]'s records count.
List<RegularizationSession> pairRegularizationSessions(
  Iterable<MapEntry<String, Map<String, dynamic>>> docs,
  String companyId,
) {
  final byId = <String, Map<String, dynamic>>{};
  final outByCheckIn = <String, DateTime>{};
  for (final e in docs) {
    if (_str(e.value['companyId']) != companyId) continue;
    byId[e.key] = e.value;
    final at = _date(e.value['timestamp']);
    final rel = _str(e.value['relatedCheckInId']);
    if (_str(e.value['type']) == 'check_out' && at != null && rel.isNotEmpty) {
      outByCheckIn[rel] = at;
    }
  }
  final out = <RegularizationSession>[];
  byId.forEach((id, d) {
    if (_str(d['type']) != 'check_in') return;
    final at = _date(d['timestamp']);
    if (at == null) return;
    final outDoc = byId[_str(d['checkOutDocId'])];
    out.add(
      RegularizationSession(
        id: id,
        checkIn: at,
        checkOut:
            _date(d['checkOutTime']) ??
            (outDoc == null ? null : _date(outDoc['timestamp'])) ??
            outByCheckIn[id],
        branchName: _str(d['branchName']),
      ),
    );
  });
  out.sort((a, b) => b.checkIn.compareTo(a.checkIn));
  return out;
}

/// A refusal from a callable: the server's Arabic message when it sent one.
class RegularizationException implements Exception {
  const RegularizationException(this.message, {this.reason});
  final String? message;
  final String? reason;
  @override
  String toString() => message ?? reason ?? 'regularization failed';
}

/// Reads and callables, swappable in tests.
abstract class AttendanceRegularizationApi {
  Stream<List<AttendanceRegularizationRequest>> watchOwn(
    String companyUID,
    String delegateUID,
  );
  Stream<List<AttendanceRegularizationRequest>> watchCompany(String companyUID);
  Future<List<RegularizationSession>> recentSessions(
    String companyUID,
    String delegateUID,
  );
  Future<String> submit(Map<String, dynamic> data);
  Future<void> cancel(String requestId);
  Future<void> review(String requestId, {required bool approve, String note});
}

class FirebaseAttendanceRegularizationApi
    implements AttendanceRegularizationApi {
  FirebaseAttendanceRegularizationApi({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  }) : _dbOverride = firestore,
       _fnOverride = functions;

  // Read on first use, so a screen without Firebase (widget tests) can
  // still build: the stream then fails and shows nothing.
  final FirebaseFirestore? _dbOverride;
  final FirebaseFunctions? _fnOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  FirebaseFunctions get _fn => _fnOverride ?? FirebaseFunctions.instance;

  List<AttendanceRegularizationRequest> _map(
    QuerySnapshot<Map<String, dynamic>> s,
    bool Function(AttendanceRegularizationRequest) keep,
  ) => sortRegularizations(
    s.docs
        .map((d) => AttendanceRegularizationRequest.fromMap(d.id, d.data()))
        .where(keep),
  );

  @override
  Stream<List<AttendanceRegularizationRequest>> watchOwn(
    String companyUID,
    String delegateUID,
  ) => _safe(
    () => _db
        .collection(kAttendanceRegularizationCollection)
        .where('companyUID', isEqualTo: companyUID)
        .where('delegateUID', isEqualTo: delegateUID)
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        // Zero leakage: the client checks the scope again.
        .map(
          (s) => _map(
            s,
            (r) => r.companyUID == companyUID && r.delegateUID == delegateUID,
          ),
        ),
  );

  @override
  Stream<List<AttendanceRegularizationRequest>> watchCompany(
    String companyUID,
  ) {
    // Every pending request (they must stay reachable however old), plus
    // the 100 newest of any status for the history filters.
    CollectionReference<Map<String, dynamic>> col() =>
        _db.collection(kAttendanceRegularizationCollection);
    bool keep(AttendanceRegularizationRequest r) => r.companyUID == companyUID;
    return mergeRegularizationStreams(
      _safe(
        () => col()
            .where('companyUID', isEqualTo: companyUID)
            .where('status', isEqualTo: 'pending')
            .orderBy('createdAt', descending: true)
            .snapshots()
            .map((s) => _map(s, keep)),
      ),
      _safe(
        () => col()
            .where('companyUID', isEqualTo: companyUID)
            .orderBy('createdAt', descending: true)
            .limit(100)
            .snapshots()
            .map((s) => _map(s, keep)),
      ),
    );
  }

  static Stream<T> _safe<T>(Stream<T> Function() open) {
    try {
      return open();
    } catch (e, st) {
      return Stream<T>.error(e, st);
    }
  }

  @override
  Future<List<RegularizationSession>> recentSessions(
    String companyUID,
    String delegateUID,
  ) async {
    // Same shape as the delegate's history query (delegateId whereIn +
    // orderBy timestamp), so it uses the existing index and rule.
    final snap = await _db
        .collection(kAttendanceCollection)
        .where('delegateId', whereIn: [delegateUID])
        .orderBy('timestamp', descending: true)
        .limit(60)
        .get()
        .timeout(const Duration(seconds: 15));
    return pairRegularizationSessions(
      snap.docs.map((d) => MapEntry(d.id, d.data())),
      companyUID,
    );
  }

  Future<Map<String, dynamic>> _call(String name, Object data) async {
    try {
      final r = await _fn
          .httpsCallable(name)
          .call<dynamic>(data)
          .timeout(const Duration(seconds: 30));
      final v = r.data;
      return v is Map ? Map<String, dynamic>.from(v) : const {};
    } on FirebaseFunctionsException catch (e) {
      final d = e.details;
      final m = d is Map ? d['message'] : null;
      final reason = d is Map ? d['reason'] : null;
      throw RegularizationException(
        m is String && m.trim().isNotEmpty ? m : null,
        reason: reason is String ? reason : e.code,
      );
    } on TimeoutException {
      throw const RegularizationException(null, reason: 'timeout');
    }
  }

  @override
  Future<String> submit(Map<String, dynamic> data) async {
    final r = await _call('submitAttendanceRegularization', data);
    return _str(r['requestId']);
  }

  @override
  Future<void> cancel(String requestId) =>
      _call('cancelAttendanceRegularization', {'requestId': requestId});

  @override
  Future<void> review(
    String requestId, {
    required bool approve,
    String note = '',
  }) => _call('reviewAttendanceRegularization', {
    'requestId': requestId,
    'decision': approve ? 'approve' : 'reject',
    if (note.trim().isNotEmpty) 'note': note.trim(),
  });
}
