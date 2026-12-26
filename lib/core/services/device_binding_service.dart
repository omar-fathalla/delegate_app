import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// نتيجة التحقق من بصمة الجهاز
enum DeviceVerificationStatus {
  allowed, // الجهاز مطابق ومصرح له
  boundNew, // تم ربط الجهاز الحالي كجهاز معتمد لأول مرة
  mismatched, // الجهاز غير مطابق لجهاز المندوب المعتمد
  bypassed, // تم التجاوز للرتب الإدارية والمشرفين
}

class DeviceVerificationResult {
  final DeviceVerificationStatus status;
  final String? boundDeviceModel;
  final String? currentDeviceModel;
  final String? currentDeviceId;
  final String? message;

  const DeviceVerificationResult({
    required this.status,
    this.boundDeviceModel,
    this.currentDeviceModel,
    this.currentDeviceId,
    this.message,
  });

  bool get isAllowed =>
      status == DeviceVerificationStatus.allowed ||
      status == DeviceVerificationStatus.boundNew ||
      status == DeviceVerificationStatus.bypassed;

  bool get isMismatched => status == DeviceVerificationStatus.mismatched;
}

/// TAS-545: the unbind request is no longer pending (the server closed it
/// after a bind, or another supervisor decided it), so it takes no decision.
class UnbindRequestClosedException implements Exception {
  const UnbindRequestClosedException(this.status);

  /// The status the request has now ('' when the doc is gone).
  final String status;

  @override
  String toString() => 'UnbindRequestClosedException($status)';
}

