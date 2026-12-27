import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/features/notifications/data/models/notification_model.dart';
import 'package:delegate_app/features/notifications/domain/notification_account_cutoff.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';

abstract class NotificationRemoteDataSource {
  Future<List<NotificationModel>> getNotifications(
    String delegateUid,
    String organizationId, {
    String? phoneNumber,
    String? userRole,
    DateTime? accountCreatedAt,
  });

  Stream<int> getUnreadCount(
    String delegateUid,
    String organizationId, {
    String? phoneNumber,
    String? userRole,
    DateTime? accountCreatedAt,
  });

  Future<void> markAsRead(String notificationId);

  /// TAS-825: marks [notificationIds] (the unread ones the user sees) read
  /// for this user and returns the ids it marked. Throws when the server
  /// refuses a `readBy` write; a doc deleted meanwhile is skipped.
  Future<Set<String>> markAllAsRead(
    String delegateUid,
    String organizationId, {
    required List<String> notificationIds,
  });

  Future<void> deleteNotificationForUser(String notificationId, String userUid);

  Future<void> deleteAllNotificationsForUser(
    List<String> notificationIds,
    String userUid, {
    String? phoneNumber,
  });
}

/// Runs notification queries independently so one permission-denied or
/// failed query cannot drop the rest (N-3). The historical
/// `delegateUid == phone_<uid>` query is denied for supervisors by the
/// 1000-expression budget and used to empty the whole bell.
@visibleForTesting
Future<List<QuerySnapshot<T>>> queryAllSettled<T>(
  List<Future<QuerySnapshot<T>>> queries,
) async {
  if (queries.isEmpty) return const [];
  final results = await Future.wait(
    queries.map((query) async {
      try {
        return await query;
      } catch (_) {
        return null;
      }
    }),
  );
  return results.whereType<QuerySnapshot<T>>().toList();
}

/// TAS-269: broadcast `delegateUid` values a marketing-family role reads
/// (matches `canReadMarketingRoleBroadcast` in firestore.rules), or null for
/// any other role. Branches marketing is checked first: its role name
/// (`branchesMarketingManager`, `branches_marketing`) also contains
/// "marketing".
@visibleForTesting
List<String>? marketingBroadcastTargets(String role) {
  final r = role.toLowerCase();
  if (r.contains('branches')) {
    return const [
      'all',
      'branchesMarketingManager',
      'branches_marketing',
      'branches-marketing',
    ];
  }
  if (r.contains('marketing')) {
    return const [
      'all',
      'marketing',
      'marketing_promotion',
      'marketingPromotion',
    ];
  }
  return null;
}

/// TAS-661: default wait before a pending delete counts as queued.
const Duration kQueuedWriteGrace = Duration(seconds: 3);

/// TAS-661: waits for a Firestore write the way the delete flow needs it.
///
/// The app runs with offline persistence (`main.dart`), so a `set()` or a
/// batch `commit()` made offline is written to the local cache and queued;
/// its Future only completes when the server acknowledges it, which may be
/// minutes later. Waiting for that would leave the delete without any result
/// while offline. So:
///
/// * The server answers within [grace] (normal online case): success
///   completes normally, and a refusal (`permission-denied`, or any other
///   error the SDK reports) is rethrown, so the caller rolls back.
/// * No answer within [grace]: the write is queued locally and counts as
///   accepted; this returns normally. The SDK retries transient errors by
///   itself, so the only error a queued write can still get later is a final
///   one (a rules refusal when it reaches the server). That late error is
///   caught here so it is never an unhandled async error, and logged with
///   its code; Firestore drops the refused write from its cache, so the
///   notification comes back on the next load.
@visibleForTesting
Future<void> awaitAcceptedWrite(
  Future<void> write, {
  Duration grace = kQueuedWriteGrace,
  String label = 'write',
}) async {
  try {
    await write.timeout(grace);
  } on TimeoutException {
    unawaited(
      write.catchError((Object e) {
        final code = e is FirebaseException ? e.code : e.runtimeType;
        debugPrint('TAS-661 $label: queued write refused later ($code): $e');
      }),
    );
  }
}

/// TAS-1145: `delegateUid` values that mean «every super admin» or «every
/// technical support». A request alert is written on one key per role now;
/// app versions up to 1.17.0 write it on two or three.
const _globalStaffKeys = {
  'super-admin',
  'super_admin',
  'superAdmin',
  'role_super_admin',
  'technicalSupport',
  'technical-support',
  'role_technical_support',
};

