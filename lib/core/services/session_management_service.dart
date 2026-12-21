import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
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

  /// TAS-1040: the session's own copy is gone on the server, but this live
  /// copy of the same person in the same company (another chain) passed the
  /// checks. The session moves to it instead of staying on the deleted path.
  final Delegate? liveCopy;

  const SessionVerificationResult({
    required this.isValid,
    this.reason,
    this.messageKind,
    this.adminReason,
    this.companyChanged = false,
    this.newCompanyUID,
    this.newCompanyName,
    this.liveCopy,
  });

  const SessionVerificationResult.valid()
    : isValid = true,
      reason = null,
      messageKind = null,
      adminReason = null,
      companyChanged = false,
      newCompanyUID = null,
      newCompanyName = null,
      liveCopy = null;

  /// TAS-1040: valid, on [liveCopy] instead of the deleted copy.
  const SessionVerificationResult.rebound(Delegate this.liveCopy)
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
  }) : isValid = false,
       liveCopy = null;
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
  final reason = details is Map
      ? (details['reason']?.toString().trim() ?? '')
      : '';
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

/// TAS-1037: what one snapshot of the delegate's own doc means for the
/// live session.
enum DelegateDocChange {
  /// Nothing to do (a normal update, or a doc missing from the cache only).
  none,

  /// The doc is held (suspended / rejected): sign out now.
  held,

  /// The server says the doc is gone: re-check before signing out.
  missing,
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

  /// TAS-1037: shown when the delegate was deleted from every chain.
  /// The words the delegate sees come from the ARB ([DelegateMessage.removed]).
  static const removedMessage =
      'الإدارة شالت حسابك من كل السلاسل، فالجلسة اتقفلت. لو ده غلط، كلّم المشرف.';

  /// TAS-1037: Firebase Auth codes that mean the refresh token is no longer
  /// accepted (revoked by `onDelegateLinkDeleted`, user disabled or
  /// deleted). Anything else (network, timeout, too many requests) keeps
  /// the session: a phone with no signal must never be signed out.
  static const revokedAuthCodes = {
    'user-token-expired',
    'user-disabled',
    'user-not-found',
    'invalid-user-token',
  };

  /// TAS-1037: true only when [refresh] (a forced ID token refresh) fails
  /// with one of [revokedAuthCodes], or fails and the SDK then dropped the
  /// user ([signedOutAfter]): Firebase Auth signs the user out only when the
  /// server refuses the refresh token, never on a network error. On the
  /// tashil-dev emulator (15 Dec) the revoked refresh signed the user out
  /// with a code outside the list, so the code alone is not enough.
  static Future<bool> tokenRevokedBy(
    Future<Object?> Function() refresh, {
    bool Function()? signedOutAfter,
  }) async {
    try {
      await refresh().timeout(sessionReadTimeout);
      return false;
    } on FirebaseAuthException catch (e) {
      debugPrint('TAS-1037 token refresh refused: ${e.code}');
      if (revokedAuthCodes.contains(e.code)) return true;
      return signedOutAfter?.call() ?? false;
    } on TimeoutException {
      return false;
    } catch (e) {
      debugPrint('TAS-1037 token refresh failed: ${e.runtimeType}');
      return signedOutAfter?.call() ?? false;
    }
  }

  /// TAS-1037: asks the server for a fresh ID token for the signed-in user.
  /// With no user there is nothing to refresh (TAS-583 / the auto-login
  /// user check handle that case).
  static Future<bool> authTokenRevoked({FirebaseAuth? auth}) async {
    final FirebaseAuth fa;
    final User? user;
    try {
      fa = auth ?? FirebaseAuth.instance;
      user = fa.currentUser;
    } catch (_) {
      return false;
    }
    if (user == null) return false;
    return tokenRevokedBy(
      () => user!.getIdToken(true),
      signedOutAfter: () => fa.currentUser == null,
    );
  }

  /// Statuses the server treats as a deleted copy
  /// (`DELETED_DELEGATE_STATUSES` in `functions/src/delegate_identity.ts`).
  static const deletedDelegateStatuses = {'deleted', 'removed', 'archived'};

