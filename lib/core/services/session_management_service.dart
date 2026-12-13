import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// نتيجة فحص صلاحية جلسة المندوب
class SessionVerificationResult {
  final bool isValid;
  final String? reason;

  /// What the delegate is told (TAS-449). [reason] stays the admin's own
  /// words for a forced sign-out (shown under the fixed title), or the old
  /// Arabic text for callers that still read it.
  final DelegateMessage? messageKind;

  /// The administration's own reason for a forced sign-out, when it wrote
  /// one (no default text: the app's own words come from the ARB).
  final String? adminReason;
  final bool companyChanged;
  final String? newCompanyUID;
  final String? newCompanyName;

  const SessionVerificationResult({
    required this.isValid,
    this.reason,
    this.messageKind,
    this.adminReason,
    this.companyChanged = false,
    this.newCompanyUID,
    this.newCompanyName,
  });

  const SessionVerificationResult.valid()
      : isValid = true,
        reason = null,
        messageKind = null,
        adminReason = null,
        companyChanged = false,
        newCompanyUID = null,
        newCompanyName = null;

  const SessionVerificationResult.invalid({
    required this.reason,
    this.messageKind,
    this.adminReason,
    this.companyChanged = false,
    this.newCompanyUID,
    this.newCompanyName,
  }) : isValid = false;
}

/// TAS-807: what `forceLogoutDelegatePerson` did. [matched] is false when
/// only the admin's copy was signed out (no national ID, or it did not match
/// the person), so the screen says so instead of a plain «تم».
class ForceLogoutPersonResult {
  final int updated;
  final int skipped;
  final bool matched;

  const ForceLogoutPersonResult({
    required this.updated,
    required this.skipped,
    required this.matched,
  });

  /// One copy written and the person match did not run (Grok note 3).
  bool get singleCopyOnly => !matched;

  static ForceLogoutPersonResult fromData(Object? data) {
    final map = data is Map ? data : const {};
    int asInt(Object? v) => v is num ? v.toInt() : 0;
    return ForceLogoutPersonResult(
      updated: asInt(map['updated']),
      skipped: asInt(map['skipped']),
      matched: map['matched'] == true,
    );
  }
}

/// TAS-871: why `forceLogoutDelegatePerson` failed. The screens turn it into
/// the person's language; there is no display text here.
enum ForceLogoutFailure {
  /// Server reason `delegate_not_found`: no such delegate in that company.
  delegateNotFound,

  /// Server reason `not_allowed`, or code `permission-denied` without one.
  notAllowed,

  /// Server reason `sign_in_required`, or code `unauthenticated`.
  signInRequired,

  /// Server reason `invalid_target`, code `invalid-argument`, or the
  /// delegate's uid / company is empty on this side.
  invalidTarget,

  /// Server reason `unavailable` (code `internal`): the server failed, maybe
  /// after writing part of the copies. Retrying is safe: the write is an
  /// `update()` with the same fields (force_logout_person.ts).
  serverRetry,

  /// Code `unavailable` / `deadline-exceeded` with no server reason: the
  /// network. A client timeout does not prove nothing was written (the server
  /// may still finish), but a retry is safe for the same reason as above.
  network,

  /// Code `not-found` with no server reason: the callable is not deployed on
  /// this project yet. Not «delegate not found».
  serviceMissing,

  /// Anything else, including errors that are not callable errors.
  unknown,
}

/// A failed `forceLogoutDelegatePerson` call (TAS-871).
class ForceLogoutPersonException implements Exception {
  const ForceLogoutPersonException(this.failure);
  final ForceLogoutFailure failure;

  @override
  String toString() => 'ForceLogoutPersonException(${failure.name})';
}