/// خدمة ربط وقفل أجهزة المناديب بالعتاد ومنع فتح الحسابات من أجهزة أخرى
class DeviceBindingService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final DeviceInfoPlugin _deviceInfoPlugin = DeviceInfoPlugin();

  /// TAS-261: Android's Settings.Secure.ANDROID_ID through MainActivity.
  static const MethodChannel _deviceIdChannel = MethodChannel(
    'tashil/device_id',
  );

  /// Prefix of the new Android device id, so the server can tell it from the
  /// legacy Build.ID value and migrate an old binding once.
  static const String androidIdPrefix = 'aid_';

  /// Pure choice of the ids for tests: [androidId] may be empty when the
  /// platform call fails, then the legacy Build.ID stays the device id.
  static Map<String, String> androidIds({
    required String androidId,
    required String buildId,
  }) {
    final aid = androidId.trim();
    final legacy = buildId.trim();
    if (aid.isEmpty) return {'deviceId': legacy, 'legacyDeviceId': ''};
    return {'deviceId': '$androidIdPrefix$aid', 'legacyDeviceId': legacy};
  }

  /// TAS-409: prefix of the iOS id kept in the Keychain. The value is
  /// `ikc_` + the identifierForVendor of the install that made it, so it
  /// survives an uninstall while the IDFV changes.
  static const String iosKeychainPrefix = 'ikc_';

  static const String _iosKeychainKey = 'tashil_device_id_v1';

  /// An iOS identifierForVendor: a plain UUID with no prefix (as `isIdfv` on
  /// the server).
  static final RegExp _idfvPattern = RegExp(
    r'^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$',
    caseSensitive: false,
  );

  /// ThisDeviceOnly: a backup restored on another iPhone does not carry the
  /// id (and so the binding) to that phone. Not synchronizable (no iCloud).
  static const FlutterSecureStorage _keychain = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// TAS-409: choice of the iOS ids, with the Keychain passed in for tests.
  ///
  /// - A stored `ikc_` id is the device id; the IDFV goes as the legacy id so
  ///   the server can move an IDFV binding once.
  /// - No stored id: write `ikc_<IDFV>`, read it back, and use it only when
  ///   the read-back is the same value.
  /// - Any Keychain error (read, write or a different read-back): send the
  ///   IDFV alone, as before, and never a fresh `ikc_` id.
  /// - No IDFV: empty ids, so the caller keeps its `uuid_` fallback.
  static Future<Map<String, String>> iosIds({
    required String identifierForVendor,
    required Future<String?> Function() readKeychain,
    required Future<void> Function(String value) writeKeychain,
  }) async {
    final vendor = identifierForVendor.trim();
    if (vendor.isEmpty) return {'deviceId': '', 'legacyDeviceId': ''};
    final vendorOnly = {'deviceId': vendor, 'legacyDeviceId': ''};

    String stored;
    try {
      stored = (await readKeychain())?.trim() ?? '';
    } catch (e) {
      debugPrint('Keychain read failed, using IDFV: $e');
      return vendorOnly;
    }
    if (stored.startsWith(iosKeychainPrefix) &&
        stored.length > iosKeychainPrefix.length) {
      return {'deviceId': stored, 'legacyDeviceId': vendor};
    }

    final created = '$iosKeychainPrefix$vendor';
    try {
      await writeKeychain(created);
      final readBack = (await readKeychain())?.trim() ?? '';
      if (readBack == created) {
        return {'deviceId': created, 'legacyDeviceId': vendor};
      }
      debugPrint('Keychain read-back differs, using IDFV');
    } catch (e) {
      debugPrint('Keychain write failed, using IDFV: $e');
    }
    return vendorOnly;
  }

  /// True when [boundDeviceId] is this device: the current id, or (until the
  /// server migrates the binding) the legacy Android Build.ID or iOS IDFV.
  /// Mirrors `decideDeviceBinding` on the server.
  static bool isSameDevice({
    required String boundDeviceId,
    required String currentDeviceId,
    String legacyDeviceId = '',
  }) {
    final bound = boundDeviceId.trim();
    if (bound.isEmpty) return false;
    final current = currentDeviceId.trim();
    if (bound == current) return true;
    // TAS-409: an old build, or a Keychain error, sends the IDFV that the
    // bound ikc_ id was made from (same install).
    if (current.isNotEmpty && bound == '$iosKeychainPrefix$current')
      return true;
    // TAS-409: an IDFV binding whose ikc_ id was made on an earlier install
    // (the server moves it once: requested === "ikc_" + stored).
    if (_idfvPattern.hasMatch(bound) && current == '$iosKeychainPrefix$bound')
      return true;
    final legacy = legacyDeviceId.trim();
    return legacy.isNotEmpty &&
        !bound.startsWith(androidIdPrefix) &&
        !bound.startsWith(iosKeychainPrefix) &&
        bound == legacy;
  }

  /// رقم الدعم الفني المعتمد لفك ربط الأجهزة
  static const String technicalSupportPhone = '01211857725';

  /// استخراج بصمة ومعلومات العتاد للجهاز الحالي
  static Future<Map<String, String>> getCurrentDeviceDetails() async {
    String deviceId = '';
    String legacyDeviceId = '';
    String deviceModel = 'Unknown Device';
    String brand = '';
    String osVersion = '';

    try {
      if (kIsWeb) {
        deviceId = 'web_browser';
        deviceModel = 'Web Browser';
        brand = 'Browser';
        osVersion = 'Web';
      } else if (Platform.isAndroid) {
        final androidInfo = await _deviceInfoPlugin.androidInfo;
        String androidId = '';
        try {
          androidId =
              (await _deviceIdChannel.invokeMethod<String>('androidId')) ?? '';
        } catch (_) {}
        final ids = androidIds(androidId: androidId, buildId: androidInfo.id);
        deviceId = ids['deviceId']!;
        legacyDeviceId = ids['legacyDeviceId']!;
        brand = androidInfo.brand;
        final model = androidInfo.model;
        deviceModel = brand.isNotEmpty ? '$brand $model'.trim() : model;
        osVersion =
            'Android ${androidInfo.version.release} (SDK ${androidInfo.version.sdkInt})';
      } else if (Platform.isIOS) {
        final iosInfo = await _deviceInfoPlugin.iosInfo;
        final ids = await iosIds(
          identifierForVendor: iosInfo.identifierForVendor ?? '',
          readKeychain: () => _keychain.read(key: _iosKeychainKey),
          writeKeychain: (value) =>
              _keychain.write(key: _iosKeychainKey, value: value),
        );
        deviceId = ids['deviceId']!;
        legacyDeviceId = ids['legacyDeviceId']!;
        brand = 'Apple';
        final name = iosInfo.name;
        final model = iosInfo.model;
        deviceModel = name.isNotEmpty ? name : model;
        osVersion = 'iOS ${iosInfo.systemVersion}';
      } else {
        deviceId = 'desktop_platform';
        deviceModel = 'Desktop';
      }
    } catch (e) {
      debugPrint('Error reading device info: $e');
    }

    // Fallback if deviceId is somehow empty
    if (deviceId.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      var persistentId = prefs.getString('persistent_app_device_uuid');
      if (persistentId == null || persistentId.isEmpty) {
        persistentId = const Uuid().v4();
        await prefs.setString('persistent_app_device_uuid', persistentId);
      }
      deviceId = 'uuid_$persistentId';
    }

    return {
      'deviceId': deviceId.trim(),
      'legacyDeviceId': legacyDeviceId.trim(),
      'deviceModel': deviceModel.trim(),
      'brand': brand.trim(),
      'osVersion': osVersion.trim(),
    };
  }

  /// التحقق من مطابقة الجهاز أو ربطه تلقائياً لأول مرة
  static Future<DeviceVerificationResult> verifyOrBindDevice({
    required Delegate delegate,
  }) async {
    // Web never reads a device id, compares a binding, or writes one.
    if (!WebRuntimePolicy.delegateDeviceBindingEnabled) {
      return const DeviceVerificationResult(
        status: DeviceVerificationStatus.bypassed,
        message: 'تم تجاوز فحص الجهاز على الويب',
      );
    }

    // 1. استثناء الرتب الإدارية والمشرفين (الحماية تطبق فقط على المندوب)
    if (delegate.role != UserRole.delegate) {
      return const DeviceVerificationResult(
        status: DeviceVerificationStatus.bypassed,
        message: 'تم تجاوز فحص الجهاز للرتب الإدارية',
      );
    }

    // 2. استخراج بيانات الجهاز الحالي
    final deviceDetails = await getCurrentDeviceDetails();
    final currentDeviceId = deviceDetails['deviceId'] ?? '';
    final legacyDeviceId = deviceDetails['legacyDeviceId'] ?? '';
    final currentDeviceModel = deviceDetails['deviceModel'] ?? 'جهاز غير معروف';

    final boundDeviceId = delegate.boundDeviceId?.trim() ?? '';
    final boundDeviceModel = delegate.boundDeviceModel?.trim() ?? '';

    // The server binds on delegateLoginV2. An empty field means there is no
    // legacy binding to compare (or the mirror has not arrived). Do not write
    // the binding from the client.
    if (boundDeviceId.isEmpty ||
        isSameDevice(
          boundDeviceId: boundDeviceId,
          currentDeviceId: currentDeviceId,
          legacyDeviceId: legacyDeviceId,
        )) {
      return DeviceVerificationResult(
        status: boundDeviceId.isEmpty
            ? DeviceVerificationStatus.boundNew
            : DeviceVerificationStatus.allowed,
        boundDeviceModel: boundDeviceModel,
        currentDeviceModel: currentDeviceModel,
        currentDeviceId: currentDeviceId,
      );
    }

    // 5. الحالة الثالثة: محاولة فتح من جهاز مختلف! (Device Mismatch / Unauthorized)
    debugPrint(
      'UNAUTHORIZED DEVICE MISMATCH for delegate: ${delegate.fullName}. Bound: $boundDeviceModel ($boundDeviceId) vs Current: $currentDeviceModel ($currentDeviceId)',
    );

    // توثيق المحاولة في سجل الأمان وكشف التزييف تلقائياً
    _logUnauthorizedDeviceAttempt(
      delegate: delegate,
      boundDeviceModel: boundDeviceModel,
      currentDeviceModel: currentDeviceModel,
      currentDeviceId: currentDeviceId,
    ).ignore();

    return DeviceVerificationResult(
      status: DeviceVerificationStatus.mismatched,
      boundDeviceModel: boundDeviceModel.isNotEmpty
          ? boundDeviceModel
          : 'جهاز معتمد سابق',
      currentDeviceModel: currentDeviceModel,
      currentDeviceId: currentDeviceId,
      message:
          'هذا الحساب مقترن بجهاز آخر ($boundDeviceModel). يُرجى استخدام جهازك المعتمد أو التواصل مع الدعم الفني.',
    );
  }

  /// يسجّل موافقة فورية على فك الربط. تسجيل الدخول التالي يعيد الربط.
  static Future<void> resetDelegateDeviceBinding({
    required String delegateUid,
    String? organizationUID,
    String? companyUID,
    String? adminUid,
  }) async {
    final requestRef = _firestore.collection('device_unbind_requests').doc();
    await requestRef.set({
      'id': requestRef.id,
      'delegateUid': delegateUid,
      'organizationUID': organizationUID ?? '',
      'companyUID': companyUID ?? '',
      'status': 'approved',
      'reason': 'فك الربط من الإدارة',
      'createdAt': FieldValue.serverTimestamp(),
      'resolvedAt': FieldValue.serverTimestamp(),
      'resolvedBy': adminUid ?? 'admin',
      'requestedDeviceId': '',
    });
    try {
      await _clearMirroredBinding(
        delegateUid: delegateUid,
        organizationUID: organizationUID,
        companyUID: companyUID,
        adminUid: adminUid,
      );
    } catch (e) {
      debugPrint(
        'Mirrored device fields were left for the server to replace: $e',
      );
    }
  }

  static Future<void> _clearMirroredBinding({
    required String delegateUid,
    String? organizationUID,
    String? companyUID,
    String? adminUid,
    FirebaseFirestore? firestore,
  }) async {
    final resetData = {
      'boundDeviceId': FieldValue.delete(),
      'boundDeviceModel': FieldValue.delete(),
      'boundDeviceBrand': FieldValue.delete(),
      'boundDeviceOs': FieldValue.delete(),
      'deviceBoundAt': FieldValue.delete(),
      'isDeviceLocked': false,
      'deviceResetAt': FieldValue.serverTimestamp(),
      'deviceResetBy': adminUid ?? 'admin',
    };

    if (organizationUID != null &&
        organizationUID.isNotEmpty &&
        companyUID != null &&
        companyUID.isNotEmpty) {
      final docRef = (firestore ?? _firestore)
          .collection('organizations')
          .doc(organizationUID)
          .collection('companies')
          .doc(companyUID)
          .collection('delegates')
          .doc(delegateUid);

      await docRef.update(resetData);
      return;
    }

    // TAS-75: no unscoped collection-group scan to find the doc. The rules
    // deny that list, and the approved device_unbind_requests doc already
    // tells the server to replace the binding.
    debugPrint(
      'Device binding mirror skipped for $delegateUid: no org/company.',
    );
  }

  static Future<void> _logUnauthorizedDeviceAttempt({
    required Delegate delegate,
    required String boundDeviceModel,
    required String currentDeviceModel,
    required String currentDeviceId,
  }) async {
    try {
      final docRef = _firestore.collection('security_audit_logs').doc();
      final now = DateTime.now();

      await docRef.set({
        'id': docRef.id,
        'delegateUid': delegate.uid,
        'delegateName': delegate.fullName.isNotEmpty
            ? delegate.fullName
            : '${delegate.firstName} ${delegate.lastName}'.trim(),
        'delegatePhone': delegate.phoneNumber,
        'organizationUID': delegate.organizationUID,
        'companyUID': delegate.companyUID,
        'companyName': delegate.companyName,
        'branchName': 'محاولة تبديل جهاز',
        'actionType': 'محاولة تسجيل دخول من جهاز غير مصرح به',
        'deviceModel': currentDeviceModel,
        'currentDeviceId': currentDeviceId,
        'boundDeviceModel': boundDeviceModel,
        'violationType': 'unauthorized_device_mismatch',
        'violationTitle': 'محاولة فتح الحساب من هاتف غير مقترن',
        'isMocked': false,
        'timestamp': FieldValue.serverTimestamp(),
        'realTimestamp': now.toIso8601String(),
        'createdAt': now.toIso8601String(),
        'status': 'blocked',
      });
    } catch (_) {}
  }

  /// التحقق مما إذا كان لدى المندوب طلب فك ارتباط معلق حالياً.
  /// `delegateLoginV2` auto-upserts a pending doc on a device mismatch.
  static Future<bool> hasPendingUnbindRequest(String delegateUid) async {
    try {
      return await _pendingUnbindExists(delegateUid);
    } catch (e) {
      debugPrint('Error checking pending unbind request: $e');
      return false;
    }
  }

  static Future<bool> _pendingUnbindExists(String delegateUid) async {
    final snap = await _firestore
        .collection('device_unbind_requests')
        .where('delegateUid', isEqualTo: delegateUid)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
  }

  /// إرسال طلب فك ارتباط الجهاز القديم من قبل المندوب.
  ///
  /// Idempotent with `delegateLoginV2`: if a pending request already
  /// exists (including one the server upserted on mismatch), this does
  /// not create a second document and returns false. If the pending
  /// lookup fails, it also skips create so a second request cannot be
  /// written by accident.
  static Future<bool> submitUnbindRequest({
    required Delegate delegate,
    String? currentDeviceModel,
    String? currentDeviceId,
    String? reason,
  }) async {
    try {
      try {
        if (await _pendingUnbindExists(delegate.uid)) return false;
      } catch (e) {
        debugPrint('Error checking pending unbind request before submit: $e');
        return false;
      }

      String devModel = currentDeviceModel ?? '';
      String devId = currentDeviceId ?? '';
      if (devModel.isEmpty || devId.isEmpty) {
        final details = await getCurrentDeviceDetails();
        if (devModel.isEmpty)
          devModel = details['deviceModel'] ?? 'Unknown Device';
        if (devId.isEmpty) devId = details['deviceId'] ?? '';
      }

      final docRef = _firestore.collection('device_unbind_requests').doc();
      await docRef.set({
        'id': docRef.id,
        'delegateUid': delegate.uid,
        'delegateName': delegate.fullName.isNotEmpty
            ? delegate.fullName
            : '${delegate.firstName} ${delegate.lastName}'.trim(),
        'delegatePhone': delegate.phoneNumber,
        'organizationUID': delegate.organizationUID,
        'companyUID': delegate.companyUID,
        'companyName': delegate.companyName,
        'boundDeviceId': delegate.boundDeviceId ?? '',
        'boundDeviceModel': delegate.boundDeviceModel ?? '',
        'requestedDeviceModel': devModel,
        'requestedDeviceId': devId,
        'status': 'pending',
        'reason': reason ?? 'طلب فك ارتباط الجهاز القديم لاستبدال الهاتف',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      debugPrint('Error submitting unbind request: $e');
      rethrow;
    }
  }

  /// The caller's own `organizationUID` / `companyUID` from a users doc.
  @visibleForTesting
  static Map<String, String> callerTenantFields(Map<String, dynamic> user) {
    String pick(String a, String b) {
      final v = (user[a] ?? user[b] ?? '').toString().trim();
      return v == 'all' ? '' : v;
    }

    final org = pick('organizationUID', 'organizationId');
    final co = pick('companyUID', 'companyId');
    return {
      if (org.isNotEmpty) 'organizationUID': org,
      if (co.isNotEmpty) 'companyUID': co,
    };
  }

  /// TAS-545: write a decision only while the request is still pending.
  /// The server may have closed it (`cancelled` after a bind) or another
  /// supervisor may have decided it while this card was open; a blind update
  /// would reopen it as approved with no notification and no end.
  static Future<void> _decidePendingRequest(
    FirebaseFirestore db,
    String requestId,
    Map<String, dynamic> decision,
  ) {
    final ref = db.collection('device_unbind_requests').doc(requestId);
    return db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final status = snap.exists
          ? (snap.data()?['status'] ?? '').toString()
          : '';
      if (status != 'pending') throw UnbindRequestClosedException(status);
      tx.update(ref, decision);
    });
  }

  /// الموافقة على طلب فك الارتباط من قِبل الإدارة
  ///
  /// Throws [UnbindRequestClosedException] when the request is not pending.
  static Future<void> approveUnbindRequest({
    required String requestId,
    required String delegateUid,
    String? organizationUID,
    String? companyUID,
    required String adminUid,
    required String adminName,
    FirebaseFirestore? firestore,
  }) async {
    final db = firestore ?? _firestore;
    // TAS-545: decide first; a request that is no longer pending throws here
    // and clears nothing. If the delegate binds right after the approval, the
    // mirror cleared below is written again on the next login
    // (delegateLoginV2 mirrors the bound device on every login).
    await _decidePendingRequest(db, requestId, {
      'status': 'approved',
      'resolvedAt': FieldValue.serverTimestamp(),
      'resolvedBy': adminUid,
      'resolvedByName': adminName,
      // TAS-371: the server (onUnbindRequestDecided) tells the delegate.
      'notifyByServer': true,
    });

    // 2. فك ربط جهاز المندوب (mirror only; the server holds the binding)
    try {
      await _clearMirroredBinding(
        delegateUid: delegateUid,
        organizationUID: organizationUID,
        companyUID: companyUID,
        adminUid: adminUid,
        firestore: db,
      );
    } catch (e) {
      debugPrint(
        'Mirrored device fields were left for the server to replace: $e',
      );
    }
  }

  /// رفض طلب فك الارتباط من قِبل الإدارة
  ///
  /// Throws [UnbindRequestClosedException] when the request is not pending.
  static Future<void> rejectUnbindRequest({
    required String requestId,
    required String delegateUid,
    required String adminUid,
    required String adminName,
    String? reason,
    FirebaseFirestore? firestore,
  }) async {
    final rejectMsg = reason?.trim().isNotEmpty == true
        ? reason!.trim()
        : 'تم رفض طلب فك ارتباط الجهاز من قبل الإدارة';

    // 1. تحديث حالة الطلب إلى مرفوض
    await _decidePendingRequest(firestore ?? _firestore, requestId, {
      'status': 'rejected',
      'rejectReason': rejectMsg,
      'resolvedAt': FieldValue.serverTimestamp(),
      'resolvedBy': adminUid,
      'resolvedByName': adminName,
      // TAS-371: the server (onUnbindRequestDecided) tells the delegate.
      'notifyByServer': true,
    });
  }
}
