import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/attendance/domain/attendance_auto_close.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants.dart';
import '../models/delegate_tracking_session_model.dart';
import '../../domain/entities/delegate_tracking_session.dart';
import '../../domain/entities/tracking_breadcrumb.dart';
import '../models/tracking_breadcrumb_model.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';
import '../../domain/utils/shift_closed_on_server.dart';

/// TAS-82: breadcrumbs are fetched newest-first (so `limit` keeps the most
/// recent points) and drawn oldest-first; this flips a newest-first page.
List<TrackingBreadcrumb> latestBreadcrumbsInOrder(
  List<TrackingBreadcrumb> newestFirst,
) => newestFirst.reversed.toList(growable: false);

/// TAS-752: one Live Tracking snapshot and whether it is a cache-only read
/// (no server answer yet).
@immutable
class TrackingSessionsSnapshot {
  final List<DelegateTrackingSession> sessions;
  final bool isFromCache;

  const TrackingSessionsSnapshot({
    required this.sessions,
    required this.isFromCache,
  });

  /// An empty cache read before the server answered says nothing about who
  /// is present: keep loading instead of drawing an empty map.
  bool get isUnconfirmedEmpty => isFromCache && sessions.isEmpty;
}

/// TAS-529: what the staff screen does with a delegate's tracking doc when
/// it fills sessions for today's check-ins.
enum TrackingSessionSeed {
  /// No doc yet: create it (tracking on, no fake-GPS flag).
  create,

  /// The doc is from an older shift: new session fields, but the supervisor's
  /// switch and the fake-GPS flag stay as they are.
  refresh,

  /// The doc already holds this check-in: names and photo only.
  keep,
}

@visibleForTesting
TrackingSessionSeed trackingSessionSeedFor(
  Map<String, dynamic>? existing,
  DateTime checkInTime,
) {
  if (existing == null) return TrackingSessionSeed.create;
  DateTime? read(dynamic v) => v is Timestamp
      ? v.toDate()
      : (v is DateTime ? v : (v is String ? DateTime.tryParse(v) : null));
  final docCheckIn = read(existing['checkInTime']);
  final docCheckOut = read(existing['checkOutTime']);
  if (docCheckIn == null) return TrackingSessionSeed.refresh;
  // A minute of slack: the attendance log and the tracking doc are written
  // a moment apart on check-in.
  final sameOrNewer = !docCheckIn.isBefore(
    checkInTime.subtract(const Duration(minutes: 1)),
  );
  final open = docCheckOut == null || docCheckOut.isBefore(docCheckIn);
  return sameOrNewer && open
      ? TrackingSessionSeed.keep
      : TrackingSessionSeed.refresh;
}

/// TAS-529: mark fake GPS when the doc has no flag, or the flag is from
/// before this shift's check-in (or has no time, old docs).
@visibleForTesting
bool shouldMarkMockLocation(DelegateTrackingSession session) {
  if (!session.isMockLocationDetected) return true;
  final at = session.mockDetectedAt;
  final checkIn = session.checkInTime;
  if (at == null) return true;
  if (checkIn == null) return false;
  // `checkInTime` can come from the phone's clock (no trusted time), so it
  // is not enough on its own: a phone clock ahead of the server would keep
  // the flag "before the check-in" and alert on every point. The flag must
  // also be old in server time: `lastUpdated` and `mockDetectedAt` are both
  // server times (rules: `request.time`).
  final beforeShift = at.isBefore(checkIn.subtract(const Duration(minutes: 1)));
  final serverAge = session.lastUpdated.difference(at);
  return beforeShift && serverAge >= mockRealertAfter;
}

/// TAS-529: the fake-GPS alert is sent again at most once in this time.
const mockRealertAfter = Duration(hours: 6);

class DelegateTrackingService {
  final FirebaseFirestore _firestore;

  /// Signed-in user, for `createdBy` / `delegateUid` on alerts and audit
  /// logs (TAS-71). Null only in tests without Firebase; the session's
  /// delegate id is used then.
  final FirebaseAuth? _auth;

  DelegateTrackingService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth;

  String _writerUid(DelegateTrackingSession session) {
    try {
      // TAS-28: delegateId claim (same as the uid for today's tokens).
      return DelegateIdentity.current(_auth ?? FirebaseAuth.instance) ??
          session.delegateId;
    } catch (_) {
      // No Firebase app (unit tests).
      return session.delegateId;
    }
  }