  static bool _isLiveCopy(
    DocumentSnapshot<Map<String, dynamic>> doc,
    String excludePath,
  ) {
    if (!doc.exists || doc.reference.path == excludePath) return false;
    // Only chain copies (organizations/{o}/companies/{c}/delegates/{d}).
    final parts = doc.reference.path.split('/');
    if (parts.length != 6 ||
        parts[0] != 'organizations' ||
        parts[2] != 'companies') {
      return false;
    }
    final status = (doc.data()?['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    return !deletedDelegateStatuses.contains(status);
  }

  static String _companyOf(DocumentSnapshot<Map<String, dynamic>> doc) {
    final parts = doc.reference.path.split('/');
    final fromPath = parts.length == 6 ? parts[3] : '';
    if (fromPath.isNotEmpty) return fromPath;
    return (doc.data()?['companyUID'] ?? '').toString();
  }

  /// TAS-1037: the delegate's doc at [deletedPath] is gone on the server.
  /// The person's other live chain copies decide, read from the server only
  /// (a cached query could say "none" with no network):
  /// - a live copy in the same company (another chain): the person still
  ///   works here; that copy's hold / forced sign-out checks apply;
  /// - live copies only in other companies: the move message, as before;
  /// - none found (or a lookup failed): the server decides. Only a refused
  ///   forced token refresh (it revokes when no live copy is left) signs
  ///   out, with [DelegateMessage.removed]; anything else stays.
  static Future<SessionVerificationResult> _resolveMissingDelegateDoc({
    required FirebaseFirestore fs,
    required Delegate delegate,
    required String compId,
    required String deletedPath,
    required bool confirmedMissing,
    required Future<bool> Function() tokenRevoked,
    required DateTime? lastSignIn,
    required DateTime sessionStart,
  }) async {
    final lookups = <Query<Map<String, dynamic>> Function()>[
      if (delegate.phoneNumber.isNotEmpty) ...[
        () => fs
            .collectionGroup('delegates')
            .where('phoneNumber', isEqualTo: delegate.phoneNumber),
        () => fs
            .collectionGroup('delegates')
            .where('phone', isEqualTo: delegate.phoneNumber),
      ],
      if (delegate.uid.isNotEmpty)
        () => fs
            .collectionGroup('delegates')
            .where('uid', isEqualTo: delegate.uid),
    ];
    final live = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    await Future.wait(
      lookups.map((query) async {
        try {
          final snap = await query()
              .limit(20)
              .get(const GetOptions(source: Source.server))
              .timeout(sessionReadTimeout);
          for (final d in snap.docs) {
            if (_isLiveCopy(d, deletedPath)) live[d.reference.path] = d;
          }
        } catch (e) {
          // A failed lookup only hides copies; the token below still decides.
          debugPrint('TAS-1037 copy lookup failed: ${e.runtimeType}');
        }
      }),
    );

    // A copy in the same company (another chain): the person still works
    // here. Its own hold / forced sign-out still applies. TAS-1040: once the
    // own doc is confirmed gone, the session moves to that copy (state,
    // cache and live listener) instead of staying on the deleted path.
    // With several copies in the company, the first one that passes wins;
    // a held one signs out only when none passes.
    SessionVerificationResult? firstFailure;
    for (final d in live.values) {
      if (_companyOf(d) != compId) continue;
      final parts = d.reference.path.split('/');
      final result = await _checkLiveDelegateDoc(
        fs: fs,
        data: d.data() ?? const {},
        orgId: parts[1],
        compId: compId,
        lastSignIn: lastSignIn,
        sessionStart: sessionStart,
      );
      if (!result.isValid) {
        firstFailure ??= result;
        continue;
      }
      if (!confirmedMissing) return result;
      return SessionVerificationResult.rebound(liveCopyFrom(delegate, d));
    }
    if (firstFailure != null) return firstFailure;
    for (final d in live.values) {
      final newCompId = _companyOf(d);
      if (newCompId.isEmpty || newCompId == compId) continue;
      final newCompName = d.data()?['companyName'] as String? ?? '';
      return SessionVerificationResult.invalid(
        reason:
            'تم نقلك إلى شركة "$newCompName". يُرجى تسجيل الدخول برقم الهاتف والرقم القومي لاعتماد بياناتك الجديدة.',
        companyChanged: true,
        newCompanyUID: newCompId,
        newCompanyName: newCompName,
      );
    }
    if (!confirmedMissing || live.isNotEmpty) {
      return const SessionVerificationResult.valid();
    }
    // No live copy this app can see. The server is the judge: it revokes
    // the refresh token only when it counts no live copy left
    // (onDelegateLinkDeleted), with lookups this app cannot run (the same
    // doc id under every company). Not revoked (yet) = stay; the live
    // listener checks again a few times while the server catches up.
    if (!await tokenRevoked()) {
      return const SessionVerificationResult.valid();
    }
    return const SessionVerificationResult.invalid(
      reason: removedMessage,
      messageKind: DelegateMessage.removed,
    );
  }

  /// TAS-1040: the session's [current] delegate moved to the live chain
  /// copy [doc] of the same person (the session's own copy was deleted).
  /// The copy's own fields win, its role included (like the login's copy
  /// list); the path decides the chain, company and id, and the person-wide
  /// values the session already merged (every chain name, the oldest
  /// creation date) stay.
  static Delegate liveCopyFrom(
    Delegate current,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final parts = doc.reference.path.split('/');
    final data = doc.data() ?? const <String, dynamic>{};
    var copy = DelegateModel.fromJson(data, parts[5]).copyWith(
      uid: parts[5],
      organizationUID: parts[1],
      companyUID: parts[3],
      allOrganizationNames: current.allOrganizationNames,
      createdAt: current.createdAt,
    );
    if (copy.organizationName.trim().isEmpty) {
      copy = copy.copyWith(organizationName: current.organizationName);
    }
    if (copy.companyName.trim().isEmpty) {
      copy = copy.copyWith(companyName: current.companyName);
    }
    // Found by the same phone (or uid): a copy with only the legacy `phone`
    // field, or no national ID, is still this person.
    if (copy.phoneNumber.trim().isEmpty) {
      copy = copy.copyWith(phoneNumber: current.phoneNumber);
    }
    if (copy.nationalityID.trim().isEmpty) {
      copy = copy.copyWith(nationalityID: current.nationalityID);
    }
    return copy;
  }

  /// TAS-1037: what the live listener does with one snapshot of the
  /// delegate's own doc. A doc missing from the cache proves nothing (cache
  /// eviction, offline start); only the server saying it is gone counts, and
  /// even then the caller re-checks before signing out (another chain copy,
  /// a move, a delete-then-recreate race).
  static DelegateDocChange classifyDelegateSnapshot({
    required bool exists,
    required bool isFromCache,
    Map<String, dynamic>? data,
  }) {
    if (!exists || data == null) {
      return isFromCache ? DelegateDocChange.none : DelegateDocChange.missing;
    }
    return isHeldSnapshot(data)
        ? DelegateDocChange.held
        : DelegateDocChange.none;
  }

  /// TAS-1040: the [FirestoreSessionSubscriptions] key of the live listener.
  static const delegateHoldWatchKey = 'delegate_hold';

  /// TAS-1040: the Firestore path of [delegate]'s chain copy, the one the
  /// live listener and the session checks read.
  static String delegateDocPath(Delegate delegate) {
    final orgId = delegate.organizationUID.isNotEmpty
        ? delegate.organizationUID
        : defaultOrgId;
    return 'organizations/$orgId/companies/${delegate.companyUID}'
        '/delegates/${delegate.uid}';
  }

  /// Live listener: signs the delegate out when the document becomes held,
  /// and reports [onMissing] when the server says the document is gone
  /// (TAS-1037). Registered under [FirestoreSessionSubscriptions] so
  /// AuthBloc can cancel it before [FirebaseAuth.signOut].
  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  watchDelegateStatus({
    required Delegate delegate,
    required void Function(String reason, DelegateMessage kind) onHeld,
    void Function()? onMissing,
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
          switch (classifyDelegateSnapshot(
            exists: snap.exists,
            isFromCache: snap.metadata.isFromCache,
            data: data,
          )) {
            case DelegateDocChange.held:
              onHeld(heldMessageFor(data), heldDelegateMessage(data));
            case DelegateDocChange.missing:
              onMissing?.call();
            case DelegateDocChange.none:
              break;
          }
        }, onError: (_) {});
    // TAS-1040: one key for the session, so watching another chain copy
    // (a switch, or a rebind after the own copy was deleted) replaces the
    // old listener even when the copies' doc ids differ.
    FirestoreSessionSubscriptions.instance.register(delegateHoldWatchKey, sub);
    return sub;
  }

  /// TAS-273: when this device's session started. A forced logout applies
  /// only to sessions that started before it. `delegate.createdAt` is the
  /// oldest copy's creation date, so comparing with it logged the delegate
  /// out on every launch, forever. Firebase Auth's last sign-in time moves
  /// on every login (delegateLoginV2 custom token / staff password).
  static DateTime sessionStartedAt(
    Delegate delegate, {
    DateTime? authLastSignIn,
  }) {
    return authLastSignIn ?? delegate.createdAt;
  }

  /// TAS-273: true when a reset stamp lands after this session started.
  static bool forceLogoutApplies(DateTime? resetAt, DateTime sessionStart) {
    return resetAt != null && resetAt.isAfter(sessionStart);
  }

  /// TAS-1073: how long reading the ID token may take before the session
  /// check falls back to `metadata.lastSignInTime`.
  static Duration authTimeReadTimeout = const Duration(seconds: 3);

  /// TAS-1073: when this device's session started, from the ID token's
  /// `auth_time`. Google writes it on every sign-in (custom token or
  /// password) with its own clock, while `metadata.lastSignInTime` is not
  /// moved for a sign-in a couple of minutes after the previous one: a
  /// delegate who signed in again right after a forced sign-out kept the old
  /// time and was signed out a second time. The token is the cached one
  /// (no network unless it expired); a failure or a slow read falls back to
  /// the metadata time.
  static Future<DateTime?> _authLastSignIn() async {
    final User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
    if (user == null) return null;
    DateTime? metadataTime() {
      try {
        return user!.metadata.lastSignInTime;
      } catch (_) {
        return null;
      }
    }

    try {
      final token = await user.getIdTokenResult().timeout(authTimeReadTimeout);
      return sessionStartFromAuthTime(token.authTime) ?? metadataTime();
    } catch (_) {
      return metadataTime();
    }
  }

  /// TAS-1073: `auth_time` has whole seconds; the sign-in happened somewhere
  /// in that second. Use its end, so a stamp written just before the
  /// sign-in, in the same second, does not count as after it.
  static DateTime? sessionStartFromAuthTime(DateTime? authTime) {
    if (authTime == null) return null;
    final second = DateTime.fromMillisecondsSinceEpoch(
      authTime.millisecondsSinceEpoch ~/ 1000 * 1000,
      isUtc: authTime.isUtc,
    );
    return second.add(const Duration(milliseconds: 999));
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

  /// TAS-879: the exact sentence the server writes with
  /// [idCardChangedLogoutCode] (`ID_CARD_CHANGED_LOGOUT_MESSAGE` in
  /// `functions/src/force_logout_logic.ts`; a test keeps the two equal).
  /// Shipped builds compare against this text, so the server sentence is
  /// frozen: rewording it turns the ID card message off in those builds
  /// (they fall back to the sign-in-again title with the stored text).
  static const idCardChangedLogoutMessage =
      'بطاقتك اتغيرت ومستنية مراجعة الإدارة. هتقدر تدخل أول ما تتراجع.';

  /// TAS-875: what the delegate is told for a forced sign-out on [data] (a
  /// delegate or company doc). `forceLogoutCode` `id_card_changed` gives the
  /// app's own localized words, never the stored text. Otherwise the
  /// admin's reason under the fixed title, unless it looks like a code
  /// (then [defaultReason]).
  ///
  /// TAS-879: the code is trusted only while `forceLogoutReason` is still the
  /// server's ID card sentence. A later sign-out that writes its own reason
  /// on the delegate doc without clearing the code (the 1.15.1 super-admin
  /// `forceLogoutDelegate`, or its `forceLogoutCompany` loop over the
  /// company's delegate docs, or a best-effort clear that failed) shows that
  /// reason, not «your ID card changed». No writer puts the code on a company
  /// doc; the same rule applies there anyway. [reason] is the text for the kind,
  /// so callers do not work it out again.
  static ({DelegateMessage kind, String? adminReason, String reason})
  forcedSignOutMessage(
    Map<String, dynamic> data, {
    String defaultReason = companyLogoutDefaultReason,
  }) {
    final raw = data['forceLogoutReason'];
    final stored = raw is String ? raw : null;
    if (data['forceLogoutCode'] == idCardChangedLogoutCode &&
        stored?.trim() == idCardChangedLogoutMessage) {
      return (
        kind: DelegateMessage.idCardChanged,
        adminReason: null,
        reason: idCardChangedLogoutMessage,
      );
    }
    final adminReason = looksLikeCode(stored) ? null : stored;
    return (
      kind: DelegateMessage.signInAgain,
      adminReason: adminReason,
      reason: adminReason ?? defaultReason,
    );
  }

  /// Default body when a delegate's own doc carries the sign-out.
  static const companyLogoutDefaultReason =
      'تم إنهاء جلستك من الإدارة لتحديث بيانات الشركة. يُرجى إعادة تسجيل الدخول برقم الهاتف والرقم القومي.';

  /// Default body when the company doc signs out all its delegates.
  static const companyWideLogoutDefaultReason =
      'تم إنهاء جلسات مناديب الشركة لتحديث البيانات. يُرجى تسجيل الدخول برقم الهاتف والرقم القومي.';

  /// The checks on a delegate doc that exists (held, forced sign-out on the
  /// doc, company-wide sign-out). Used for the session's own doc and, since
  /// TAS-1037, for a surviving copy in the same company when the session's
  /// doc was deleted, so a hold on that copy still signs out.
  static Future<SessionVerificationResult> _checkLiveDelegateDoc({
    required FirebaseFirestore fs,
    required Map<String, dynamic> data,
    required String orgId,
    required String compId,
    required DateTime? lastSignIn,
    required DateTime sessionStart,
  }) async {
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
        reason: message.reason,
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
          final message = forcedSignOutMessage(
            compData,
            defaultReason: companyWideLogoutDefaultReason,
          );
          return SessionVerificationResult.invalid(
            reason: message.reason,
            messageKind: message.kind,
            adminReason: message.adminReason,
          );
        }
      }
    }

