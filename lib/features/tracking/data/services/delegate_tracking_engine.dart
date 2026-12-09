import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';
import 'dart:async';
import 'package:battery_plus/battery_plus.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'delegate_tracking_service.dart';
import '../../domain/utils/ping_request.dart';
import '../../domain/utils/shift_closed_on_server.dart' as shift_rules;

/// محرك البث الميداني الحقيقي بهاتف المندوب (Real-time Field Telemetry & Tracking Engine)
/// يعمل بنظام البث المستمر في الخلفية (Background Location Stream + Foreground Service)
/// مع المزامنة اللحظية لأوامر المشرف والمؤقت الدوري الذكي
class DelegateTrackingEngine {
  final DelegateTrackingService _trackingService;
  final Battery _battery;

  StreamSubscription<Position>? _positionStreamSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _remoteConfigSubscription;
  Timer? _periodicTimer;

  String? _activeDelegateId;
  Position? _lastRecordedPosition;
  DateTime? _lastPingTime;
  bool _isTracking = false;
  bool _remoteTrackingEnabled = true;
  // TAS-672: bumped by every start and stop, so a start still awaiting the
  // permission check does not open the position stream after a check-out.
  int _session = 0;

  /// TAS-710: check-in time of the shift this session tracks, when the
  /// caller knows it. The server's check-out of that shift stops the
  /// session even if the app started it from a stale history.
  DateTime? _shiftCheckInTime;

  /// TAS-716: the newest supervisor ping request this session handled, and
  /// the device time it last answered one (see [decidePingRequest]).
  DateTime? _lastPingRequestSeen;
  DateTime? _lastPingRequestAnsweredAt;
  Timer? _deferredPingTimer;
  Map<String, dynamic>? _deferredPingData;

  // نمط المفرد (Singleton) للوصول الموحد عبر التطبيق
  static final DelegateTrackingEngine _instance =
      DelegateTrackingEngine._internal();
  factory DelegateTrackingEngine({
    DelegateTrackingService? trackingService,
    Battery? battery,
    FirebaseFirestore? firestore,
  }) {
    if (trackingService != null || battery != null || firestore != null) {
      return DelegateTrackingEngine._custom(
        trackingService: trackingService,
        battery: battery,
        firestore: firestore,
      );
    }
    return _instance;
  }

  DelegateTrackingEngine._internal()
      : _trackingService = DelegateTrackingService(),
        _battery = Battery(),
        _db = null {
    _created = this;
  }

  static DelegateTrackingEngine? _created;

  /// TAS-710: whether the app's engine runs, without creating it (creating
  /// it needs Firebase). An engine never created is not tracking.
  static bool get sharedIsTracking => _created?.isTracking ?? false;

  DelegateTrackingEngine._custom({
    DelegateTrackingService? trackingService,
    Battery? battery,
    FirebaseFirestore? firestore,
  })  : _trackingService = trackingService ?? DelegateTrackingService(),
        _battery = battery ?? Battery(),
        _db = firestore;

  /// Tests pass a fake; the app uses the default instance.
  final FirebaseFirestore? _db;

  bool get isTracking => _isTracking;
  bool get remoteTrackingEnabled => _remoteTrackingEnabled;
  String? get activeDelegateId => _activeDelegateId;
  Position? get lastPosition => _lastRecordedPosition;

  @visibleForTesting
  bool get hasPositionStream => _positionStreamSubscription != null;

  @visibleForTesting
  bool get hasPeriodicTimer => _periodicTimer != null;

  /// TAS-716: a ping request waits for the throttle to end.
  @visibleForTesting
  bool get hasDeferredPing => _deferredPingTimer != null;

  /// TAS-773: an offline check-in reached the server, which kept
  /// [checkInTime] for it (the phone's time when trusted, else the arrival
  /// time). The running session of [delegateId] takes it, so the shift
  /// guards compare it with the doc the sync just wrote.
  void adoptShiftCheckInTime({
    required String delegateId,
    required DateTime checkInTime,
  }) {
    if (!_isTracking || _activeDelegateId != delegateId) return;
    _shiftCheckInTime = checkInTime;
  }