/// Copies of one alert are written together, so a later alert with the same
/// text (the request was sent again) is a new one.
const _copyWindow = Duration(minutes: 10);

/// TAS-1145: groups the copies of one request alert: same `requestId`,
/// `type`, title and body, written within [_copyWindow]. The first of each
/// group is the one to show: the reader's own ([selfIds]) if there is one,
/// then a role key, then the rest. An alert with no `requestId` is alone.
@visibleForTesting
List<List<QueryDocumentSnapshot>> groupNotificationCopies(
  List<QueryDocumentSnapshot> docs,
  Set<String> selfIds,
) {
  Map<String, dynamic> dataOf(QueryDocumentSnapshot d) =>
      (d.data() as Map<String, dynamic>?) ?? const {};
  DateTime? timeOf(QueryDocumentSnapshot d) {
    final at = dataOf(d)['createdAt'];
    return at is Timestamp ? at.toDate() : null;
  }

  int rank(QueryDocumentSnapshot d) {
    final target = dataOf(d)['delegateUid']?.toString() ?? '';
    if (selfIds.contains(target)) return 0;
    return _globalStaffKeys.contains(target) ? 1 : 2;
  }

  final groups = <List<QueryDocumentSnapshot>>[];
  final open =
      <(String, String, String, String), List<QueryDocumentSnapshot>>{};
  final now = DateTime.now();
  final byTime = [...docs]
    ..sort((a, b) => (timeOf(a) ?? now).compareTo(timeOf(b) ?? now));
  for (final doc in byTime) {
    final data = dataOf(doc);
    final requestId = data['requestId']?.toString() ?? '';
    if (requestId.isEmpty) {
      groups.add([doc]);
      continue;
    }
    final key = (
      requestId,
      data['type']?.toString() ?? '',
      data['title']?.toString() ?? '',
      data['body']?.toString() ?? '',
    );
    final group = open[key];
    if (group != null &&
        (timeOf(doc) ?? now).difference(timeOf(group.first) ?? now) <=
            _copyWindow) {
      group.add(doc);
    } else {
      groups.add(open[key] = [doc]);
    }
  }
  for (final group in groups) {
    if (group.length < 2) continue;
    final ranked = [
      for (final r in const [0, 1, 2]) ...group.where((d) => rank(d) == r),
    ];
    group.setAll(0, ranked);
  }
  return groups;
}

/// TAS-1106: one per guide video, unordered (by doc id), so the limit must
/// stay above the number of videos or a new one could be cut off.
const helpVideoQueryLimit = 200;

class NotificationRemoteDataSourceImpl implements NotificationRemoteDataSource {
  final FirebaseFirestore firestore;

  /// Signed-in auth uid. Injectable for tests; defaults to FirebaseAuth.
  final String? Function() currentAuthUid;

  /// TAS-661: how long a delete waits for the server before it counts as
  /// queued offline (see [awaitAcceptedWrite]). Injectable for tests.
  final Duration queuedWriteGrace;

  NotificationRemoteDataSourceImpl({
    required this.firestore,
    String? Function()? currentAuthUid,
    this.queuedWriteGrace = kQueuedWriteGrace,
  }) : currentAuthUid = currentAuthUid ?? _firebaseAuthUid;

  // TAS-28: the delegate id (claim) for delegates, the Auth uid otherwise.
  // The rules accept either in readBy / deletedBy.
  static String? _firebaseAuthUid() => DelegateIdentity.current();

  /// TAS-51: ids this user writes into readBy / deletedBy of a shared
  /// notification. The rules accept only the caller's own ids.
  Set<String> _selfIds(String userUid) => {
    if (userUid.trim().isNotEmpty) userUid.trim(),
    if ((currentAuthUid() ?? '').isNotEmpty) currentAuthUid()!,
  };

  /// TAS-1145: shown notification id → ids of its hidden copies, from the
  /// last load. Read and deleted are written on the copies too: each key has
  /// its own newest-30 window, so a copy can outlive the one that was shown.
  Map<String, List<String>> _copies = const {};