  /// The signed-in user's uid, or null in tests without Firebase. The rules
  /// check `pingRequestedBy` against it for chain admins (TAS-716).
  String? _signedInUid() {
    try {
      return (_auth ?? FirebaseAuth.instance).currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  /// Audit log write that can never abort the location update around it.
  /// The rules need `delegateUid` (== auth uid) and company/org ids so the
  /// company's supervisors can read it (TAS-71).
  Future<void> _addAuditLog(
    DelegateTrackingSession session,
    Map<String, dynamic> fields,
  ) async {
    try {
      await _auditLogsCollection.add({
        ...fields,
        'delegateUid': _writerUid(session),
        'delegateId': session.delegateId,
        'companyUID': session.companyId,
        'companyId': session.companyId,
        'organizationUID': session.organizationId,
        'organizationId': session.organizationId,
      });
    } catch (e) {
      debugPrint('security audit log failed (${fields['action']}): $e');
    }
  }

  CollectionReference<Map<String, dynamic>> get _trackingCollection =>
      _firestore.collection('delegate_tracking');

  CollectionReference<Map<String, dynamic>> get _notificationsCollection =>
      _firestore.collection('notifications');

  CollectionReference<Map<String, dynamic>> get _auditLogsCollection =>
      _firestore.collection('security_audit_logs');

  /// 1. البث المباشر لجلسات تتبع المناديب للشركة أو المنظمة
  Stream<List<DelegateTrackingSession>> streamTrackingSessions({
    String? companyId,
    String? organizationId,
  }) {
    return _scopedTrackingQuery(companyId, organizationId).snapshots().map(
      (snapshot) => _scopedSessions(snapshot, companyId, organizationId),
    );
  }

  /// TAS-752: same sessions as [streamTrackingSessions], plus whether the
  /// snapshot came from the local cache only. On a slow network the first
  /// snapshot can be an empty cache read; the screen must not take it for
  /// «nobody is present».
  Stream<TrackingSessionsSnapshot> streamTrackingSessionsWithMetadata({
    String? companyId,
    String? organizationId,
  }) {
    return _scopedTrackingQuery(companyId, organizationId)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => TrackingSessionsSnapshot(
            sessions: _scopedSessions(snapshot, companyId, organizationId),
            isFromCache: snapshot.metadata.isFromCache,
          ),
        );
  }

  Query<Map<String, dynamic>> _scopedTrackingQuery(
    String? companyId,
    String? organizationId,
  ) {
    Query<Map<String, dynamic>> query = _trackingCollection;
    if (companyId != null && companyId.isNotEmpty) {
      query = query.where('companyUID', isEqualTo: companyId);
    } else if (organizationId != null && organizationId.isNotEmpty) {
      query = query.where('organizationId', isEqualTo: organizationId);
    }
    return query;
  }

  List<DelegateTrackingSession> _scopedSessions(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    String? companyId,
    String? organizationId,
  ) {
    // TAS-48: staff screens show the server verdict when it exists.
    final sessions = snapshot.docs
        .map(
          (doc) => DelegateTrackingSessionModel.fromFirestore(
            doc,
          ).preferServerVerdict(),
        )
        .toList();
    // Dual-layer company isolation (AGENTS.md): query + in-memory guard.
    if (companyId != null && companyId.isNotEmpty) {
      return sessions
          .where((s) => s.companyId == companyId)
          .toList(growable: false);
    }
    if (organizationId != null && organizationId.isNotEmpty) {
      return sessions
          .where((s) => s.organizationId == organizationId)
          .toList(growable: false);
    }
    return sessions;
  }

  /// 2. تفعيل / إلغاء تتبع المندوب بواسطة المشرف
  ///
  /// TAS-732: [scopeCompanyUID] / [scopeOrganizationUID] are the caller's own
  /// scope (HR / company admin: company; organization admin: organization),
  /// written on the audit log so the rules let company and chain staff log.
  Future<void> toggleTracking({
    required String delegateId,
    required bool enabled,
    required String supervisorId,
    required String supervisorName,
    String scopeCompanyUID = '',
    String scopeOrganizationUID = '',
  }) async {
    try {
      await _trackingCollection.doc(delegateId).set({
        'isTrackingEnabled': enabled,
        'trackingUpdatedBy': _signedInUid() ?? supervisorId,
        'trackingUpdatedByName': supervisorName,
        'trackingUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // توثيق العملية في سجل الأمان
      await _logTrackingToggle({
        'action': enabled
            ? 'enable_delegate_tracking'
            : 'disable_delegate_tracking',
        'type': 'geofence_tracking_toggle',
        'delegateId': delegateId,
        // TAS-732: the rules require the signed-in user here.
        'supervisorId': _signedInUid() ?? supervisorId,
        'supervisorName': supervisorName,
        'enabled': enabled,
        ...trackingAuditScope(scopeCompanyUID, scopeOrganizationUID),
      });
    } catch (e) {
      debugPrint('Error toggling tracking: $e');
      rethrow;
    }
  }

  /// TAS-716: the supervisor's «request location» button. Asks the
  /// delegate's phone (which listens to this doc during the shift) to send
  /// its real location now. Writes the request only: never a point, a
  /// breadcrumb, the status, `lastUpdated`, `isOnline` or the last location,
  /// so a phone that is off still shows as stale.
  ///
  /// An update, so a delegate without a tracking doc gets nothing created;
  /// the server must confirm within [timeout] (offline the write would only
  /// be queued).
  Future<PingRequestResult> requestDelegatePing({
    required String delegateId,
    required String requestedBy,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      await _trackingCollection
          .doc(delegateId)
          .update({
            'pingRequestedAt': FieldValue.serverTimestamp(),
            'pingRequestedBy': _signedInUid() ?? requestedBy,
          })
          .timeout(timeout);
      return PingRequestResult.sent;
    } catch (e) {
      debugPrint('ping request failed: $e');
      return pingRequestResultForError(e);
    }
  }

  /// TAS-716: true once the server copy of the delegate's doc has a
  /// `lastUpdated` after its `pingRequestedAt` (the phone sent a point after
  /// the request), false after [timeout]. Cached snapshots and a request
  /// still pending its server time never count.
  Future<bool> waitForPingAnswer({
    required String delegateId,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    try {
      await _trackingCollection
          .doc(delegateId)
          .snapshots(includeMetadataChanges: true)
          .firstWhere((snap) {
            if (snap.metadata.isFromCache || snap.metadata.hasPendingWrites) {
              return false;
            }
            final data = snap.data();
            final requested = data?['pingRequestedAt'];
            final updated = data?['lastUpdated'];
            return requested is Timestamp &&
                updated is Timestamp &&
                updated.toDate().isAfter(requested.toDate());
          })
          .timeout(timeout);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 2.1 تفعيل / إلغاء تتبع جماعي لجميع المناديب بنقرة واحدة (Bulk Toggle)
  Future<void> bulkToggleTracking({
    required List<String> delegateIds,
    required bool enabled,
    required String supervisorId,
    required String supervisorName,
    String scopeCompanyUID = '',
    String scopeOrganizationUID = '',
  }) async {
    if (delegateIds.isEmpty) return;
    try {
      final batch = _firestore.batch();
      for (final id in delegateIds) {
        final docRef = _trackingCollection.doc(id);
        batch.set(docRef, {
          'isTrackingEnabled': enabled,
          'trackingUpdatedBy': _signedInUid() ?? supervisorId,
          'trackingUpdatedByName': supervisorName,
          'trackingUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      await batch.commit();

      await _logTrackingToggle({
        'action': enabled
            ? 'bulk_enable_delegate_tracking'
            : 'bulk_disable_delegate_tracking',
        'type': 'geofence_tracking_bulk_toggle',
        'delegateCount': delegateIds.length,
        // TAS-732: the rules require the signed-in user here.
        'supervisorId': _signedInUid() ?? supervisorId,
        'supervisorName': supervisorName,
        'enabled': enabled,
        ...trackingAuditScope(scopeCompanyUID, scopeOrganizationUID),
      });
    } catch (e) {
      debugPrint('Error in bulkToggleTracking: $e');
      rethrow;
    }
  }

  /// TAS-732: the toggle is done once the tracking write succeeded. The
  /// audit log follows; if the rules refuse it (an older scope, a role the
  /// log rule does not know) it is logged here, never reported as a failed
  /// toggle.
  Future<void> _logTrackingToggle(Map<String, dynamic> entry) async {
    try {
      await _auditLogsCollection.add({
        ...entry,
        'timestamp': FieldValue.serverTimestamp(),
        'createdAt': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('tracking toggle audit log failed: $e');
    }
  }

  /// 2.2 TAS-529: المشرف بيشيل علامة الموقع الوهمي بعد ما يراجعها
  /// (super admin, HR, company admin; the rules deny the delegate and an
  /// organization admin). The flag comes back on the next fake reading.
  Future<void> clearMockLocationFlag({
    required String delegateId,
    required String supervisorId,
    required String supervisorName,
    String scopeCompanyUID = '',
    String scopeOrganizationUID = '',
  }) async {
    try {
      // update(), never a merge-set: a deleted doc is not made again with
      // only these fields (it fails with not-found instead).
      await _trackingCollection.doc(delegateId).update({
        'isMockLocationDetected': false,
        'mockClearedBy': supervisorId,
        'mockClearedByName': supervisorName,
        'mockClearedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error clearing mock location flag: $e');
      rethrow;
    }

    // TAS-753: the flag is cleared at this point. The audit entry carries
    // the caller's scope (the rules let company staff create one only with
    // their own companyUID), and a refused entry is not shown as a failure.
    final companyUID = scopeCompanyUID.trim();
    final organizationUID = scopeOrganizationUID.trim();
    try {
      await _auditLogsCollection.add({
        'action': 'clear_mock_location_flag',
        'type': 'mock_location_review',
        'delegateId': delegateId,
        'supervisorId': supervisorId,
        'supervisorName': supervisorName,
        if (companyUID.isNotEmpty) 'companyUID': companyUID,
        if (organizationUID.isNotEmpty) 'organizationUID': organizationUID,
        'timestamp': FieldValue.serverTimestamp(),
        'createdAt': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Clear mock flag audit log not written: $e');
    }
  }

  /// 3. تهيئة أو تحديث جلسة التتبع عند تسجيل الحضور
  Future<void> initializeTrackingSession({
    required String delegateId,
    required String delegateName,
    required String delegatePhone,
    String? avatarUrl,
    required String companyId,
    required String organizationId,
    required String branchId,
    required String branchName,
    required double branchLat,
    required double branchLng,
    required double geofenceRadius,
    required double currentLat,
    required double currentLng,
    DateTime? checkInTime,
    double? speed,
    int? batteryLevel,
    bool? isMoving,
  }) async {
    try {
      final distance = Geolocator.distanceBetween(
        currentLat,
        currentLng,
        branchLat,
        branchLng,
      );

      final isInside = distance <= (geofenceRadius + 50.0);

      final docRef = _trackingCollection.doc(delegateId);
      final effectiveCheckIn = checkInTime ?? DateTime.now();
      // TAS-529: the staff screen fills sessions for today's check-ins. It
      // creates a missing doc (tracking on, no fake-GPS flag), refreshes a
      // doc left from an older shift, and leaves today's session alone. It
      // never writes the supervisor's switch or the fake-GPS flag of an
      // existing doc, so opening the screen cannot undo a pause or clear the
      // flag. A transaction so a delegate check-in in between is not lost.
      final outcome = await _firestore.runTransaction<TrackingSessionSeed>((
        tx,
      ) async {
        final snap = await tx.get(docRef);
        final existing = snap.data();
        final seed = trackingSessionSeedFor(existing, effectiveCheckIn);
        final existingAvatar = existing?['avatarUrl']?.toString();
        final effectiveAvatar = (avatarUrl != null && avatarUrl.isNotEmpty)
            ? avatarUrl
            : (existingAvatar != null && existingAvatar.isNotEmpty
                  ? existingAvatar
                  : null);
        final display = <String, dynamic>{
          'delegateName': delegateName,
          'delegatePhone': delegatePhone,
          'avatarUrl': ?effectiveAvatar,
        };
        // An existing doc is changed with update(), never a set: only the
        // listed keys change, whatever the backend does with merge options.
        if (seed == TrackingSessionSeed.keep) {
          tx.update(docRef, display);
          return seed;
        }

        final session = DelegateTrackingSessionModel(
          delegateId: delegateId,
          delegateName: delegateName,
          delegatePhone: delegatePhone,
          avatarUrl: effectiveAvatar,
          companyId: companyId,
          organizationId: organizationId,
          branchId: branchId,
          branchName: branchName,
          branchLat: branchLat,
          branchLng: branchLng,
          geofenceRadius: geofenceRadius,
          isTrackingEnabled: true,
          currentStatus: isInside
              ? TrackingStatus.insideZone
              : TrackingStatus.outsideZone,
          currentDistanceMeters: distance,
          lastLatitude: currentLat,
          lastLongitude: currentLng,
          lastUpdated: DateTime.now(),
          checkInTime: effectiveCheckIn,
          isOnline: true,
          isMockLocationDetected: false,
          offlineBreadcrumbsCount: 0,
          speed: speed ?? 0.0,
          batteryLevel: batteryLevel,
          isMoving: isMoving ?? false,
        );
        final fields = <String, dynamic>{
          ...session.toJson(),
          'companyId': companyId,
          'companyUID': companyId,
          'organizationId': organizationId,
          'organizationUID': organizationId,
          'checkOutTime': FieldValue.delete(),
        };
        if (seed == TrackingSessionSeed.refresh) {
          // The supervisor's pause lasts until the supervisor resumes it
          // (user decision 6 Dec 2026, TAS-707), and the fake-GPS flag stays
          // until a supervisor clears it.
          fields
            ..remove('isTrackingEnabled')
            ..remove('isMockLocationDetected');
        }
        if (snap.exists) {
          tx.update(docRef, fields);
        } else {
          fields.remove('checkOutTime');
          tx.set(docRef, fields);
        }
        return seed;
      });
      if (outcome == TrackingSessionSeed.keep) return;

      // تسجيل أول نقطة مسار (First Breadcrumb)
      try {
        await _trackingCollection
            .doc(delegateId)
            .collection('breadcrumbs')
            .add({
              'latitude': currentLat,
              'longitude': currentLng,
              'timestamp': FieldValue.serverTimestamp(),
              'speed': speed ?? 0.0,
              'batteryLevel': ?batteryLevel,
              'distanceMeters': distance,
              'isInside': isInside,
            });
      } catch (e, st) {
        debugPrint(
          'DelegateTrackingService: failed writing first breadcrumb: $e\n$st',
        );
      }
    } catch (e, st) {
      debugPrint(
        'DelegateTrackingService: error initializing session: $e\n$st',
      );
    }
  }

  /// 4. فحص موقع المندوب وتحديث النطاق الجغرافي مع التيليميتري الحية ومسار الحركة
  Future<void> updateLocationAndCheckGeofence({
    required String delegateId,
    required double currentLat,
    required double currentLng,
    double? speed,
    int? batteryLevel,
    bool? isMoving,
    bool isMocked = false,
    DateTime? shiftCheckInTime,
    bool docHeld = false,
  }) async {
    final ref = _trackingCollection.doc(delegateId);

    // First read: from the cache when offline. Gives the distance for the
    // breadcrumb, which is saved whatever happens to the status write.
    final DelegateTrackingSessionModel cached;
    final bool cachedOtherShift;
    try {
      final doc = await ref.get();
      if (!doc.exists) return;
      cached = DelegateTrackingSessionModel.fromFirestore(doc);
      // TAS-783: [docHeld] the engine knows the doc is not this shift's.
      cachedOtherShift =
          docHeld || docOnOtherShift(doc.data() ?? const {}, shiftCheckInTime);
    } catch (e) {
      debugPrint('Error updating location and checking geofence: $e');
      return;
    }
    final cachedDistance = Geolocator.distanceBetween(
      currentLat,
      currentLng,
      cached.branchLat,
      cached.branchLng,
    );

    // TAS-714: the status is read again and written in one transaction, so
    // a check-out that lands between the two reads is never overwritten.
    // A transaction needs the server: offline it fails, the status waits
    // for the first online point, and no alert is sent.
    _PointStatusWrite? written;
    try {
      await debugBeforeStatusTransaction?.call();
      // A short timeout: on a weak network the point's breadcrumb waits for
      // this, and the next point comes about 25 seconds later.
      written = await _firestore.runTransaction((tx) async {
        final fresh = await tx.get(ref);
        final data = fresh.data();
        if (!fresh.exists || data == null) return null;
        final session = DelegateTrackingSessionModel.fromFirestore(fresh);
        // TAS-783: the engine holds this doc as another shift's (its sync
        // could not read the server's check-in time): like TAS-773 below.
        if (docHeld) {
          return _PointStatusWrite.shiftClosed(
            trackingEnabled: session.isTrackingEnabled,
            otherShift: true,
          );
        }
        // TAS-714: this shift is already checked out on the server, so the
        // point was taken before the check-out and arrived after it. It is
        // still kept as a breadcrumb unless tracking is turned off.
        if (shiftClosedOnServer(data, shiftCheckInTime)) {
          return _PointStatusWrite.shiftClosed(
            trackingEnabled: session.isTrackingEnabled,
          );
        }
        // TAS-773: the doc still holds another shift (an offline check-in
        // not sent yet), so its branch is not this shift's: no status and no
        // alert. The point is kept as a breadcrumb.
        if (docOnOtherShift(data, shiftCheckInTime)) {
          return _PointStatusWrite.shiftClosed(
            trackingEnabled: session.isTrackingEnabled,
            otherShift: true,
          );
        }
        final write = _statusWriteFor(
          session: session,
          currentLat: currentLat,
          currentLng: currentLng,
          speed: speed,
          batteryLevel: batteryLevel,
          isMoving: isMoving,
          isMocked: isMocked,
        );
        tx.update(ref, write.fields);
        return write;
      }, timeout: statusTransactionTimeout);
    } catch (e) {
      debugPrint('Tracking status not written (offline or contended): $e');
    }

    // Alerts and audit logs only after the transaction committed: its
    // handler can run up to five times.
    if (written != null && !written.shiftClosed) {
      await _sendAlertsFor(written, currentLat, currentLng);
    }

    // The status-only path (tracking turned off) never kept breadcrumbs.
    final trackingEnabled =
        written?.trackingEnabled ?? cached.isTrackingEnabled;
    if (!trackingEnabled) return;

    // TAS-773: on another shift's doc the distance would be to the wrong
    // branch, so the breadcrumb has the position only.
    final otherShift = written?.otherShift ?? cachedOtherShift;

    // تسجيل نقطة مسار في سجل التحركات (Breadcrumb trail)
    // TAS-714: its own try, and `add` is kept offline and sent later.
    try {
      await ref.collection('breadcrumbs').add({
        'latitude': currentLat,
        'longitude': currentLng,
        'timestamp': FieldValue.serverTimestamp(),
        'speed': speed ?? 0.0,
        'batteryLevel': ?batteryLevel,
        if (!otherShift) 'distanceMeters': written?.distance ?? cachedDistance,
        if (!otherShift)
          'isInside':
              written?.isInside ??
              cachedDistance <= cached.geofenceRadius + 50.0,
        // TAS-364: the phone's own flag on every point (real detection: TAS-372).
        if (isMocked) 'isMocked': true,
      });
    } catch (err) {
      debugPrint('Error recording breadcrumb: $err');
    }
  }

  /// TAS-714: test hook, runs right before the status transaction (to
  /// write a check-out in between, or to throw like an offline phone).
  @visibleForTesting
  Future<void> Function()? debugBeforeStatusTransaction;

  /// TAS-714: how long a point waits for its status transaction.
  static const statusTransactionTimeout = Duration(seconds: 10);

  /// The status fields for one point and the alerts they call for, from
  /// the session read inside the transaction. Writes nothing itself.
  _PointStatusWrite _statusWriteFor({
    required DelegateTrackingSessionModel session,
    required double currentLat,
    required double currentLng,
    double? speed,
    int? batteryLevel,
    bool? isMoving,
    required bool isMocked,
  }) {
    // رصد مكافحة برامج الـ Fake GPS والمواقع الوهمية
    // TAS-529: a flag left from an older shift is marked again, so the
    // supervisor is told once per shift. The delegate can raise it only.
    // The session is read inside the transaction (server, never the offline
    // cache), so a pending `mockDetectedAt` is never seen as missing.
    final mockAlert = isMocked && shouldMarkMockLocation(session);
    final Map<String, dynamic> mockFields = {
      if (mockAlert) 'isMockLocationDetected': true,
      if (mockAlert) 'mockDetectedAt': FieldValue.serverTimestamp(),
    };

    if (!session.isTrackingEnabled) {
      return _PointStatusWrite(
        session: session,
        trackingEnabled: false,
        fields: {
          ...mockFields,
          'lastLatitude': currentLat,
          'lastLongitude': currentLng,
          'speed': ?speed,
          'batteryLevel': ?batteryLevel,
          'isMoving': ?isMoving,
          'lastUpdated': FieldValue.serverTimestamp(),
          'isOnline': true,
        },
      );
    }

    final distance = Geolocator.distanceBetween(
      currentLat,
      currentLng,
      session.branchLat,
      session.branchLng,
    );

    final allowedThreshold = session.geofenceRadius + 50.0;
    final bool isNowInside = distance <= allowedThreshold;

    final bool wasOutside = session.currentStatus == TrackingStatus.outsideZone;

    final now = DateTime.now();
    final timeStr = DateFormat('hh:mm a', 'ar').format(now);

    // سيناريو 1: خارج النطاق مع فترة سماح ذكية 3 دقائق لمنع الإنذارات المزعجة
    if (!isNowInside) {
      DateTime firstExit = session.firstExitedAt ?? now;
      final bool isFirstRecordedExit = session.firstExitedAt == null;
      final elapsedSeconds = now.difference(firstExit).inSeconds;

      final bool gracePeriodExceeded = elapsedSeconds >= 180; // 3 دقائق
      final bool shouldNotifyBreach =
          gracePeriodExceeded &&
          (session.lastBreachAt == null ||
              now.difference(session.lastBreachAt!).inMinutes >= 15);

      final breachMeters = (distance - session.geofenceRadius).toInt();

      return _PointStatusWrite(
        session: session,
        distance: distance,
        isInside: false,
        breach: shouldNotifyBreach,
        breachMeters: breachMeters,
        elapsedSeconds: elapsedSeconds,
        timeStr: timeStr,
        fields: {
          ...mockFields,
          'currentStatus': 'outside',
          'currentDistanceMeters': distance,
          'lastLatitude': currentLat,
          'lastLongitude': currentLng,
          'speed': ?speed,
          'batteryLevel': ?batteryLevel,
          'isMoving': ?isMoving,
          'lastUpdated': FieldValue.serverTimestamp(),
          if (isFirstRecordedExit)
            'firstExitedAt': FieldValue.serverTimestamp(),
          if (shouldNotifyBreach) 'lastBreachAt': FieldValue.serverTimestamp(),
          'isOnline': true,
        },
      );
    }
    // سيناريو 2: عودة المندوب لنطاق الفرع (إلغاء فترة السماح والإنذار)
    if (wasOutside || session.firstExitedAt != null) {
      final bool hadConfirmedBreach =
          session.lastBreachAt != null && wasOutside;
      return _PointStatusWrite(
        session: session,
        distance: distance,
        isInside: true,
        returned: hadConfirmedBreach,
        timeStr: timeStr,
        fields: {
          ...mockFields,
          'currentStatus': 'inside',
          'currentDistanceMeters': distance,
          'lastLatitude': currentLat,
          'lastLongitude': currentLng,
          'speed': ?speed,
          'batteryLevel': ?batteryLevel,
          'isMoving': ?isMoving,
          'lastUpdated': FieldValue.serverTimestamp(),
          'firstExitedAt': FieldValue.delete(),
          'isOnline': true,
        },
      );
    }
    // سيناريو 3: التحديث العادي وهو داخل النطاق
    return _PointStatusWrite(
      session: session,
      distance: distance,
      isInside: true,
      fields: {
        ...mockFields,
        'currentDistanceMeters': distance,
        'lastLatitude': currentLat,
        'lastLongitude': currentLng,
        'speed': ?speed,
        'batteryLevel': ?batteryLevel,
        'isMoving': ?isMoving,
        'lastUpdated': FieldValue.serverTimestamp(),
        'isOnline': true,
        'currentStatus': 'inside',
      },
    );
  }

  Future<void> _sendAlertsFor(
    _PointStatusWrite w,
    double currentLat,
    double currentLng,
  ) async {
    final session = w.session!;
    // TAS-713: the fake-GPS alert and its audit log are sent by the server
    // (onDelegateTrackingWritten) when the flag write lands, so the flag,
    // the alert and the audit always go together. The phone only raises
    // the flag.

    // إرسال الإشعار فقط إذا استمر الخروج وتجاوز فترة السماح (3 دقائق)
    if (w.breach) {
      await _sendGeofenceNotification(
        title: '⚠️ تنبيه خروج مؤكد عن نطاق الفرع',
        body:
            'المندوب ${session.delegateName} تجاوز نطاق فرع (${BranchDisplayCache.instance.displayName(session.branchName)}) بـ ${w.breachMeters} متر ومستمر خارج النطاق منذ ${w.timeStr}.',
        type: 'geofence_breach',
        session: session,
        breachDistance: w.breachMeters,
      );

      await _addAuditLog(session, {
        'action': 'confirmed_geofence_breach_after_grace',
        'type': 'geofence_violation',
        'delegateName': session.delegateName,
        'delegatePhone': session.delegatePhone,
        'branchName': session.branchName,
        'geofenceRadius': session.geofenceRadius,
        'breachDistanceMeters': w.breachMeters,
        'totalDistanceMeters': w.distance,
        'latitude': currentLat,
        'longitude': currentLng,
        'gracePeriodSeconds': w.elapsedSeconds,
        'timestamp': FieldValue.serverTimestamp(),
        'timeString': w.timeStr,
      });
    }

    if (w.returned) {
      await _sendGeofenceNotification(
        title: '🟢 عودة المندوب لنطاق الفرع',
        body:
            'عاد المندوب ${session.delegateName} إلى داخل نطاق فرع (${BranchDisplayCache.instance.displayName(session.branchName)}) في تمام الساعة ${w.timeStr}.',
        type: 'geofence_return',
        session: session,
        breachDistance: 0,
      );
    }
  }

  /// 4.1 البث المباشر لمسار المندوب (Breadcrumb Trail) لرسم خط السير على الخريطة
  Stream<List<TrackingBreadcrumb>> streamBreadcrumbs({
    required String delegateId,
    int limit = 200,
  }) {
    // TAS-82: newest [limit] points, returned oldest→newest for drawing the
    // trail. Ascending + limit returned the *first* points of the day, so the
    // map showed where the delegate started, not where they are now.
    return _trackingCollection
        .doc(delegateId)
        .collection('breadcrumbs')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => latestBreadcrumbsInOrder(
            snap.docs
                .map((doc) => TrackingBreadcrumbModel.fromFirestore(doc))
                .toList(),
          ),
        );
  }

  /// 4.2 جلب مسار تحرك المندوب لليوم
  Future<List<TrackingBreadcrumb>> getTodayBreadcrumbs({
    required String delegateId,
    int limit = 300,
  }) async {
    try {
      // TAS-82: newest [limit] points, oldest→newest (see streamBreadcrumbs).
      final snap = await _trackingCollection
          .doc(delegateId)
          .collection('breadcrumbs')
          .orderBy('timestamp', descending: true)
          .limit(limit)
          .get();

      return latestBreadcrumbsInOrder(
        snap.docs
            .map((doc) => TrackingBreadcrumbModel.fromFirestore(doc))
            .toList(),
      );
    } catch (e) {
      debugPrint('Error fetching breadcrumbs: $e');
      return [];
    }
  }

  /// 4.3 محاكاة وتوليد مسار تحرك ميداني حي للمندوب (لأغراض المعاينة والاختبار على لوحة الويب)
  Future<void> simulateDelegateMovement({
    required String delegateId,
    required double baseLat,
    required double baseLng,
    int? batteryLevel,
    double? speed,
  }) async {
    try {
      final now = DateTime.now();
      final batch = _firestore.batch();
      final crumbsRef = _trackingCollection
          .doc(delegateId)
          .collection('breadcrumbs');

      // مسار تحرك واقعي مكون من 6 نقاط متتالية تنطلق من الفرع إلى الشارع الرئيسي
      final offsets = [
        {
          'dLat': 0.0000,
          'dLng': 0.0000,
          'speed': 0.0,
          'battery': 88,
          'dist': 0.0,
          'inside': true,
        },
        {
          'dLat': 0.0008,
          'dLng': 0.0006,
          'speed': 12.5,
          'battery': 87,
          'dist': 95.0,
          'inside': true,
        },
        {
          'dLat': 0.0021,
          'dLng': 0.0016,
          'speed': 24.0,
          'battery': 86,
          'dist': 260.0,
          'inside': false,
        },
        {
          'dLat': 0.0039,
          'dLng': 0.0031,
          'speed': 32.5,
          'battery': 85,
          'dist': 510.0,
          'inside': false,
        },
        {
          'dLat': 0.0055,
          'dLng': 0.0048,
          'speed': 28.0,
          'battery': 84,
          'dist': 780.0,
          'inside': false,
        },
        {
          'dLat': 0.0072,
          'dLng': 0.0065,
          'speed': 19.5,
          'battery': 83,
          'dist': 1120.0,
          'inside': false,
        },
      ];

      for (int i = 0; i < offsets.length; i++) {
        final off = offsets[i];
        final pointLat = baseLat + (off['dLat'] as double);
        final pointLng = baseLng + (off['dLng'] as double);
        final pointTime = now.subtract(
          Duration(minutes: (offsets.length - 1 - i) * 3),
        );

        final crumbDoc = crumbsRef.doc();
        batch.set(crumbDoc, {
          'latitude': pointLat,
          'longitude': pointLng,
          'timestamp': Timestamp.fromDate(pointTime),
          'speed': off['speed'],
          'batteryLevel': off['battery'],
          'distanceMeters': off['dist'],
          'isInside': off['inside'],
        });
      }

      final lastOff = offsets.last;
      final currentLat = baseLat + (lastOff['dLat'] as double);
      final currentLng = baseLng + (lastOff['dLng'] as double);

      final sessionDocRef = _trackingCollection.doc(delegateId);
      batch.update(sessionDocRef, {
        'lastLatitude': currentLat,
        'lastLongitude': currentLng,
        'speed': speed ?? (lastOff['speed'] as double),
        'batteryLevel': batteryLevel ?? (lastOff['battery'] as int),
        'isMoving': true,
        'currentStatus': 'outside',
        'currentDistanceMeters': lastOff['dist'],
        'lastUpdated': FieldValue.serverTimestamp(),
        'isOnline': true,
      });

      await batch.commit();
    } catch (e) {
      debugPrint('Error simulating delegate movement: $e');
    }
  }

  /// 5. معالجة حالة انقطاع الاتصال (Offline) دون إرسال إنذار كاذب
  Future<void> markDelegateOffline(String delegateId) async {
    try {
      await _trackingCollection.doc(delegateId).update({
        'isOnline': false,
        'currentStatus': 'offline',
        'lastOfflineAt': FieldValue.serverTimestamp(),
      });
    } catch (e, st) {
      debugPrint(
        'DelegateTrackingService: failed marking delegate offline: $e\n$st',
      );
    }
  }

  /// 6. تخزين مسارات الـ GPS محلياً أثناء انقطاع الإنترنت (Offline Breadcrumbs)
  Future<void> recordOfflineBreadcrumbLocally({
    required String delegateId,
    required double lat,
    required double lng,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'offline_tracking_crumbs_$delegateId';
      final existing = prefs.getStringList(key) ?? [];
      final item = '${DateTime.now().toIso8601String()},$lat,$lng';
      existing.add(item);
      // الاحتفاظ بآخر 100 نقطة فقط
      if (existing.length > 100) {
        existing.removeRange(0, existing.length - 100);
      }
      await prefs.setStringList(key, existing);
    } catch (e, st) {
      debugPrint(
        'DelegateTrackingService: failed recording offline breadcrumb: $e\n$st',
      );
    }
  }

  /// 7. مزامنة البيانات والمسار المسجل أثناء انقطاع النت فور استعادة الاتصال
  Future<void> syncOfflineBreadcrumbsOnReconnect({
    required String delegateId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'offline_tracking_crumbs_$delegateId';
      final crumbs = prefs.getStringList(key);
      if (crumbs == null || crumbs.isEmpty) return;

      final doc = await _trackingCollection.doc(delegateId).get();
      if (!doc.exists) return;

      final session = DelegateTrackingSessionModel.fromFirestore(doc);
      final allowedThreshold = session.geofenceRadius + 50.0;

      bool breachOccurredWhileOffline = false;
      DateTime? firstBreachTime;
      double maxBreachDistance = 0.0;

      for (final crumb in crumbs) {
        final parts = crumb.split(',');
        if (parts.length >= 3) {
          final time = DateTime.tryParse(parts[0]);
          final lat = double.tryParse(parts[1]);
          final lng = double.tryParse(parts[2]);
          if (lat != null && lng != null) {
            final dist = Geolocator.distanceBetween(
              lat,
              lng,
              session.branchLat,
              session.branchLng,
            );
            if (dist > allowedThreshold) {
              breachOccurredWhileOffline = true;
              firstBreachTime ??= time;
              if (dist > maxBreachDistance) maxBreachDistance = dist;
            }
          }
        }
      }

      // مسح الكاش المحلي بعد الفحص
      await prefs.remove(key);

      // إذا حدث خروج فعلي أثناء فترة الأوفلاين، نبلغ المشرف بتوثيق دقيق
      if (breachOccurredWhileOffline && session.isTrackingEnabled) {
        final breachTimeStr = firstBreachTime != null
            ? DateFormat('hh:mm a', 'ar').format(firstBreachTime)
            : 'أثناء انقطاع الاتصال';

        await _sendGeofenceNotification(
          title: '⚠️ تنبيه خروج موثق (أثناء انقطاع الاتصال)',
          body:
              'تم رصد مغادرة المندوب ${session.delegateName} لنطاق فرع (${BranchDisplayCache.instance.displayName(session.branchName)}) أثناء انقطاع النت (وقت الخروج: $breachTimeStr).',
          type: 'geofence_breach_offline_sync',
          session: session,
          breachDistance: (maxBreachDistance - session.geofenceRadius).toInt(),
        );
      }
    } catch (e) {
      debugPrint('Error syncing offline breadcrumbs: $e');
    }
  }

  /// 8. إرسال إشعار للمشرفين في مجموعة notifications
  Future<void> _sendGeofenceNotification({
    required String title,
    required String body,
    required String type,
    required DelegateTrackingSession session,
    required int breachDistance,
  }) async {
    try {
      // TAS-71: a delegate cannot list `users` under the rules, so the
      // per-supervisor fan-out is gone. One `supervisor_<companyUID>`
      // broadcast is what the supervisor inbox reads; the create rule needs
      // `createdBy` == auth uid and the delegate's own company.
      if (session.companyId.isEmpty) {
        debugPrint('geofence alert skipped ($type): session has no company');
        return;
      }

      await _notificationsCollection.add({
        'title': title,
        'body': body,
        'type': type,
        'delegateUid': 'supervisor_${session.companyId}',
        'createdBy': _writerUid(session),
        'companyId': session.companyId,
        'companyUID': session.companyId,
        'organizationId': session.organizationId,
        'organizationUID': session.organizationId,
        'targetDelegateId': session.delegateId,
        'targetDelegateName': session.delegateName,
        'targetDelegatePhone': session.delegatePhone,
        'branchName': session.branchName,
        'breachDistanceMeters': breachDistance,
        'isRead': false,
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
        'deletedBy': <String>[],
      });
    } catch (e) {
      debugPrint('Error sending geofence notification: $e');
    }
  }

  /// TAS-740: the company of an attendance record (`companyId`, then
  /// `companyUID`, then [fallback]); empty when none.
  static String attendanceCompanyId(
    Map<String, dynamic> data, {
    String? fallback,
  }) {
    for (final key in const ['companyId', 'companyUID']) {
      final v = (data[key] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return (fallback ?? '').trim();
  }

  /// TAS-740: company id → IANA zone for [records]. Every company is
  /// Africa/Cairo when [zoneOf] is null, or for one whose read fails.
  @visibleForTesting
  static Future<Map<String, String>> attendanceCompanyZones(
    Iterable<Map<String, dynamic>> records, {
    String? fallbackCompanyId,
    Future<String> Function(String companyId)? zoneOf,
  }) async {
    final ids = {
      for (final r in records)
        attendanceCompanyId(r, fallback: fallbackCompanyId),
    }..remove('');
    final zones = <String, String>{};
    for (final id in ids) {
      var zone = CompanyClock.cairoZone;
      if (zoneOf != null) {
        try {
          zone = await zoneOf(id);
        } catch (_) {}
      }
      zones[id] = zone;
    }
    return zones;
  }

  /// 9. مزامنة الحاضرين اليوم تلقائياً إلى جلسات التتبع
  ///
  /// TAS-740: «today» is the calendar day of each record's company
  /// ([zoneOf], e.g. `CompanyTimeZoneCache.resolve`); Africa/Cairo when
  /// [zoneOf] is not given or fails.
  Future<void> populateTodayAttendanceToTracking({
    required String? companyId,
    required String? organizationId,
    Future<String> Function(String companyId)? zoneOf,
  }) async {
    try {
      CairoClock.ensureInitialized();
      final nowUtc = DateTime.now().toUtc();

      // جلب الفروع للحصول على إحداثياتها ونصف قطر الزون
      final branchesSnap = await _firestore.collection('branches').get();
      final Map<String, Map<String, dynamic>> branchesByName = {};
      for (final doc in branchesSnap.docs) {
        final data = doc.data();
        final name = (data['branchName'] ?? data['name'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        if (name.isNotEmpty) {
          branchesByName[name] = {...data, 'id': doc.id};
        }
      }

      // جلب سجلات الحضور المعتمدة لليوم
      List<QueryDocumentSnapshot<Map<String, dynamic>>> attendanceDocs = [];
      if (companyId != null && companyId.isNotEmpty) {
        final snap = await _firestore
            .collection(kAttendanceCollection)
            .where('companyId', isEqualTo: companyId)
            .get();
        attendanceDocs = snap.docs;
        if (attendanceDocs.isEmpty) {
          final snapUid = await _firestore
              .collection(kAttendanceCollection)
              .where('companyUID', isEqualTo: companyId)
              .get();
          attendanceDocs = snapUid.docs;
        }
      } else if (organizationId != null && organizationId.isNotEmpty) {
        final snap = await _firestore
            .collection(kAttendanceCollection)
            .where('organizationId', isEqualTo: organizationId)
            .get();
        attendanceDocs = snap.docs;
        if (attendanceDocs.isEmpty) {
          final snapOrgUid = await _firestore
              .collection(kAttendanceCollection)
              .where('organizationUID', isEqualTo: organizationId)
              .get();
          attendanceDocs = snapOrgUid.docs;
        }
      } else {
        final snap = await _firestore.collection(kAttendanceCollection).get();
        attendanceDocs = snap.docs;
      }

      // TAS-740: the zone of every company in these records, read once.
      final zones = await attendanceCompanyZones(
        attendanceDocs.map((d) => d.data()),
        fallbackCompanyId: companyId,
        zoneOf: zoneOf,
      );

      // تجميع أحدث تسجيل حضور اليوم لكل مندوب مع تتبع الانصرافات
      final Map<String, Map<String, dynamic>> latestCheckIns = {};
      final Map<String, DateTime> latestCheckOuts = {};

      for (final doc in attendanceDocs) {
        final data = doc.data();
        final type = (data['type'] ?? '').toString();
        final delegateId = (data['delegateId'] ?? data['userId'] ?? '')
            .toString()
            .trim();
        if (delegateId.isEmpty) continue;

        DateTime? logTime;
        final ts = data['timestamp'];
        if (ts is Timestamp) {
          logTime = ts.toDate();
        } else if (data['realTimestamp'] != null) {
          logTime = DateTime.tryParse(data['realTimestamp'].toString());
        } else if (data['createdAt'] != null) {
          logTime = DateTime.tryParse(data['createdAt'].toString());
        }

        if (logTime != null &&
            !CompanyClock.isSameCalendarDay(
              logTime,
              nowUtc,
              zones[attendanceCompanyId(data, fallback: companyId)] ??
                  CompanyClock.cairoZone,
            )) {
          continue;
        }

        if (type == 'check_out') {
          if (logTime != null) {
            final prevOut = latestCheckOuts[delegateId];
            if (prevOut == null || logTime.isAfter(prevOut)) {
              latestCheckOuts[delegateId] = logTime;
            }
          }
        } else if (type.isEmpty || type == 'check_in') {
          final existing = latestCheckIns[delegateId];
          if (existing == null) {
            latestCheckIns[delegateId] = data;
          } else {
            final existingTs = existing['timestamp'] is Timestamp
                ? (existing['timestamp'] as Timestamp).toDate()
                : null;
            if (logTime != null &&
                (existingTs == null || logTime.isAfter(existingTs))) {
              latestCheckIns[delegateId] = data;
            }
          }
        }
      }

      for (final entry in latestCheckIns.entries) {
        final delegateId = entry.key;
        final data = entry.value;

        final branchName = (data['branchName'] ?? '').toString().trim();
        final branchData = branchesByName[branchName.toLowerCase()] ?? {};

        // استخراج إحداثيات الموقع المسجل
        double? currentLat;
        double? currentLng;
        if (data['location'] is Map) {
          final loc = data['location'] as Map;
          currentLat =
              (loc['latitude'] as num?)?.toDouble() ??
              double.tryParse(loc['latitude']?.toString() ?? '');
          currentLng =
              (loc['longitude'] as num?)?.toDouble() ??
              double.tryParse(loc['longitude']?.toString() ?? '');
        }
        currentLat ??=
            (data['latitude'] as num?)?.toDouble() ??
            double.tryParse(data['latitude']?.toString() ?? '');
        currentLng ??=
            (data['longitude'] as num?)?.toDouble() ??
            double.tryParse(data['longitude']?.toString() ?? '');

        final double branchLat =
            (branchData['latitude'] as num?)?.toDouble() ??
            double.tryParse(branchData['latitude']?.toString() ?? '') ??
            (currentLat ?? 0.0);
        final double branchLng =
            (branchData['longitude'] as num?)?.toDouble() ??
            double.tryParse(branchData['longitude']?.toString() ?? '') ??
            (currentLng ?? 0.0);
        final double geofenceRadius =
            (branchData['geofenceRadius'] as num?)?.toDouble() ??
            double.tryParse(branchData['geofenceRadius']?.toString() ?? '') ??
            100.0;

        currentLat ??= branchLat;
        currentLng ??= branchLng;

        // جلب بيانات المندوب للاسم ورقم الهاتف والصورة
        String name = (data['delegateName'] ?? data['userName'] ?? '')
            .toString()
            .trim();
        String phone = (data['delegatePhone'] ?? data['userPhone'] ?? '')
            .toString()
            .trim();
        String avatarUrl = extractPhotoUrl(data);

        if (name.isEmpty || phone.isEmpty || avatarUrl.isEmpty) {
          try {
            if (organizationId != null &&
                organizationId.isNotEmpty &&
                companyId != null &&
                companyId.isNotEmpty) {
              final nestedDelDoc = await _firestore
                  .collection('organizations')
                  .doc(organizationId)
                  .collection('companies')
                  .doc(companyId)
                  .collection('delegates')
                  .doc(delegateId)
                  .get();
              if (nestedDelDoc.exists) {
                final dData = nestedDelDoc.data() ?? {};
                if (name.isEmpty) {
                  final rawFull = (dData['fullName'] ?? dData['name'])
                      ?.toString()
                      .trim();
                  final combined =
                      '${dData['firstName'] ?? ''} ${dData['lastName'] ?? ''}'
                          .trim();
                  name = (rawFull != null && rawFull.isNotEmpty)
                      ? rawFull
                      : combined;
                }
                if (phone.isEmpty) {
                  phone = (dData['phoneNumber'] ?? dData['phone'] ?? '')
                      .toString()
                      .trim();
                }
                if (avatarUrl.isEmpty) {
                  avatarUrl = extractPhotoUrl(dData);
                }
              }
            }

            if (name.isEmpty || phone.isEmpty || avatarUrl.isEmpty) {
              final delDoc = await _firestore
                  .collection('delegates')
                  .doc(delegateId)
                  .get();
              if (delDoc.exists) {
                final dData = delDoc.data() ?? {};
                if (name.isEmpty) {
                  final rawFull = (dData['fullName'] ?? dData['name'])
                      ?.toString()
                      .trim();
                  final combined =
                      '${dData['firstName'] ?? ''} ${dData['lastName'] ?? ''}'
                          .trim();
                  name = (rawFull != null && rawFull.isNotEmpty)
                      ? rawFull
                      : combined;
                }
                if (phone.isEmpty) {
                  phone = (dData['phoneNumber'] ?? dData['phone'] ?? '')
                      .toString()
                      .trim();
                }
                if (avatarUrl.isEmpty) {
                  avatarUrl = extractPhotoUrl(dData);
                }
              }
            }
          } catch (e, st) {
            debugPrint(
              'DelegateTrackingService: populate nested delegate lookup failed: $e\n$st',
            );
          }

          if (name.isEmpty || phone.isEmpty || avatarUrl.isEmpty) {
            try {
              final userDoc = await _firestore
                  .collection('users')
                  .doc(delegateId)
                  .get();
              final userData = userDoc.data() ?? {};
              if (name.isEmpty) {
                name =
                    (userData['fullName'] ??
                            userData['name'] ??
                            userData['displayName'] ??
                            '')
                        .toString()
                        .trim();
              }
              if (phone.isEmpty) {
                phone = (userData['phoneNumber'] ?? userData['phone'] ?? '')
                    .toString()
                    .trim();
              }
              if (avatarUrl.isEmpty) {
                avatarUrl = extractPhotoUrl(userData);
              }
            } catch (e, st) {
              debugPrint(
                'DelegateTrackingService: populate users lookup failed: $e\n$st',
              );
            }
          }
        }
        if (name.isEmpty) name = 'مندوب';

        final checkInTs = data['timestamp'];
        final checkInTime = checkInTs is Timestamp
            ? checkInTs.toDate()
            : (checkInTs is String ? DateTime.tryParse(checkInTs) : null);

        // إذا كان المندوب قد انصرف أو انتهت ورديته (11.5 ساعة كاملة)، لا نضيفه للمتابعة الحية
        final outTime = latestCheckOuts[delegateId];
        if (checkInTime != null) {
          if (outTime != null && outTime.isAfter(checkInTime)) continue;
          if (nowUtc.difference(checkInTime.toUtc()) >=
              kAttendanceAutoCloseAfter) {
            continue;
          }
        }

        await initializeTrackingSession(
          delegateId: delegateId,
          delegateName: name,
          delegatePhone: phone,
          avatarUrl: avatarUrl.isNotEmpty ? avatarUrl : null,
          companyId: companyId ?? (data['companyId'] ?? '').toString(),
          organizationId:
              organizationId ?? (data['organizationId'] ?? '').toString(),
          branchId: (branchData['id'] ?? '').toString(),
          branchName: branchName.isNotEmpty ? branchName : 'الفرع الميداني',
          branchLat: branchLat,
          branchLng: branchLng,
          geofenceRadius: geofenceRadius,
          currentLat: currentLat,
          currentLng: currentLng,
          checkInTime: checkInTime ?? nowUtc,
        );
      }
    } catch (e, st) {
      debugPrint(
        'DelegateTrackingService: error populating today attendance: $e\n$st',
      );
    }
  }

  /// أداة استخراج رابط الصورة الشخصية للمندوب بمرونة من وثائق فايرستور
  static String extractPhotoUrl(Map<String, dynamic> data) {
    final direct =
        (data['avatarUrl'] ??
                data['photoURL'] ??
                data['photoUrl'] ??
                data['profileImageUrl'] ??
                data['personalPhotoURL'] ??
                data['personalPhotoUrl'] ??
                data['imageUrl'] ??
                data['userPhoto'])
            ?.toString()
            .trim();
    if (direct != null && direct.isNotEmpty && direct.startsWith('http')) {
      return direct;
    }
    final docs = data['documents'];
    if (docs is List) {
      for (final doc in docs) {
        if (doc is Map &&
            (doc['documentKey'] == 'personalPhoto' ||
                doc['key'] == 'personalPhoto' ||
                doc['type'] == 'personalPhoto')) {
          final url = (doc['documentURL'] ?? doc['url'] ?? doc['downloadUrl'])
              ?.toString()
              .trim();
          if (url != null && url.isNotEmpty && url.startsWith('http')) {
            return url;
          }
        }
      }
    }
    return storedPhotoPath(data);
  }
}

/// TAS-331: the delegate photo's Storage path (`profileImagePath`, or the
/// personalPhoto entry's `documentPath`) when no URL is stored; '' if none.
/// AppAvatar resolves it through the Storage rules.
String storedPhotoPath(Map<String, dynamic> data) {
  final top = data['profileImagePath'];
  if (top is String && top.trim().isNotEmpty) return top.trim();
  final docs = data['documents'];
  if (docs is List) {
    for (final doc in docs) {
      if (doc is Map && doc['documentKey'] == 'personalPhoto') {
        final p = doc['documentPath'];
        if (p is String && p.trim().isNotEmpty) return p.trim();
      }
    }
  }
  return '';
}

/// TAS-714: what one point's status transaction wrote, and the alerts it
/// calls for once it has committed.
class _PointStatusWrite {
  _PointStatusWrite({
    required DelegateTrackingSessionModel this.session,
    required this.fields,
    this.trackingEnabled = true,
    this.distance,
    this.isInside,
    this.breach = false,
    this.breachMeters = 0,
    this.elapsedSeconds = 0,
    this.returned = false,
    this.timeStr = '',
  }) : shiftClosed = false,
       otherShift = false;

  /// Nothing written: the shift is closed on the server (TAS-714), or the
  /// doc holds another shift ([otherShift], TAS-773).
  _PointStatusWrite.shiftClosed({
    required this.trackingEnabled,
    this.otherShift = false,
  }) : session = null,
       fields = const {},
       distance = null,
       isInside = null,
       breach = false,
       breachMeters = 0,
       elapsedSeconds = 0,
       returned = false,
       timeStr = '',
       shiftClosed = true;

  final DelegateTrackingSessionModel? session;
  final Map<String, dynamic> fields;
  final bool shiftClosed;
  final bool otherShift;
  final bool trackingEnabled;
  final double? distance;
  final bool? isInside;
  final bool breach;
  final int breachMeters;
  final int elapsedSeconds;
  final bool returned;
  final String timeStr;
}

/// TAS-716: what became of a supervisor's ping request.
enum PingRequestResult {
  /// The server has the request.
  sent,

  /// The delegate has no tracking doc (tracking never started).
  noTrackingDoc,

  /// The rules refused it: no tracking doc yet, or a delegate outside the
  /// caller's scope.
  notAllowed,

  /// No server confirmation in time (the supervisor is offline or the
  /// network is slow). The write stays queued and is sent later.
  notConfirmed,

  /// Any other failure (network, unavailable, …).
  failed,
}

/// TAS-716: how a failed ping request reads in the app. A missing doc is
/// refused by the rules (resource == null) before not-found for every staff
/// role but the global ones, so a refusal reads «no tracking or not yours»,
/// not «try again».
PingRequestResult pingRequestResultForError(Object error) {
  if (error is TimeoutException) return PingRequestResult.notConfirmed;
  if (error is FirebaseException) {
    return switch (error.code) {
      'not-found' => PingRequestResult.noTrackingDoc,
      'permission-denied' => PingRequestResult.notAllowed,
      _ => PingRequestResult.failed,
    };
  }
  return PingRequestResult.failed;
}

/// TAS-732: the caller's scope on a tracking-toggle audit log: the company
/// for company staff, the organization for everyone scoped to one. Empty
/// values are left out (a super admin logs without a scope).
Map<String, String> trackingAuditScope(
  String companyUID,
  String organizationUID,
) => {
  if (companyUID.trim().isNotEmpty) 'companyUID': companyUID.trim(),
  if (organizationUID.trim().isNotEmpty)
    'organizationUID': organizationUID.trim(),
};

/// TAS-732: true when the rules refused the write (shown as «not allowed»
/// instead of the generic retry message).
bool isTrackingPermissionDenied(Object error) =>
    error is FirebaseException && error.code == 'permission-denied';

/// TAS-753: the scope written on the «clear fake-GPS flag» audit entry: the
/// delegate's own company and organization (from its tracking session), so
/// the company's HR sees it whoever cleared it; the caller's scope fills a
/// value the session lacks. A company supervisor only sees its own
/// delegates, so for it both are the same and the rules accept the entry.
({String companyUID, String organizationUID}) clearMockAuditScope({
  required String sessionCompanyId,
  required String sessionOrganizationId,
  required String callerCompanyUID,
  required String callerOrganizationUID,
}) {
  String pick(String own, String caller) =>
      own.trim().isNotEmpty ? own.trim() : caller.trim();
  return (
    companyUID: pick(sessionCompanyId, callerCompanyUID),
    organizationUID: pick(sessionOrganizationId, callerOrganizationUID),
  );
}