/// TAS-871: the failure of a force sign-out call. The server's
/// `details.reason` decides first, then the error code, never the SDK's free
/// text message.
ForceLogoutFailure forceLogoutFailureOf(Object error) {
  if (error is ForceLogoutPersonException) return error.failure;
  if (error is! FirebaseFunctionsException) return ForceLogoutFailure.unknown;
  final details = error.details;
  final reason =
      details is Map ? (details['reason']?.toString().trim() ?? '') : '';
  if (reason.isNotEmpty) {
    switch (reason) {
      case 'delegate_not_found':
        return ForceLogoutFailure.delegateNotFound;
      case 'not_allowed':
        return ForceLogoutFailure.notAllowed;
      case 'sign_in_required':
        return ForceLogoutFailure.signInRequired;
      case 'invalid_target':
        return ForceLogoutFailure.invalidTarget;
      case 'unavailable':
        return ForceLogoutFailure.serverRetry;
      default:
        return ForceLogoutFailure.unknown;
    }
  }
  // Native SDKs may say NOT_FOUND / DEADLINE_EXCEEDED.
  final code = error.code.trim().toLowerCase().replaceAll('_', '-');
  switch (code) {
    case 'permission-denied':
      return ForceLogoutFailure.notAllowed;
    case 'unauthenticated':
      return ForceLogoutFailure.signInRequired;
    case 'invalid-argument':
      return ForceLogoutFailure.invalidTarget;
    case 'unavailable':
    case 'deadline-exceeded':
      return ForceLogoutFailure.network;
    case 'not-found':
      return ForceLogoutFailure.serviceMissing;
    default:
      return ForceLogoutFailure.unknown;
  }
}