  /// Writes [data] on the hidden copies of [ids]. Best effort: the shown doc
  /// carries the result the user sees, and a refused copy is only logged.
  void _writeCopies(Iterable<String> ids, Map<String, dynamic> data) {
    for (final id in ids) {
      for (final copy in _copies[id] ?? const <String>[]) {
        unawaited(
          _collection.doc(copy).update(data).catchError((Object e) {
            debugPrint('TAS-1145 copy of a notification not updated: $e');
          }),
        );
      }
    }
  }

  CollectionReference get _collection => firestore.collection('notifications');

  /// TAS-1125: the newest [limit] notifications of [query]. Without the order
  /// Firestore returns any [limit] of them (by doc id), so a supervisor whose
  /// company has thousands of attendance alerts did not get today's ones.
  ///
  /// Needs the composite indexes on `createdAt` in `firestore.indexes.json`.
  /// Where one is not deployed yet, the old unordered read is used.
  Future<QuerySnapshot> _newest(Query query, int limit) async {
    try {
      return await query
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();
    } on FirebaseException catch (e) {
      if (e.code != 'failed-precondition') rethrow;
      return query.limit(limit).get();
    }
  }

  @override
  Future<List<NotificationModel>> getNotifications(
    String delegateUid,
    String organizationId, {
    String? phoneNumber,
    String? userRole,
    DateTime? accountCreatedAt,
  }) async {
    final Set<String> docIds = {};
    final List<QueryDocumentSnapshot> docs = [];
    String normalizedRole = userRole?.toLowerCase() ?? '';
    DateTime? storedAccountCreatedAt;

    void addDocs(List<QueryDocumentSnapshot> newDocs) {
      for (final doc in newDocs) {
        if (!docIds.contains(doc.id)) {
          docIds.add(doc.id);
          docs.add(doc);
        }
      }
    }

    try {
      // Delegates may only issue queries the rules can prove from the
      // auth uid / phones claim. Broadcasts and phone-format variants
      // are unprovable and were emptying the bell with PERMISSION_DENIED
      // (M31 f7dbcf37).
      final bool delegateOnly =
          (userRole == null ||
              userRole.toLowerCase() == 'delegate' ||
              userRole.toLowerCase().endsWith('_delegate')) &&
          !(userRole ?? '').toLowerCase().contains('admin') &&
          !(userRole ?? '').toLowerCase().contains('supervisor') &&
          !(userRole ?? '').toLowerCase().contains('support') &&
          !(userRole ?? '').toLowerCase().contains('marketing') &&
          !(userRole ?? '').toLowerCase().contains('hr');

      final bool orgAdminOnly =
          normalizedRole.contains('organization') &&
          normalizedRole.contains('admin');

      final marketingTargets = marketingBroadcastTargets(normalizedRole);

      if (marketingTargets != null) {
        // TAS-269: marketing / promotion / branches-marketing staff read
        // their own uid and their role's broadcast only. The generic staff
        // path below also sent phone-format and other roles' queries that
        // the rules deny (13+ PERMISSION_DENIED per login on the M31).
        final queries = <Future<QuerySnapshot>>[
          _newest(_collection.where('delegateUid', isEqualTo: delegateUid), 50),
          for (final r in marketingTargets)
            _newest(_collection.where('delegateUid', isEqualTo: r), 30),
        ];
        final snaps = await queryAllSettled(queries);
        for (final snap in snaps) {
          addDocs(snap.docs);
        }
      } else if (delegateOnly) {
        final queries = <Future<QuerySnapshot>>[
          _newest(_collection.where('delegateUid', isEqualTo: delegateUid), 50),
          // TAS-1106: «new guide video» for every delegate. By type, so the
          // other delegate broadcasts stay out of this list as before.
          _collection
              .where('delegateUid', isEqualTo: 'delegates')
              .where('type', isEqualTo: 'help_video')
              .limit(helpVideoQueryLimit)
              .get(),
        ];
        final snaps = await queryAllSettled(queries);
        for (final snap in snaps) {
          addDocs(snap.docs);
        }
        // Skip broadcast / variant queries below.
      } else if (orgAdminOnly) {
        // Org-admin list rules require orgScoped(), except role-alias
        // broadcasts. Unscoped 'all' / company / phone queries are denied
        // and were flooding /admin/home with PERMISSION_DENIED.
        final queries = <Future<QuerySnapshot>>[
          if (organizationId.isNotEmpty)
            _newest(
              _collection
                  .where('delegateUid', isEqualTo: delegateUid)
                  .where('organizationId', isEqualTo: organizationId),
              50,
            )
          else
            _newest(
              _collection.where('delegateUid', isEqualTo: delegateUid),
              50,
            ),
          for (final r in [
            'organizationAdmin',
            'organization-admin',
            'organization_admin',
          ])
            _newest(_collection.where('delegateUid', isEqualTo: r), 30),
        ];
        final snaps = await queryAllSettled(queries);
        for (final snap in snaps) {
          addDocs(snap.docs);
        }
      } else {
        // 1. Initial parallel queries (UID, broadcast 'all', phone tag)
        final initialQueries = await queryAllSettled([
          _newest(_collection.where('delegateUid', isEqualTo: delegateUid), 50),
          _newest(_collection.where('delegateUid', isEqualTo: 'all'), 30),
          _collection
              .where('delegateUid', isEqualTo: 'phone_$delegateUid')
              .limit(30)
              .get(),
        ]);

        for (final snap in initialQueries) {
          addDocs(snap.docs);
        }

        final phonesToCheck = <String>{
          if (phoneNumber != null && phoneNumber.isNotEmpty) phoneNumber,
          if (RegExp(r'^\+?[0-9]{8,15}$').hasMatch(delegateUid)) delegateUid,
        };

        // 2. Super admin matching
        if (delegateUid == 'super-admin-login' ||
            delegateUid.toLowerCase().contains('super')) {
          try {
            final adminDocs = await firestore
                .collection('users')
                .where('role', whereIn: ['super-admin', 'super_admin'])
                .get();
            final adminQueries = <Future<QuerySnapshot>>[];
            for (final doc in adminDocs.docs) {
              adminQueries.add(
                _newest(
                  _collection.where('delegateUid', isEqualTo: doc.id),
                  30,
                ),
              );
              final data = doc.data();
              final p =
                  (data['phoneNumber'] ??
                          data['phone'] ??
                          data['mobileNumber'] ??
                          data['mobile'])
                      as String?;
              if (p != null && p.isNotEmpty) phonesToCheck.add(p);
            }
            final adminSnaps = await queryAllSettled(adminQueries);
            for (final snap in adminSnaps) {
              addDocs(snap.docs);
            }
          } catch (_) {}
        }

        // 3. User profile lookup for companyId & role
        String? userCompanyId;
        try {
          final userDoc = await firestore
              .collection('users')
              .doc(delegateUid)
              .get();
          if (userDoc.exists) {
            final userData = userDoc.data();
            final p =
                (userData?['phoneNumber'] ??
                        userData?['phone'] ??
                        userData?['mobileNumber'])
                    as String?;
            userCompanyId =
                (userData?['companyUID'] ?? userData?['companyId']) as String?;
            final r = userData?['role']?.toString();
            if (normalizedRole.isEmpty && r != null && r.isNotEmpty) {
              normalizedRole = r.toLowerCase();
            }
            storedAccountCreatedAt ??= (userData?['createdAt'] as Timestamp?)
                ?.toDate();
            if (p != null && p.isNotEmpty) phonesToCheck.add(p);
          }
        } catch (_) {}

        // Fallback lookup from delegates collection if companyId or createdAt is still missing
        if (userCompanyId == null || storedAccountCreatedAt == null) {
          try {
            final delSnap = await firestore
                .collectionGroup('delegates')
                .where('uid', isEqualTo: delegateUid)
                .limit(1)
                .get();
            if (delSnap.docs.isNotEmpty) {
              final delData = delSnap.docs.first.data();
              userCompanyId ??=
                  (delData['companyUID'] ?? delData['companyId']) as String?;
              if (normalizedRole.isEmpty) {
                normalizedRole = (delData['role']?.toString() ?? 'delegate')
                    .toLowerCase();
              }
              storedAccountCreatedAt ??= (delData['createdAt'] as Timestamp?)
                  ?.toDate();
            }
          } catch (_) {}
        }

        final isSupervisorOrAdmin =
            normalizedRole.contains('supervisor') ||
            normalizedRole.contains('admin') ||
            normalizedRole.contains('company_admin') ||
            normalizedRole.contains('company-admin') ||
            normalizedRole.contains('super') ||
            normalizedRole.contains('support') ||
            delegateUid == 'super-admin-login';

        final isDelegate =
            normalizedRole.contains('delegate') ||
            (!isSupervisorOrAdmin && (userRole?.toLowerCase() == 'delegate'));

        // 4. Parallel Company and Role broadcast queries
        final roleQueries = <Future<QuerySnapshot>>[];
        if (userCompanyId != null && userCompanyId.isNotEmpty) {
          // TAS-1092: company_<co> carries penalty summaries for company
          // staff (HR, company admin / supervisor, accountant); a delegate
          // never reads it and the rules refuse a delegate token. Not
          // limited to isSupervisorOrAdmin: that leaves out hr / accountant.
          if (!isDelegate) {
            roleQueries.add(
              _newest(
                _collection.where(
                  'delegateUid',
                  isEqualTo: 'company_$userCompanyId',
                ),
                30,
              ),
            );
          }
          // Only supervisors and admins receive supervisor_<co> broadcasts.
          // TAS-1136: `all_company_supervisors` is not read: the rules refuse
          // that query and every alert in it is on supervisor_<co> too.
          if (isSupervisorOrAdmin) {
            roleQueries.add(
              _newest(
                _collection.where(
                  'delegateUid',
                  isEqualTo: 'supervisor_$userCompanyId',
                ),
                30,
              ),
            );
          }
          if (isDelegate) {
            roleQueries.add(
              _newest(
                _collection.where(
                  'delegateUid',
                  isEqualTo: 'delegates_$userCompanyId',
                ),
                30,
              ),
            );
          }
        }

        // TAS-1106: «new guide video» for every company supervisor.
        // Company admins only, never org / super admin.
        if (const {
          'admin',
          'supervisor',
          'company_admin',
          'company-admin',
          'company_supervisor',
          'companyadmin',
        }.contains(normalizedRole)) {
          roleQueries.add(
            _collection
                .where('delegateUid', isEqualTo: 'supervisor')
                .where('type', isEqualTo: 'help_video')
                .limit(helpVideoQueryLimit)
                .get(),
          );
        }

        if (isDelegate) {
          roleQueries.add(
            _newest(
              _collection.where('delegateUid', isEqualTo: 'delegates'),
              30,
            ),
          );
        }

        if (normalizedRole.contains('marketing') ||
            normalizedRole.contains('branches')) {
          for (final r in [
            'branchesMarketingManager',
            'branches_marketing',
            'marketing',
          ]) {
            roleQueries.add(
              _newest(_collection.where('delegateUid', isEqualTo: r), 30),
            );
          }
        }
        if (normalizedRole.contains('org') ||
            normalizedRole.contains('organization')) {
          for (final r in ['organizationAdmin', 'organization_admin']) {
            roleQueries.add(
              _newest(_collection.where('delegateUid', isEqualTo: r), 30),
            );
          }
        }
        if (normalizedRole.contains('super') ||
            delegateUid == 'super-admin-login' ||
            delegateUid.toLowerCase().contains('super')) {
          for (final r in [
            'super-admin',
            'super_admin',
            'superAdmin',
            'role_super_admin',
          ]) {
            roleQueries.add(
              _newest(_collection.where('delegateUid', isEqualTo: r), 30),
            );
          }
        }
        if (normalizedRole.contains('technical') ||
            normalizedRole.contains('support') ||
            delegateUid.toLowerCase().contains('support')) {
          for (final r in [
            'technicalSupport',
            'technical-support',
            'role_technical_support',
          ]) {
            roleQueries.add(
              _newest(_collection.where('delegateUid', isEqualTo: r), 30),
            );
          }
        }

        if (roleQueries.isNotEmpty) {
          final roleSnaps = await queryAllSettled(roleQueries);
          for (final snap in roleSnaps) {
            addDocs(snap.docs);
          }
        }

        // 5. Parallel phone variation queries
        final phoneQueries = <Future<QuerySnapshot>>[];
        for (final rawP in phonesToCheck) {
          final cleanPhone = rawP.replaceAll(RegExp(r'\s+'), '').trim();
          final variations = <String>{
            cleanPhone,
            cleanPhone.startsWith('0')
                ? cleanPhone.substring(1)
                : '0$cleanPhone',
            if (!cleanPhone.startsWith('+')) '+20$cleanPhone',
            if (!cleanPhone.startsWith('+') && cleanPhone.startsWith('0'))
              '+20${cleanPhone.substring(1)}',
          };

          for (final p in variations) {
            phoneQueries.add(
              _collection.where('phoneNumber', isEqualTo: p).limit(30).get(),
            );
            phoneQueries.add(
              _collection
                  .where('delegateUid', isEqualTo: 'phone_$p')
                  .limit(30)
                  .get(),
            );
            phoneQueries.add(
              _collection.where('delegateUid', isEqualTo: p).limit(30).get(),
            );
          }
        }

        if (phoneQueries.isNotEmpty) {
          final phoneSnaps = await queryAllSettled(phoneQueries);
          for (final snap in phoneSnaps) {
            addDocs(snap.docs);
          }
        }
      } // staff/admin query path
    } catch (_) {}

    final self = _selfIds(delegateUid);

    // TAS-1145: super admins and technical support read several role keys, so
    // the copies of one request alert are one notification. Before the
    // deleted filter: a copy must not replace the one the user deleted.
    final readCopies = <String>{};
    if (normalizedRole.contains('super') ||
        normalizedRole.contains('technical') ||
        normalizedRole.contains('support') ||
        delegateUid.toLowerCase().contains('super') ||
        delegateUid.toLowerCase().contains('support')) {
      bool mine(QueryDocumentSnapshot d, String field) {
        final ids = (d.data() as Map<String, dynamic>?)?[field];
        return ids is List &&
            (self.any(ids.contains) ||
                (field == 'deletedBy' &&
                    phoneNumber != null &&
                    ids.contains(phoneNumber)));
      }

      final copies = <String, List<String>>{};
      final shown = <QueryDocumentSnapshot>[];
      for (final group in groupNotificationCopies(docs, self)) {
        final first = group.first;
        if (group.length > 1) {
          if (group.any((d) => mine(d, 'deletedBy'))) continue;
          if (group.any((d) => mine(d, 'readBy'))) readCopies.add(first.id);
          copies[first.id] = [for (final d in group.skip(1)) d.id];
        }
        shown.add(first);
      }
      docs
        ..clear()
        ..addAll(shown);
      _copies = copies;
    } else {
      _copies = const {};
    }

    // Filter out notifications deleted by this user (Soft Delete) and role-restricted notifications
    final filteredDocs = docs.where((doc) {
      final data = doc.data() as Map<String, dynamic>?;
      if (data == null) return false;

      final deletedBy = data['deletedBy'];
      if (deletedBy is List) {
        if (self.any(deletedBy.contains)) return false;
        // Legacy soft deletes were stored by phone number.
        if (phoneNumber != null && deletedBy.contains(phoneNumber))
          return false;
      }

      final type = data['type']?.toString();

      // Delegate subscription requests are strictly restricted ONLY to Super Admin and Technical Support
      if (type == 'delegate_subscription_request' ||
          type == 'delegate_profile_edit' ||
          type == 'delegate_national_id_request' ||
          type == 'delegate_doc_reupload_request') {
        final isPrivileged =
            normalizedRole.contains('super') ||
            normalizedRole.contains('technical') ||
            normalizedRole.contains('support') ||
            delegateUid == 'super-admin-login' ||
            delegateUid.toLowerCase().contains('super') ||
            delegateUid.toLowerCase().contains('support');
        if (!isPrivileged) return false;
      }

      final isSupervisorOrAdmin =
          normalizedRole.contains('supervisor') ||
          normalizedRole.contains('admin') ||
          normalizedRole.contains('company_admin') ||
          normalizedRole.contains('company-admin') ||
          normalizedRole.contains('super') ||
          normalizedRole.contains('support') ||
          delegateUid == 'super-admin-login';

      // Attendance check-in / check-out alerts are strictly for supervisors & admins to monitor their delegates.
      // Delegates should NEVER receive attendance alerts of other delegates or administrative check-in broadcasts.
      final isAttendance =
          type == 'attendance_check_in' ||
          type == 'attendance_check_out' ||
          data['attendanceType'] != null;
      if (isAttendance && !isSupervisorOrAdmin) {
        return false;
      }

      // Hide only notifications that predate the persisted account.
      // Do not use the current login time (staff Delegate.createdAt was
      // DateTime.now()), or NID request alerts disappear after re-login.
      final notifTime = (data['createdAt'] as Timestamp?)?.toDate();
      if (notifTime != null &&
          shouldHideNotificationForAccountAge(
            notificationCreatedAt: notifTime,
            storedAccountCreatedAt: storedAccountCreatedAt,
            sessionCreatedAt: accountCreatedAt,
          )) {
        return false;
      }

      return true;
    }).toList();

    // Sort in memory (Newest First)
    filteredDocs.sort((a, b) {
      final aData = a.data() as Map<String, dynamic>?;
      final bData = b.data() as Map<String, dynamic>?;
      final aTime =
          (aData?['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
      final bTime =
          (bData?['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
      return bTime.compareTo(aTime);
    });

    // The newest 100 are shown. TAS-1125: the rest are not soft-deleted any
    // more: the reads are newest first, so that would run on every open and
    // hide unread notifications for good.
    final activeDocs = filteredDocs.take(100);

    // TAS-51: a shared notification is read per user (readBy), not by the
    // doc-wide isRead flag.
    return activeDocs.map((doc) {
      final model = NotificationModel.fromFirestore(doc);
      final readBy = (doc.data() as Map<String, dynamic>?)?['readBy'];
      final readByMe =
          readCopies.contains(doc.id) ||
          (readBy is List && self.any(readBy.contains));
      return readByMe && !model.isRead ? model.copyWith(isRead: true) : model;
    }).toList();
  }

  @override
  Stream<int> getUnreadCount(
    String delegateUid,
    String organizationId, {
    String? phoneNumber,
    String? userRole,
    DateTime? accountCreatedAt,
  }) {
    return Stream.fromFuture(
      getNotifications(
        delegateUid,
        organizationId,
        phoneNumber: phoneNumber,
        userRole: userRole,
        accountCreatedAt: accountCreatedAt,
      ),
    ).map((list) => list.where((n) => !n.isRead).length);
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    // TAS-51: readBy works on own and shared notifications; the doc-wide
    // isRead flag is only allowed on the user's own notification.
    final me = currentAuthUid() ?? '';
    if (me.isNotEmpty) {
      try {
        await _collection.doc(notificationId).update({
          'readBy': FieldValue.arrayUnion([me]),
        });
      } catch (_) {}
      _writeCopies(
        [notificationId],
        {
          'readBy': FieldValue.arrayUnion([me]),
        },
      );
    }
    try {
      await _collection.doc(notificationId).update({
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  /// TAS-825: two separate writes, like [markAsRead]:
  ///
  /// 1. `readBy` arrayUnion with the caller's id on every id in
  ///    [notificationIds]. The rules take a readBy-only update on any doc
  ///    the user can see (own or shared), and the list counts a
  ///    notification read from `readBy` alone, so this is the part whose
  ///    failure the user sees. One write per doc (not one atomic batch), so
  ///    a doc deleted between loading the list and the tap is skipped instead
  ///    of failing the rest.
  /// 2. The doc-wide `isRead` flag on the user's own notifications (the
  ///    existing `delegateUid == uid` query), best effort: the rules refuse
  ///    `isRead` on shared docs, and readBy already covers the list.
  ///
  /// Both go through [awaitAcceptedWrite], so offline the writes count as
  /// queued after [queuedWriteGrace] instead of waiting for the server.
  @override
  Future<Set<String>> markAllAsRead(
    String delegateUid,
    String organizationId, {
    required List<String> notificationIds,
  }) async {
    final ids = notificationIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const {};
    final me = currentAuthUid() ?? '';
    if (me.isEmpty) {
      throw StateError('markAllAsRead: no signed-in user');
    }

    final marked = {...ids};
    Future<void> markOne(String id) async {
      final ref = _collection.doc(id);
      try {
        await ref.update({
          'readBy': FieldValue.arrayUnion([me]),
        });
      } catch (e) {
        // A deleted doc fails the update (not-found, or permission-denied
        // since the rules need an existing doc): skip it. Anything else on a
        // doc that is still there is a real refusal.
        if (await _isGone(ref, e)) {
          marked.remove(id);
          return;
        }
        rethrow;
      }
    }

    await awaitAcceptedWrite(
      Future.wait(ids.map(markOne), eagerError: true),
      grace: queuedWriteGrace,
      label: 'markAllAsRead(${ids.length})',
    );
    _writeCopies(marked, {
      'readBy': FieldValue.arrayUnion([me]),
    });
    // Only after readBy was accepted, so a refusal above leaves the server
    // as the screen shows it after the rollback.
    await _markOwnIsRead(delegateUid, organizationId, ids);
    return {...marked};
  }

  /// TAS-825: whether a failed update hit a doc that no longer exists. The
  /// rules refuse both the update and the read of a deleted doc (they read
  /// `resource.data`), so a refused read counts as gone too: the user could
  /// read the doc when the list loaded. Only a doc that is still readable
  /// and still there makes the failure a real refusal.
  Future<bool> _isGone(DocumentReference ref, Object error) async {
    if (error is FirebaseException && error.code == 'not-found') return true;
    try {
      return !(await ref.get()).exists;
    } on FirebaseException catch (e) {
      return e.code == 'permission-denied' || e.code == 'not-found';
    } catch (_) {
      return false;
    }
  }

  /// TAS-825: the doc-wide isRead flag on the user's own unread
  /// notifications, limited to [ids] (what the user saw). Never throws; a
  /// refusal is only logged.
  Future<void> _markOwnIsRead(
    String delegateUid,
    String organizationId,
    Set<String> ids,
  ) async {
    try {
      await awaitAcceptedWrite(
        () async {
          final snapshot = await _collection
              .where('delegateUid', isEqualTo: delegateUid)
              .where('organizationId', isEqualTo: organizationId)
              .where('isRead', isEqualTo: false)
              .get();
          const chunkSize = 400;
          final docs = snapshot.docs.where((d) => ids.contains(d.id)).toList();
          final commits = <Future<void>>[];
          for (var i = 0; i < docs.length; i += chunkSize) {
            final batch = firestore.batch();
            for (final doc in docs.skip(i).take(chunkSize)) {
              batch.update(doc.reference, {
                'isRead': true,
                'readAt': FieldValue.serverTimestamp(),
              });
            }
            commits.add(batch.commit());
          }
          await Future.wait(commits);
        }(),
        grace: queuedWriteGrace,
        label: 'markAllAsRead isRead',
      );
    } catch (e) {
      debugPrint('TAS-825 markAllAsRead isRead refused: $e');
    }
  }

  @override
  Future<void> deleteNotificationForUser(
    String notificationId,
    String userUid,
  ) async {
    // TAS-661: no more `catch (_) {}`. A rules refusal now reaches the bloc,
    // which puts the card back and shows the failure message.
    await awaitAcceptedWrite(
      _collection.doc(notificationId).set({
        'deletedBy': FieldValue.arrayUnion(_selfIds(userUid).toList()),
      }, SetOptions(merge: true)),
      grace: queuedWriteGrace,
      label: 'deleteNotificationForUser($notificationId)',
    );
    _writeCopies(
      [notificationId],
      {'deletedBy': FieldValue.arrayUnion(_selfIds(userUid).toList())},
    );
  }

  @override
  Future<void> deleteAllNotificationsForUser(
    List<String> notificationIds,
    String userUid, {
    String? phoneNumber,
  }) async {
    if (notificationIds.isEmpty) return;

    // TAS-51: own ids only (the rules refuse anything else, so a phone
    // number would fail the whole batch). Legacy phone entries still hide.
    final identifiers = _selfIds(userUid).toList();
    if (identifiers.isEmpty) return;

    // TAS-661: every chunk is committed (queued) at once and the first
    // error is reported instead of being swallowed per chunk. Chunks the
    // server already accepted stay deleted; the bloc restores the list and
    // the next load drops them again.
    const int chunkSize = 100;
    final commits = <Future<void>>[];
    for (var i = 0; i < notificationIds.length; i += chunkSize) {
      final end = (i + chunkSize < notificationIds.length)
          ? i + chunkSize
          : notificationIds.length;
      final chunk = notificationIds.sublist(i, end);

      final batch = firestore.batch();
      for (final id in chunk) {
        batch.set(_collection.doc(id), {
          'deletedBy': FieldValue.arrayUnion(identifiers),
        }, SetOptions(merge: true));
      }
      commits.add(batch.commit());
    }
    await awaitAcceptedWrite(
      Future.wait(commits, eagerError: true),
      grace: queuedWriteGrace,
      label: 'deleteAllNotificationsForUser(${notificationIds.length})',
    );
    _writeCopies(notificationIds, {
      'deletedBy': FieldValue.arrayUnion(identifiers),
    });
  }
}