  /// [adoptShiftCheckInTime] on the app's engine, without creating it
  /// (creating it needs Firebase): an engine never created tracks nothing.
  static void adoptSharedShiftCheckInTime({
    required String delegateId,
    required DateTime checkInTime,
  }) => _created?.adoptShiftCheckInTime(
    delegateId: delegateId,
    checkInTime: checkInTime,
  );

  /// 1. بدء جلسة التتبع الميداني في هاتف المندوب
  Future<void> startTrackingSession({
    required String delegateId,
    Duration interval = const Duration(minutes: 5),
    DateTime? shiftCheckInTime,
  }) async {
    if (!WebRuntimePolicy.liveTrackingEnabled) return;
    if (_isTracking && _activeDelegateId == delegateId) {
      // TAS-710: the data source may have started this shift first without
      // its check-in time; the screen's start then fills it in, so the
      // server check-out guard still covers the shift.
      _shiftCheckInTime ??= shiftCheckInTime;
      return;
    }

    _shiftCheckInTime = shiftCheckInTime;
    _activeDelegateId = delegateId;
    _isTracking = true;
    _remoteTrackingEnabled = true;
    final session = ++_session;

    debugPrint(
        '🚀 [DelegateTrackingEngine] Starting background tracking session for $delegateId');

    // أ. الاستماع اللحظي لتغييرات إعدادات التتبع من المشرف (Remote Toggle)
    _listenToRemoteConfig(delegateId);

    // ب. بدء خدمة البث المستمر في الخلفية عبر Geolocator مع الإشعار الدائم
    await _startBackgroundPositionStream(session);
    if (session != _session) return;

    // ج. إرسال أول نبضة قياس فوري
    await triggerTelemetryPing();
    // TAS-710: a stop during the first ping must not start the timer.
    if (session != _session) return;

    // د. تشغيل المؤقت الدوري للحفاظ على تحديث حالة البطارية والاتصال أثناء التوقف
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(interval, (_) async {
      if (!_isTracking || !_remoteTrackingEnabled) return;
      await triggerTelemetryPing();
    });
  }

  /// الاستماع لتعديل حالة التتبع من المشرف (isTrackingEnabled)
  void _listenToRemoteConfig(String delegateId) {
    _remoteConfigSubscription?.cancel();
    try {
      _remoteConfigSubscription = (_db ?? FirebaseFirestore.instance)
          .collection('delegate_tracking')
          .doc(delegateId)
          .snapshots()
          .listen((snap) {
        if (!snap.exists) return;
        final data = snap.data();
        if (data == null) return;

        // TAS-710: the server already closed this shift (a check-out at or
        // after its check-in), so the app started from a stale history.
        if (shiftClosedOnServer(data, _shiftCheckInTime)) {
          debugPrint(
              '🛑 [DelegateTrackingEngine] Shift checked out on the server, stopping');
          stopTrackingSession();
          return;
        }

        final bool isEnabled = data['isTrackingEnabled'] ?? true;
        if (isEnabled != _remoteTrackingEnabled) {
          _remoteTrackingEnabled = isEnabled;
          debugPrint(
              '📡 [DelegateTrackingEngine] Remote tracking status changed to: $isEnabled');
          if (!isEnabled) {
            _positionStreamSubscription?.pause();
          } else {
            _positionStreamSubscription?.resume();
            unawaited(triggerTelemetryPing());
          }
        }

        _answerPingRequest(data);
      }, onError: (err) {
        debugPrint(
            '⚠️ [DelegateTrackingEngine] Remote config subscription error: $err');
      });
      // TAS-76: logout cancels it with the other session listeners.
      final sub = _remoteConfigSubscription;
      if (sub != null) {
        FirestoreSessionSubscriptions.instance
            .register('tracking_remote_config', sub);
      }
    } catch (e) {
      debugPrint('⚠️ [DelegateTrackingEngine] Failed to listen to remote config: $e');
    }
  }