    return const SessionVerificationResult.valid();
  }

  /// فحص صلاحية جلسة المندوب المسجل محلياً
  static Future<SessionVerificationResult> checkSessionStatus({
    required Delegate delegate,
    DateTime? authLastSignIn,
    FirebaseFirestore? firestore,
    Future<bool> Function()? tokenRevoked,
  }) async {
    final lastSignIn = authLastSignIn ?? await _authLastSignIn();
    final sessionStart = sessionStartedAt(delegate, authLastSignIn: lastSignIn);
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
                reason:
                    gData['reason'] as String? ??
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
          return await _checkLiveDelegateDoc(
            fs: fs,
            data: delegateDoc.data()!,
            orgId: orgId,
            compId: compId,
            lastSignIn: lastSignIn,
            sessionStart: sessionStart,
          );
        }
        // TAS-1037: missing from the cache only (offline start, evicted
        // doc) proves nothing.
        if (delegateDoc.metadata.isFromCache) {
          return const SessionVerificationResult.valid();
        }
      }

      // 3. TAS-1037: the doc is gone on the server (or there is no company).
      // The person's other live copies decide: same company = stays, other
      // company = moved, none = deleted from every chain.
      return await _resolveMissingDelegateDoc(
        fs: fs,
        delegate: delegate,
        compId: compId,
        deletedPath: delegateDocPath(delegate),
        confirmedMissing: compId.isNotEmpty,
        tokenRevoked: tokenRevoked ?? authTokenRevoked,
        lastSignIn: lastSignIn,
        sessionStart: sessionStart,
      );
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

        final docSnap = await delegateDocRef.get().timeout(
          const Duration(seconds: 3),
        );
        if (docSnap.exists) {
          await delegateDocRef
              .update({
                'requireReLogin': false,
                'reLoginCompletedAt': FieldValue.serverTimestamp(),
              })
              .timeout(const Duration(seconds: 3));
          return;
        }
      }

      // 2. التحقق وتحديث مستند المستخدم في users (للمديرين والمشرفين والدعم الفني)
      final userDocRef = _firestore.collection('users').doc(delegateUid);
      final userSnap = await userDocRef.get().timeout(
        const Duration(seconds: 3),
      );
      if (userSnap.exists) {
        await userDocRef
            .update({
              'requireReLogin': false,
              'reLoginCompletedAt': FieldValue.serverTimestamp(),
            })
            .timeout(const Duration(seconds: 3));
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
      final fns =
          functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');
      final result = await fns
          .httpsCallable(CloudCallableNames.forceLogoutDelegatePerson)
          .call<dynamic>({
            'orgId': orgId,
            'compId': companyUID,
            'delegateId': delegateUid,
            if (reason != null && reason.trim().isNotEmpty)
              'reason': reason.trim(),
          });
      return ForceLogoutPersonResult.fromData(result.data);
    } on FirebaseFunctionsException catch (e) {
      final failure = forceLogoutFailureOf(e);
      // Code and reason only: never the details map or the SDK message.
      debugPrint(
        'forceLogoutDelegatePerson failed: ${e.code} / ${failure.name}',
      );
      throw ForceLogoutPersonException(failure);
    } catch (e) {
      debugPrint('forceLogoutDelegatePerson failed: ${e.runtimeType}');
      throw const ForceLogoutPersonException(ForceLogoutFailure.unknown);
    }
  }

  // TAS-901: the bulk logout by company moved to CompanyBulkLogout
  // (company_bulk_logout.dart): all the company's chains, a result per chain,
  // and no fallback to the default chain.

  /// تسجيل خروج إجباري طارئ لجميع المناديب في النظام بالكامل (Global Emergency Reset)
  static Future<bool> forceLogoutAllDelegates({
    String? adminUid,
    String? reason,
  }) async {
    final defaultReason =
        reason ??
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