/// خدمة مركزية لإدارة جلسات المناديب والخروج الإجباري (فردي وجماعي)
class SessionManagementService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const String defaultOrgId = 'PiioBFgxaHAeuRdjlDgj';

  /// Max wait for each Firestore read below. On timeout the session is
  /// treated as valid (same as any other network error), never logged out.
  static Duration sessionReadTimeout = const Duration(seconds: 5);

  static const heldSessionMessage =
      'تم إيقاف حسابك. يُرجى التواصل مع المشرف أو الإدارة.';

  /// Treats suspended / rejected (any common spelling) as a held session.
  static bool isHeldStatus(String? status) {
    final s = (status ?? '').trim().toLowerCase().replaceAll('-', '_');
    return s == 'suspended' || s == 'rejected';
  }

  /// TAS-367 (user decision 2026-11-27): the app follows the server's sign-in
  /// rule, `status` only. In `shadow` mode the holds are written without
  /// changing `status`, and the server lets the delegate in; the app used to
  /// sign them out on any hold. In `authoritative` mode `status` is derived
  /// from the holds, so nothing is lost. The holds only pick the message.
  static bool isHeldSnapshot(Map<String, dynamic>? data) {
    if (data == null) return false;
    return isHeldStatus(data['status']?.toString());
  }

  /// The reason the delegate sees when [isHeldSnapshot] is true, picked from
  /// the holds (or the legacy statusReason).
  static String heldMessageFor(Map<String, dynamic>? data) {
    // TAS-450 review: one choice for both texts (heldDelegateMessage), in
    // the server's order.
    switch (heldDelegateMessage(data)) {
      case DelegateMessage.suspended:
        return 'الإدارة أوقفت حسابك. كلّم المشرف علشان تعرف السبب.';
      case DelegateMessage.subscriptionExpired:
        return 'اشتراك شركتك خلص، فحسابك واقف لحد ما الشركة تجدد. كلّم المشرف.';
      case DelegateMessage.billingCycleReset:
        return 'حسابك واقف لحد ما دورة الفوترة الجديدة تتدفع. كلّم المشرف.';
      case DelegateMessage.rejected:
        return 'طلب حسابك اترفض. كلّم المشرف علشان تعرف السبب.';
      default:
        return heldSessionMessage;
    }
  }


  /// Live listener: signs the delegate out when the document becomes held.
  /// Registered under [FirestoreSessionSubscriptions] so AuthBloc can cancel
  /// it before [FirebaseAuth.signOut].
  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      watchDelegateStatus({
    required Delegate delegate,
    required void Function(String reason, DelegateMessage kind) onHeld,
    FirebaseFirestore? firestore,
  }) {
    if (delegate.role != UserRole.delegate) return null;
    final orgId = delegate.organizationUID.trim();
    final compId = delegate.companyUID.trim();
    final uid = delegate.uid.trim();
    if (orgId.isEmpty || compId.isEmpty || uid.isEmpty) return null;
    final FirebaseFirestore fs;
    try {
      fs = firestore ?? FirebaseFirestore.instance;
    } catch (_) {
      // Widget/bloc tests have no [DEFAULT] Firebase app.
      return null;
    }
    final sub = fs
        .collection('organizations')
        .doc(orgId)
        .collection('companies')
        .doc(compId)
        .collection('delegates')
        .doc(uid)
        .snapshots()
        .listen((snap) {
      final data = snap.data();
      if (data == null) return;
      if (isHeldSnapshot(data)) {
        onHeld(heldMessageFor(data), heldDelegateMessage(data));
      }
    }, onError: (_) {});
    FirestoreSessionSubscriptions.instance
        .register('delegate_hold_$uid', sub);
    return sub;
  }

  /// TAS-273: when this device's session started. A forced logout applies
  /// only to sessions that started before it. `delegate.createdAt` is the
  /// oldest copy's creation date, so comparing with it logged the delegate
  /// out on every launch, forever. Firebase Auth's last sign-in time moves
  /// on every login (delegateLoginV2 custom token / staff password).
  static DateTime sessionStartedAt(Delegate delegate, {DateTime? authLastSignIn}) {
    return authLastSignIn ?? delegate.createdAt;
  }

  /// TAS-273: true when a reset stamp lands after this session started.
  static bool forceLogoutApplies(DateTime? resetAt, DateTime sessionStart) {
    return resetAt != null && resetAt.isAfter(sessionStart);
  }

  static DateTime? _authLastSignIn() {
    try {
      return FirebaseAuth.instance.currentUser?.metadata.lastSignInTime;
    } catch (_) {
      return null;
    }
  }

  /// TAS-807: does a forced sign-out on this delegate doc end this session?
  /// With a real sign-in time and a `forceLogoutAt` stamp, the stamp decides
  /// (after the session started = sign out), whatever `requireReLogin` says:
  /// delegateLoginV2 now clears the flag on every copy of the person, and a
  /// chain switch or a failed clearReLoginFlag no longer signs out again.
  /// Without a sign-in time (session start would be `createdAt`, the TAS-273
  /// loop) or without a stamp (old data), the flag decides as before.
  static bool delegateForceLogoutApplies({
    required bool requireReLogin,
    DateTime? forceLogoutAt,
    DateTime? authLastSignIn,
  }) {
    if (authLastSignIn != null && forceLogoutAt != null) {
      return forceLogoutApplies(forceLogoutAt, authLastSignIn);
    }
    return requireReLogin;
  }

  /// TAS-875: the server code for a sign-out after a supervisor replaced the
  /// ID card (`forceLogoutCode`).
  static const idCardChangedLogoutCode = 'id_card_changed';

  static final _codeShaped = RegExp(r'^[a-z0-9]+(_[a-z0-9]+)+$');

  /// TAS-875: a reason that looks like a machine code (`id_card_changed`:
  /// lower case words joined by `_`, at least one `_`) is not shown to the
  /// delegate. A one-word admin reason such as `test` still shows.
  static bool looksLikeCode(String? reason) =>
      reason != null && _codeShaped.hasMatch(reason.trim());

  /// TAS-875: what the delegate is told for a forced sign-out on [data] (a
  /// delegate or company doc). `forceLogoutCode` wins: `id_card_changed` is
  /// the app's own localized words, never the stored text. Otherwise the
  /// admin's reason under the fixed title, unless it looks like a code
  /// (then the default body).
  static ({DelegateMessage kind, String? adminReason}) forcedSignOutMessage(
    Map<String, dynamic> data,
  ) {
    if (data['forceLogoutCode'] == idCardChangedLogoutCode) {
      return (kind: DelegateMessage.idCardChanged, adminReason: null);
    }
    final raw = data['forceLogoutReason'];
    final reason = raw is String ? raw : null;
    return (
      kind: DelegateMessage.signInAgain,
      adminReason: looksLikeCode(reason) ? null : reason,
    );
  }

  /// فحص صلاحية جلسة المندوب المسجل محلياً
  static Future<SessionVerificationResult> checkSessionStatus({
    required Delegate delegate,
    DateTime? authLastSignIn,
    FirebaseFirestore? firestore,
  }) async {
    final lastSignIn = authLastSignIn ?? _authLastSignIn();
    final sessionStart = sessionStartedAt(
      delegate,
      authLastSignIn: lastSignIn,
    );
    // الرتب الإدارية والمشرفون لا ينطبق عليهم خروج المناديب الإجباري
    if (delegate.role != UserRole.delegate) {
      return const SessionVerificationResult.valid();
    }

    try {
      final fs = firestore ?? _firestore;
      final orgId = delegate.organizationUID.isNotEmpty
          ? delegate.organizationUID
          : defaultOrgId;
      final compId = delegate.companyUID;

      // 1. فحص إبطال الجلسة العام (Global Emergency Reset)
      try {
        final globalConfigDoc = await fs
            .collection('system_config')
            .doc('session_control')
            .get()
            .timeout(sessionReadTimeout);

        if (globalConfigDoc.exists && globalConfigDoc.data() != null) {
          final gData = globalConfigDoc.data()!;
          final globalResetAt = gData['globalForceLogoutBefore'] as Timestamp?;
          if (globalResetAt != null) {
            // إذا تم تفعيل إعادة التعيين العام بعد بداية الجلسة، الجلسة ملغاة
            if (forceLogoutApplies(globalResetAt.toDate(), sessionStart)) {
              return SessionVerificationResult.invalid(
                reason: gData['reason'] as String? ??
                    'تم إنهاء الجلسة بواسطة الإدارة لتحديث عام في النظام. يُرجى تسجيل الدخول مجدداً.',
                messageKind: DelegateMessage.signInAgain,
                adminReason: gData['reason'] as String?,
              );
            }
          }
        }
      } catch (_) {}

      // 2. فحص مستند المندوب المباشر في شركته المسجلة
      if (compId.isNotEmpty) {
        final delegateDoc = await fs
            .collection('organizations')
            .doc(orgId)
            .collection('companies')
            .doc(compId)
            .collection('delegates')
            .doc(delegate.uid)
            .get()
            .timeout(sessionReadTimeout);

        if (delegateDoc.exists && delegateDoc.data() != null) {
          final data = delegateDoc.data()!;
          if (isHeldSnapshot(data)) {
            return SessionVerificationResult.invalid(
              reason: heldMessageFor(data),
              messageKind: heldDelegateMessage(data),
            );
          }

          final stamp = data['forceLogoutAt'];
          if (delegateForceLogoutApplies(
            requireReLogin: data['requireReLogin'] == true,
            forceLogoutAt: stamp is Timestamp ? stamp.toDate() : null,
            authLastSignIn: lastSignIn,
          )) {
            final message = forcedSignOutMessage(data);
            return SessionVerificationResult.invalid(
              reason: message.adminReason ??
                  'تم إنهاء جلستك من الإدارة لتحديث بيانات الشركة. يُرجى إعادة تسجيل الدخول برقم الهاتف والرقم القومي.',
              messageKind: message.kind,
              adminReason: message.adminReason,
            );
          }

          // تحقق إضافي: هل تم تفعيل خروج جماعي لشركته؟
          final companyDoc = await fs
              .collection('organizations')
              .doc(orgId)
              .collection('companies')
              .doc(compId)
              .get()
            .timeout(sessionReadTimeout);
          if (companyDoc.exists && companyDoc.data() != null) {
            final compData = companyDoc.data()!;
            final compResetAt = compData['delegatesForceLogoutAt'] as Timestamp?;
            if (compResetAt != null) {
              if (forceLogoutApplies(compResetAt.toDate(), sessionStart)) {
                final message = forcedSignOutMessage(compData);
                return SessionVerificationResult.invalid(
                  reason: message.adminReason ??
                      'تم إنهاء جلسات مناديب الشركة لتحديث البيانات. يُرجى تسجيل الدخول برقم الهاتف والرقم القومي.',
                  messageKind: message.kind,
                  adminReason: message.adminReason,
                );
              }
            }
          }

          return const SessionVerificationResult.valid();
        }
      }

      // 3. إذا لم يتم العثور على مستند المندوب في شركته القديمة، نبحث برقم الهاتف لمعرفة ما إذا تم نقله لشركة أخرى!
      if (delegate.phoneNumber.isNotEmpty) {
        final querySnap = await fs
            .collectionGroup('delegates')
            .where('phoneNumber', isEqualTo: delegate.phoneNumber)
            .limit(1)
            .get()
            .timeout(sessionReadTimeout);

        if (querySnap.docs.isNotEmpty) {
          final newDoc = querySnap.docs.first;
          final newData = newDoc.data();
          final newCompId = newData['companyUID'] as String? ?? '';
          final newCompName = newData['companyName'] as String? ?? '';

          if (newCompId != compId && newCompId.isNotEmpty) {
            return SessionVerificationResult.invalid(
              reason: 'تم نقلك إلى شركة "$newCompName". يُرجى تسجيل الدخول برقم الهاتف والرقم القومي لاعتماد بياناتك الجديدة.',
              companyChanged: true,
              newCompanyUID: newCompId,
              newCompanyName: newCompName,
            );
          }
        }
      }

      return const SessionVerificationResult.valid();
    } catch (e) {
      debugPrint('Error in SessionManagementService.checkSessionStatus: $e');
      // في حال تعذر الاتصال بالشبكة تماماً، لا نمنع المندوب ونسمح بالمرور
      return const SessionVerificationResult.valid();
    }
  }

  /// إزالة علامة طلب إعادة تسجيل الدخول فور تسجيل المندوب الدخول بنجاح
  static Future<void> clearReLoginFlag({
    required String delegateUid,
    required String organizationUID,
    required String companyUID,
  }) async {
    final orgId = organizationUID.isNotEmpty ? organizationUID : defaultOrgId;
    if (delegateUid.isEmpty) return;

    try {
      // 1. التحقق وتحديث مستند المندوب في شركته إذا كان موجوداً
      if (companyUID.isNotEmpty) {
        final delegateDocRef = _firestore
            .collection('organizations')
            .doc(orgId)
            .collection('companies')
            .doc(companyUID)
            .collection('delegates')
            .doc(delegateUid);

        final docSnap =
            await delegateDocRef.get().timeout(const Duration(seconds: 3));
        if (docSnap.exists) {
          await delegateDocRef.update({
            'requireReLogin': false,
            'reLoginCompletedAt': FieldValue.serverTimestamp(),
          }).timeout(const Duration(seconds: 3));
          return;
        }
      }

      // 2. التحقق وتحديث مستند المستخدم في users (للمديرين والمشرفين والدعم الفني)
      final userDocRef = _firestore.collection('users').doc(delegateUid);
      final userSnap =
          await userDocRef.get().timeout(const Duration(seconds: 3));
      if (userSnap.exists) {
        await userDocRef.update({
          'requireReLogin': false,
          'reLoginCompletedAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 3));
      }
    } catch (e) {
      debugPrint('Error in clearReLoginFlag: $e');
    }
  }

  /// TAS-807: the super admin signs a delegate out of every chain through
  /// the callable `forceLogoutDelegatePerson` (the server matches every copy
  /// of the person by phone and national ID, stamps them, and writes the
  /// audit entry without the phone). Throws [ForceLogoutPersonException]
  /// with the reason when it fails (TAS-871).
  static Future<ForceLogoutPersonResult> forceLogoutDelegatePerson({
    required String delegateUid,
    required String organizationUID,
    required String companyUID,
    String? reason,
    FirebaseFunctions? functions,
  }) async {
    final orgId = organizationUID.isNotEmpty ? organizationUID : defaultOrgId;
    if (delegateUid.isEmpty || companyUID.isEmpty) {
      throw const ForceLogoutPersonException(ForceLogoutFailure.invalidTarget);
    }
    try {
      final fns = functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');
      final result = await fns
          .httpsCallable(CloudCallableNames.forceLogoutDelegatePerson)
          .call<dynamic>({
        'orgId': orgId,
        'compId': companyUID,
        'delegateId': delegateUid,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      });
      return ForceLogoutPersonResult.fromData(result.data);
    } on FirebaseFunctionsException catch (e) {
      final failure = forceLogoutFailureOf(e);
      // Code and reason only: never the details map or the SDK message.
      debugPrint('forceLogoutDelegatePerson failed: ${e.code} / ${failure.name}');
      throw ForceLogoutPersonException(failure);
    } catch (e) {
      debugPrint('forceLogoutDelegatePerson failed: ${e.runtimeType}');
      throw const ForceLogoutPersonException(ForceLogoutFailure.unknown);
    }
  }

  /// تسجيل خروج إجباري لجميع مناديب شركة محددة (Bulk Force Logout by Company)
  static Future<int> forceLogoutCompany({
    required String organizationUID,
    required String companyUID,
    String? companyName,
    String? reason,
    String? adminUid,
  }) async {
    final orgId = organizationUID.isNotEmpty ? organizationUID : defaultOrgId;
    if (companyUID.isEmpty) return 0;

    final defaultReason = reason ??
        'تم إنهاء جلسات مناديب الشركة من الإدارة لتحديث البيانات. يُرجى إعادة تسجيل الدخول.';

    try {
      // 1. تحديث مستند الشركة نفسه بختم زمني للخروج الجماعي
      await _firestore
          .collection('organizations')
          .doc(orgId)
          .collection('companies')
          .doc(companyUID)
          .update({
        'delegatesForceLogoutAt': FieldValue.serverTimestamp(),
        'forceLogoutReason': defaultReason,
        'forceLogoutBy': adminUid ?? 'super-admin',
      });

      // 2. جلب جميع مناديب الشركة وتحديثهم
      final delegatesSnap = await _firestore
          .collection('organizations')
          .doc(orgId)
          .collection('companies')
          .doc(companyUID)
          .collection('delegates')
          .get();

      if (delegatesSnap.docs.isEmpty) return 0;

      // تطبيق التحديثات على دفعات (حتى 400 وثيقة لكل batch)
      const batchLimit = 400;
      for (var i = 0; i < delegatesSnap.docs.length; i += batchLimit) {
        final chunk = delegatesSnap.docs.sublist(
          i,
          (i + batchLimit > delegatesSnap.docs.length)
              ? delegatesSnap.docs.length
              : i + batchLimit,
        );

        final batch = _firestore.batch();
        for (final doc in chunk) {
          batch.update(doc.reference, {
            'requireReLogin': true,
            'forceLogoutAt': FieldValue.serverTimestamp(),
            'forceLogoutReason': defaultReason,
            // TAS-875: an old id_card_changed code must not hide this reason.
            'forceLogoutCode': FieldValue.delete(),
            'forceLogoutBy': adminUid ?? 'super-admin',
          });
        }
        await batch.commit();
      }

      // توثيق في سجل الأمان
      _logSessionAction(
        actionType: 'إنهاء جلسات شركة كاملة (جماعي)',
        companyUID: companyUID,
        companyName: companyName,
        organizationUID: orgId,
        adminUid: adminUid,
        affectedCount: delegatesSnap.docs.length,
        reason: defaultReason,
      ).ignore();

      return delegatesSnap.docs.length;
    } catch (e) {
      debugPrint('Error in forceLogoutCompany: $e');
      return 0;
    }
  }

  /// تسجيل خروج إجباري طارئ لجميع المناديب في النظام بالكامل (Global Emergency Reset)
  static Future<bool> forceLogoutAllDelegates({
    String? adminUid,
    String? reason,
  }) async {
    final defaultReason = reason ??
        'تم تسجيل خروج شامل لجميع المناديب من قِبل السوبر أدمن لتحديث النظام. يُرجى إعادة تسجيل الدخول.';

    try {
      await _firestore.collection('system_config').doc('session_control').set({
        'globalForceLogoutBefore': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': adminUid ?? 'super-admin',
        'reason': defaultReason,
      }, SetOptions(merge: true));

      _logSessionAction(
        actionType: 'خروج طارئ عام لجميع المناديب (Global Reset)',
        adminUid: adminUid,
        reason: defaultReason,
      ).ignore();

      return true;
    } catch (e) {
      debugPrint('Error in forceLogoutAllDelegates: $e');
      return false;
    }
  }

  /// توثيق إجراءات الجلسات في سجل الأمان
  static Future<void> _logSessionAction({
    required String actionType,
    String? delegateUid,
    String? delegateName,
    String? delegatePhone,
    String? companyUID,
    String? companyName,
    String? organizationUID,
    String? adminUid,
    int? affectedCount,
    String? reason,
  }) async {
    try {
      await _firestore.collection('security_audit_logs').add({
        'actionType': actionType,
        'delegateUid': delegateUid,
        'delegateName': delegateName,
        'delegatePhone': delegatePhone,
        'companyUID': companyUID,
        'companyName': companyName,
        'organizationUID': organizationUID,
        'performedBy': adminUid ?? 'super-admin',
        'affectedCount': affectedCount ?? 1,
        'reason': reason,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'executed',
      });
    } catch (_) {}
  }
}