  /// TAS-716: the supervisor asked this phone for its location now.
  void _answerPingRequest(Map<String, dynamic> data) {
    final requestedAt = pingRequestedAtOf(data);
    if (requestedAt == null) return;
    final docCheckIn = data['checkInTime'];
    final now = DateTime.now();
    // Tracking turned off by the supervisor: the request is seen, not
    // answered, so turning it back on does not answer an old one.
    final decision = !_remoteTrackingEnabled
        ? const SkipPingRequest()
        : decidePingRequest(
      requestedAt: requestedAt,
      lastSeen: _lastPingRequestSeen,
      shiftCheckInTime: _shiftCheckInTime ??
          (docCheckIn is Timestamp ? docCheckIn.toDate() : null),
      lastAnsweredAt: _lastPingRequestAnsweredAt,
      now: now,
    );
    switch (decision) {
      case SkipPingRequest():
        if (_lastPingRequestSeen == null ||
            requestedAt.isAfter(_lastPingRequestSeen!)) {
          _lastPingRequestSeen = requestedAt;
        }
      case DeferPingRequest(:final wait):
        // Not marked as seen: the newest data is checked again once the
        // throttle ends, so this request still gets its point.
        _deferredPingData = data;
        _deferredPingTimer ??= Timer(wait, () {
          _deferredPingTimer = null;
          final pending = _deferredPingData;
          _deferredPingData = null;
          // The timer ran for the rest of the throttle, so it is over.
          _lastPingRequestAnsweredAt = null;
          if (pending != null && _isTracking) _answerPingRequest(pending);
        });
      case AnswerPingNow():
        _lastPingRequestSeen = requestedAt;
        _lastPingRequestAnsweredAt = now;
        debugPrint(
            '📡 [DelegateTrackingEngine] Supervisor ping request answered');
        unawaited(triggerTelemetryPing());
    }
  }

  /// إعداد وبدء تيار الموقع في الخلفية عبر Foreground Service
  Future<void> _startBackgroundPositionStream(int session) async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          debugPrint('⚠️ [DelegateTrackingEngine] Location permission denied.');
          return;
        }
      }

      LocationSettings locationSettings;
      if (defaultTargetPlatform == TargetPlatform.android) {
        locationSettings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15, // إرسال تحديث عند التحرك 15 متراً
          intervalDuration: const Duration(seconds: 25),
          // TAS-364 (user decision 2026-11-26, message 4.1): a foreground
          // service with a fixed notification for the whole shift, so the
          // location keeps updating with the screen off. Started while the
          // app is open (check-in), so no ACCESS_BACKGROUND_LOCATION.
          foregroundNotificationConfig: trackingForegroundNotification(),
        );
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        locationSettings = AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
          activityType: ActivityType.other,
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );
      } else {
        locationSettings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
        );
      }

      // TAS-672: stopped (check-out or logout) while the permission check
      // ran; opening the stream now would leave the shift notification on.
      if (session != _session) return;

      _positionStreamSubscription?.cancel();
      _positionStreamSubscription = Geolocator.getPositionStream(
        locationSettings: locationSettings,
      ).listen(
        (position) async {
          if (!_isTracking || !_remoteTrackingEnabled) return;
          await _handleIncomingPosition(position);
        },
        onError: (err) {
          debugPrint('⚠️ [DelegateTrackingEngine] Position stream error: $err');
        },
      );
    } catch (e) {
      debugPrint('⚠️ [DelegateTrackingEngine] Failed to start background stream: $e');
    }
  }

  /// معالجة نقطة الموقع الواردة من تيار الـ GPS
  Future<void> _handleIncomingPosition(Position position) async {
    final delegateId = _activeDelegateId;
    if (delegateId == null || !_isTracking || !_remoteTrackingEnabled) return;
    final session = _session;

    try {
      // قراءة نسبة البطارية
      int? batteryLevel;
      try {
        batteryLevel = await _battery.batteryLevel;
      } catch (err) {
        debugPrint('⚠️ [DelegateTrackingEngine] Battery read error: $err');
      }
      // TAS-710: a check-out while the battery was read; writing this point
      // would turn `currentStatus` back from checked_out.
      if (session != _session) return;

      // احتساب السرعة وحالة الحركة
      double speedKmh = 0.0;
      if (position.speed > 0) {
        speedKmh = position.speed * 3.6;
      } else if (_lastRecordedPosition != null && _lastPingTime != null) {
        final elapsedSeconds =
            DateTime.now().difference(_lastPingTime!).inSeconds;
        if (elapsedSeconds > 0) {
          final distanceMeters = Geolocator.distanceBetween(
            _lastRecordedPosition!.latitude,
            _lastRecordedPosition!.longitude,
            position.latitude,
            position.longitude,
          );
          speedKmh = (distanceMeters / 1000.0) / (elapsedSeconds / 3600.0);
        }
      }

      final isMoving = speedKmh >= 2.0;
      _lastRecordedPosition = position;
      _lastPingTime = DateTime.now();

      // بث التحديث لقاعدة البيانات وتوثيق نقطة المسار
      await _trackingService.updateLocationAndCheckGeofence(
        delegateId: delegateId,
        shiftCheckInTime: _shiftCheckInTime,
        currentLat: position.latitude,
        currentLng: position.longitude,
        speed: speedKmh,
        batteryLevel: batteryLevel,
        isMoving: isMoving,
        isMocked: position.isMocked,
      );

      // مزامنة أي نقاط مسار سابقة محفوظة محلياً
      await _trackingService.syncOfflineBreadcrumbsOnReconnect(
        delegateId: delegateId,
      );

      debugPrint(
        '📍 [DelegateTrackingEngine] Stream ping: Lat ${position.latitude.toStringAsFixed(4)}, '
        'Battery: $batteryLevel%, Speed: ${speedKmh.toStringAsFixed(1)} km/h, Moving: $isMoving',
      );
    } catch (e) {
      debugPrint('⚠️ [DelegateTrackingEngine] Handle position error: $e');
      if (_lastRecordedPosition != null) {
        await _trackingService.recordOfflineBreadcrumbLocally(
          delegateId: delegateId,
          lat: _lastRecordedPosition!.latitude,
          lng: _lastRecordedPosition!.longitude,
        );
      }
    }
  }

  /// 2. إرسال نبضة قياس حي عند الطلب أو دورياً
  Future<void> triggerTelemetryPing() async {
    final delegateId = _activeDelegateId;
    if (delegateId == null || !_isTracking || !_remoteTrackingEnabled) return;

    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          debugPrint('⚠️ [DelegateTrackingEngine] Location permission denied.');
          return;
        }
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      await _handleIncomingPosition(position);
    } catch (e) {
      debugPrint('⚠️ [DelegateTrackingEngine] Telemetry ping error: $e');
    }
  }

  /// 3. إيقاف جلسة التتبع عند تسجيل الانصراف (Check-Out)
  void stopTrackingSession() {
    debugPrint('🛑 [DelegateTrackingEngine] Stopping tracking session');
    _session++;
    _positionStreamSubscription?.cancel();
    _positionStreamSubscription = null;
    _remoteConfigSubscription?.cancel();
    _remoteConfigSubscription = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _isTracking = false;
    _remoteTrackingEnabled = true;
    _activeDelegateId = null;
    _shiftCheckInTime = null;
    _lastPingRequestSeen = null;
    _lastPingRequestAnsweredAt = null;
    _deferredPingTimer?.cancel();
    _deferredPingTimer = null;
    _deferredPingData = null;
    _lastRecordedPosition = null;
    _lastPingTime = null;
  }

  /// TAS-710: see [shift_rules.shiftClosedOnServer].
  @visibleForTesting
  static bool shiftClosedOnServer(
    Map<String, dynamic> data,
    DateTime? shiftCheckInTime,
  ) =>
      shift_rules.shiftClosedOnServer(data, shiftCheckInTime);
}

/// TAS-364: the shift notification (message 4.1 in
/// USER-SCENARIOS/01-delegate-messages.md). Shown while tracking runs and
/// removed when the session stops (check-out or logout).
ForegroundNotificationConfig trackingForegroundNotification() =>
    const ForegroundNotificationConfig(
      notificationTitle: 'تسهيل: الشيفت شغال',
      notificationText: 'موقعك بيتسجل لحد الانصراف',
      enableWakeLock: true,
      setOngoing: true,
      // Release builds shrink resources and drop mipmap/ic_launcher (the
      // geolocator default), so without an explicit icon Android replaced
      // this notification with "<app> is running". launcher_icon is kept
      // because the manifest and local notifications use it.
      notificationIcon:
          AndroidResource(name: 'launcher_icon', defType: 'mipmap'),
    );
