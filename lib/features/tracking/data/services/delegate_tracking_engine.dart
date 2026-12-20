import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';

import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'delegate_tracking_service.dart';
import '../../domain/utils/ping_request.dart';
import '../../domain/utils/shift_closed_on_server.dart' as shift_rules;

/// محرك البث الميداني الحقيقي بهاتف المندوب (Real-time Field Telemetry & Tracking Engine)
/// يعمل بنظام البث المستمر في الخلفية (Background Location Stream + Foreground Service)
/// مع المزامنة اللحظية لأوامر المشرف والمؤقت الدوري الذكي
class DelegateTrackingEngine with WidgetsBindingObserver {
  final DelegateTrackingService _trackingService;
  final Battery _battery;

  StreamSubscription<Position>? _positionStreamSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _remoteConfigSubscription;
  Timer? _periodicTimer;

  String? _activeDelegateId;
  Position? _lastRecordedPosition;
  DateTime? _lastPingTime;

  /// TAS-708: the last sign of life, a ping attempt (even one that failed)
  /// or a point from the stream, kept apart from [_lastPingTime] (a point
  /// written), so a slow GPS indoors does not look like a dead session.
  DateTime? _lastPingAttemptAt;
  DateTime? _lastStreamEventAt;

  /// TAS-708: the position stream closed (Android stopped the service).
  bool _streamEnded = false;

  Duration _interval = const Duration(minutes: 5);

  /// TAS-708: a session silent for its interval plus this margin is dead.
  static const staleMargin = Duration(minutes: 2);

  /// TAS-708: the test clock.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;
  bool _isTracking = false;
  bool _remoteTrackingEnabled = true;

  /// TAS-707: the supervisor's switch was read for this session (by the
  /// first read or the listener), so a later first read does not undo it.
  bool _remoteConfigSeen = false;

  /// TAS-707: bumped by every position stream start and cancel, so a start
  /// still awaiting the permission check does not open a stream the
  /// supervisor has turned off since.
  int _streamGeneration = 0;

  /// TAS-707: the supervisor turned tracking back on while the app was in
  /// the background. Android does not let a location foreground service
  /// start from there, so the stream starts when the app comes back.
  bool _streamWaitsForResume = false;
  // TAS-672: bumped by every start and stop, so a start still awaiting the
  // permission check does not open the position stream after a check-out.
  int _session = 0;

  /// TAS-710: check-in time of the shift this session tracks, when the
  /// caller knows it. The server's check-out of that shift stops the
  /// session even if the app started it from a stale history.
  DateTime? _shiftCheckInTime;

  @visibleForTesting
  DateTime? get debugShiftCheckInTime => _shiftCheckInTime;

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

  /// Makes a test's engine the app's one, for the static entry points.
  @visibleForTesting
  static set debugShared(DelegateTrackingEngine? engine) => _created = engine;

  /// TAS-710: whether the app's engine runs, without creating it (creating
  /// it needs Firebase). An engine never created is not tracking.
  static bool get sharedIsTracking => _created?.isTracking ?? false;

  /// TAS-850: banner and notice state for the delegate's screens.
  static final ValueNotifier<LiveTrackingUiState> uiState = ValueNotifier(
    const LiveTrackingUiState(),
  );

  void _publishUi({bool supervisorTurnedOn = false}) {
    final prev = uiState.value;
    uiState.value = LiveTrackingUiState(
      sessionActive: _isTracking,
      liveOn: _isTracking && _remoteTrackingEnabled,
      supervisorTurnedOn:
          prev.supervisorTurnedOn + (supervisorTurnedOn ? 1 : 0),
    );
  }

  /// TAS-708 review 1: bumped by every start and stop, so a caller can tell
  /// the engine changed while it waited.
  static int get sharedSession => _created?._session ?? 0;

  /// TAS-708: [isStaleAt] without creating the engine.
  static bool sharedIsStaleAt(DateTime now) =>
      _created?.isStaleAt(now) ?? false;

  DelegateTrackingEngine._custom({
    DelegateTrackingService? trackingService,
    Battery? battery,
    FirebaseFirestore? firestore,
  }) : _trackingService = trackingService ?? DelegateTrackingService(),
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
    if (_hold?.delegateId == delegateId) _hold = null;
    if (!_isTracking || _activeDelegateId != delegateId) return;
    _shiftCheckInTime = checkInTime;
  }

  /// TAS-783: an offline check-in of [delegateId] reached the server but its
  /// time could not be read, so the engine has only the phone's (maybe late)
  /// time. The `delegate_tracking` doc it sees now (or first, if it is not
  /// running) still holds the last shift: it neither gives its time nor
  /// stops the engine. Kept per delegate, across [restartTrackingSession];
  /// it ends on an adopt, on a doc with another `checkInTime` or
  /// `checkOutTime`, on any other stop, or on a session of another delegate.
  static void holdStaleDoc(String delegateId) {
    final hold = _StaleDocHold(delegateId);
    final engine = _created;
    if (engine != null &&
        engine._isTracking &&
        engine._activeDelegateId == delegateId &&
        engine._lastDocSeen) {
      hold.capture(engine._lastDocCheckInMs, engine._lastDocCheckOutMs);
    }
    _hold = hold;
  }

  static _StaleDocHold? _hold;

  @visibleForTesting
  static bool get debugHoldActive => _hold != null;

  @visibleForTesting
  static void debugClearHold() => _hold = null;

  /// The `checkInTime` / `checkOutTime` of the last doc snapshot, for
  /// [holdStaleDoc].
  bool _lastDocSeen = false;
  int? _lastDocCheckInMs;
  int? _lastDocCheckOutMs;

  /// TAS-783: true while [_hold] covers this snapshot; a changed doc ends it.
  bool _docHeld(String? delegateId, Map<String, dynamic> data) {
    final hold = _hold;
    if (hold == null || delegateId == null || hold.delegateId != delegateId) {
      return false;
    }
    final checkIn = _asMs(data['checkInTime']);
    final checkOut = _asMs(data['checkOutTime']);
    if (!hold.captured) {
      hold.capture(checkIn, checkOut);
      return true;
    }
    if (hold.checkInMs != checkIn || hold.checkOutMs != checkOut) {
      _hold = null;
      return false;
    }
    return true;
  }

  /// TAS-783 review: the doc is not this shift's (held, or this delegate's
  /// check-in still queued), so a point is not judged against its branch.
  @visibleForTesting
  bool pointDocHeld(String delegateId) => _pointDocHeld(delegateId);

  bool _pointDocHeld(String delegateId) =>
      _hold?.delegateId == delegateId ||
      (pendingOfflineCheckIn?.call(delegateId) ?? false);

  static int? _asMs(Object? raw) => raw is Timestamp
      ? raw.millisecondsSinceEpoch
      : raw is DateTime
      ? raw.millisecondsSinceEpoch
      : null;

  /// TAS-778 review: true while [delegateId] has an offline check-in not
  /// sent yet. Set at start-up from the attendance queue (the tracking
  /// layer does not import it); null means none.
  static bool Function(String delegateId)? pendingOfflineCheckIn;

  /// [adoptShiftCheckInTime] on the app's engine, without creating it
  /// (creating it needs Firebase): an engine never created tracks nothing.
  static void adoptSharedShiftCheckInTime({
    required String delegateId,
    required DateTime checkInTime,
  }) {
    if (_hold?.delegateId == delegateId) _hold = null;
    _created?.adoptShiftCheckInTime(
      delegateId: delegateId,
      checkInTime: checkInTime,
    );
  }

  /// TAS-788: denied or denied forever tracks nothing (as before, without
  /// asking).
  static bool _permissionAllowsTracking(LocationPermission p) =>
      p != LocationPermission.denied && p != LocationPermission.deniedForever;

  /// 1. بدء جلسة التتبع الميداني في هاتف المندوب
  Future<void> startTrackingSession({
    required String delegateId,
    Duration interval = const Duration(minutes: 5),
    DateTime? shiftCheckInTime,
  }) async {
    if (!WebRuntimePolicy.liveTrackingEnabled) return;
    // TAS-850: no tracking without the delegate's GPS consent (box 2).
    if (!EmployeeConsentGate.allowsTracking()) return;
    // TAS-783: a hold is one delegate's.
    if (_hold != null && _hold!.delegateId != delegateId) _hold = null;
    if (_isTracking && _activeDelegateId == delegateId) {
      // TAS-710: the data source may have started this shift first without
      // its check-in time; the screen's start then fills it in, so the
      // server check-out guard still covers the shift.
      _shiftCheckInTime ??= shiftCheckInTime;
      return;
    }

    _shiftCheckInTime = shiftCheckInTime;
    _activeDelegateId = delegateId;
    _interval = interval;
    _lastPingAttemptAt = clock();
    _lastStreamEventAt = null;
    _streamEnded = false;
    _isTracking = true;
    _remoteTrackingEnabled = true;
    _remoteConfigSeen = false;
    _publishUi();
    _streamWaitsForResume = false;
    final session = ++_session;
    _observeLifecycle(true);

    debugPrint(
      '🚀 [DelegateTrackingEngine] Starting background tracking session for $delegateId',
    );

    // أ. الاستماع اللحظي لتغييرات إعدادات التتبع من المشرف (Remote Toggle)
    _listenToRemoteConfig(delegateId);

    // TAS-707: the supervisor's switch is read before the service starts, so
    // a paused delegate gets no service, notification or ping.
    final enabled = await _readRemoteEnabled(delegateId);
    if (session != _session) return;
    if (!_remoteConfigSeen) {
      _remoteConfigSeen = true;
      // TAS-708 review 2: an unread switch keeps what the cache already
      // said (a cached «off» wins over the «on» default).
      if (enabled != null) _remoteTrackingEnabled = enabled;
    }
    _publishUi();

    if (_remoteTrackingEnabled) {
      // ب. بدء خدمة البث المستمر في الخلفية عبر Geolocator مع الإشعار الدائم
      await _startBackgroundPositionStream(session);
      if (session != _session) return;

      // ج. إرسال أول نبضة قياس فوري
      await triggerTelemetryPing();
      // TAS-710: a stop during the first ping must not start the timer.
      if (session != _session) return;
    }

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
          .listen(
            (snap) {
              _onRemoteConfig(
                snap.exists ? snap.data() : null,
                fromCache: snap.metadata.isFromCache,
              );
            },
            onError: (err) {
              debugPrint(
                '⚠️ [DelegateTrackingEngine] Remote config subscription error: $err',
              );
            },
          );
      // TAS-76: logout cancels it with the other session listeners.
      final sub = _remoteConfigSubscription;
      if (sub != null) {
        FirestoreSessionSubscriptions.instance.register(
          'tracking_remote_config',
          sub,
        );
      }
    } catch (e) {
      debugPrint(
        '⚠️ [DelegateTrackingEngine] Failed to listen to remote config: $e',
      );
    }
  }

  @visibleForTesting
  void debugRemoteConfig(
    Map<String, dynamic>? data, {
    required bool fromCache,
  }) => _onRemoteConfig(data, fromCache: fromCache);

  void _onRemoteConfig(Map<String, dynamic>? data, {required bool fromCache}) {
    if (data == null) return;

    // TAS-710: the server already closed this shift (a check-out at or
    // after its check-in), so the app started from a stale history.
    // Stopping is safe, so a cached snapshot counts too (TAS-708
    // review 1: the listener may get no server snapshot after it).
    // TAS-778: the doc holds this shift with the server's check-in time
    // (offline check-in, untrusted clock) while the engine started with the
    // phone's: take the server's, so both guards below and the points'
    // other-shift check see one shift.
    // TAS-778 review: while this delegate's offline check-in is still in the
    // queue, the doc cannot hold this shift (a late phone clock can make the
    // last shift's doc look newer): nothing is taken and nothing stops. The
    // sync writes the doc and then calls [adoptShiftCheckInTime] before the
    // check-in leaves the queue, so the server's time still arrives.
    final delegateId = _activeDelegateId;
    _lastDocSeen = true;
    _lastDocCheckInMs = _asMs(data['checkInTime']);
    _lastDocCheckOutMs = _asMs(data['checkOutTime']);
    // TAS-783: or the sync could not read the server's time and the doc is
    // still the one held ([holdStaleDoc]).
    final held = _docHeld(delegateId, data);
    final checkInQueued =
        held ||
        (delegateId != null &&
            (pendingOfflineCheckIn?.call(delegateId) ?? false));
    if (!checkInQueued) {
      final newer = shift_rules.newerDocCheckIn(data, _shiftCheckInTime);
      if (newer != null) _shiftCheckInTime = newer;
    }

    if (!checkInQueued && shiftClosedOnServer(data, _shiftCheckInTime)) {
      debugPrint(
        '🛑 [DelegateTrackingEngine] Shift checked out on the server, stopping',
      );
      stopTrackingSession();
      return;
    }

    // A missing field means on, as everywhere (TAS-707).
    final bool isEnabled = data['isTrackingEnabled'] != false;

    // TAS-707 review 1: a cached snapshot before the start read the
    // switch may hold an old «on»; only its «off» (the safe side) is
    // applied, and the start read still decides.
    if (fromCache && !_remoteConfigSeen) {
      if (!isEnabled && _remoteTrackingEnabled) {
        _remoteTrackingEnabled = false;
        _cancelPositionStream();
        _publishUi();
      }
      return;
    }
    _remoteConfigSeen = true;
    if (isEnabled != _remoteTrackingEnabled) {
      _remoteTrackingEnabled = isEnabled;
      _publishUi(supervisorTurnedOn: isEnabled);
      debugPrint(
        '📡 [DelegateTrackingEngine] Remote tracking status changed to: $isEnabled',
      );
      if (!isEnabled) {
        // TAS-707: cancel, not pause, so the foreground service and the
        // shift notification end while the supervisor pauses tracking.
        _cancelPositionStream();
      } else {
        unawaited(_resumeStream());
      }
    }

    _answerPingRequest(data);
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
            shiftCheckInTime:
                _shiftCheckInTime ??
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
          '📡 [DelegateTrackingEngine] Supervisor ping request answered',
        );
        unawaited(triggerTelemetryPing());
    }
  }

  /// TAS-707: the supervisor's switch from the server. A missing doc or
  /// field means on. A failed or slow read is null: the start keeps the
  /// default «on» unless a cached snapshot already said «off».
  Future<bool?> _readRemoteEnabled(String delegateId) async {
    final override = debugReadRemoteEnabled;
    if (override != null) return override(delegateId);
    try {
      final snap = await (_db ?? FirebaseFirestore.instance)
          .collection('delegate_tracking')
          .doc(delegateId)
          .get()
          .timeout(remoteConfigReadTimeout);
      return snap.data()?['isTrackingEnabled'] != false;
    } catch (e) {
      debugPrint('⚠️ [DelegateTrackingEngine] Tracking switch not read: $e');
      return null;
    }
  }

  /// Replaces the start's switch read in tests.
  @visibleForTesting
  Future<bool?> Function(String delegateId)? debugReadRemoteEnabled;

  /// TAS-707: how long the start waits for the supervisor's switch.
  static const remoteConfigReadTimeout = Duration(seconds: 5);

  void _cancelPositionStream() {
    _streamGeneration++;
    _streamWaitsForResume = false;
    _positionStreamSubscription?.cancel();
    _positionStreamSubscription = null;
  }

  /// TAS-707: tracking is on again. The stream starts now when the app is
  /// in front, else when it comes back (see [didChangeAppLifecycleState]).
  Future<void> _resumeStream() async {
    if (!_isTracking || !_remoteTrackingEnabled) return;
    if (!_appInForeground()) {
      _streamWaitsForResume = true;
      debugPrint(
        '⏸️ [DelegateTrackingEngine] Tracking on again; starts when the app opens',
      );
      return;
    }
    _streamWaitsForResume = false;
    final session = _session;
    await _startBackgroundPositionStream(session);
    if (session != _session) return;
    await triggerTelemetryPing();
  }

  /// Whether the app is in front. Unknown (no binding yet, or tests) counts
  /// as in front, as before.
  bool _appInForeground() {
    final state = debugAppLifecycleState ?? _bindingLifecycleState();
    return state == null || state == AppLifecycleState.resumed;
  }

  AppLifecycleState? _bindingLifecycleState() {
    try {
      return WidgetsBinding.instance.lifecycleState;
    } catch (_) {
      return null;
    }
  }

  /// TAS-707: test hook for the app's lifecycle state.
  @visibleForTesting
  AppLifecycleState? debugAppLifecycleState;

  /// TAS-707: the stream waits for the app to come back.
  @visibleForTesting
  bool get streamWaitsForResume => _streamWaitsForResume;

  bool _observing = false;
  void _observeLifecycle(bool on) {
    if (on == _observing) return;
    try {
      if (on) {
        WidgetsBinding.instance.addObserver(this);
      } else {
        WidgetsBinding.instance.removeObserver(this);
      }
      _observing = on;
    } catch (_) {
      // No binding (plain unit tests): nothing to observe.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_streamWaitsForResume) unawaited(_resumeStream());
  }

  /// إعداد وبدء تيار الموقع في الخلفية عبر Foreground Service
  Future<void> _startBackgroundPositionStream(int session) async {
    final generation = ++_streamGeneration;
    try {
      // TAS-788: the engine never asks for the permission. The screen asks
      // (check-in, the attendance tab); a second request at the same time
      // is dropped by Android and never completes, which left a session
      // with no stream for 7 minutes.
      final permission = await Geolocator.checkPermission();
      if (!_permissionAllowsTracking(permission)) {
        debugPrint('⚠️ [DelegateTrackingEngine] Location permission denied.');
        // TAS-708: no stream means no tracking, so the keeper's next check
        // (the resume after the permission dialog) starts it again.
        // TAS-788 review 3: no permission does not end the shift, so the
        // TAS-783 hold stays.
        if (session == _session) stopTrackingSession(keepHold: true);
        return;
      }

      LocationSettings locationSettings;
      if (defaultTargetPlatform == TargetPlatform.android) {
        // TAS-1049: read here, so the start and every restart use the
        // current app language.
        final languageCode = await trackingNotificationLanguage();
        locationSettings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15, // إرسال تحديث عند التحرك 15 متراً
          intervalDuration: const Duration(seconds: 25),
          // TAS-364 (user decision 2026-11-26, message 4.1): a foreground
          // service with a fixed notification for the whole shift, so the
          // location keeps updating with the screen off. Started while the
          // app is open (check-in), so no ACCESS_BACKGROUND_LOCATION.
          foregroundNotificationConfig: trackingForegroundNotification(
            languageCode: languageCode,
          ),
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
      // TAS-707: the supervisor paused tracking meanwhile, or another start
      // took over.
      if (generation != _streamGeneration || !_remoteTrackingEnabled) return;

      _positionStreamSubscription?.cancel();
      _positionStreamSubscription =
          Geolocator.getPositionStream(
            locationSettings: locationSettings,
          ).listen(
            (position) async {
              if (!_isTracking || !_remoteTrackingEnabled) return;
              _lastStreamEventAt = clock();
              await _handleIncomingPosition(position);
            },
            onError: (err) {
              debugPrint(
                '⚠️ [DelegateTrackingEngine] Position stream error: $err',
              );
            },
            // TAS-708: Android stopped the service; the next resume restarts it.
            onDone: () {
              if (generation == _streamGeneration) _streamEnded = true;
            },
          );
      _streamEnded = false;
    } catch (e) {
      debugPrint(
        '⚠️ [DelegateTrackingEngine] Failed to start background stream: $e',
      );
      // TAS-707 review 2: Android refused the service (the app went to the
      // background meanwhile): try again when the app comes back.
      if (session == _session &&
          generation == _streamGeneration &&
          _isTracking &&
          _remoteTrackingEnabled) {
        _streamWaitsForResume = true;
      }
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
        final elapsedSeconds = DateTime.now()
            .difference(_lastPingTime!)
            .inSeconds;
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
        docHeld: _pointDocHeld(delegateId),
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
    _lastPingAttemptAt = clock();

    try {
      // TAS-788 review 2: no dialog from a timer or a resume either.
      final permission = await Geolocator.checkPermission();
      if (!_permissionAllowsTracking(permission)) {
        debugPrint('⚠️ [DelegateTrackingEngine] Location permission denied.');
        return;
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
  ///
  /// TAS-783: ends a [holdStaleDoc] hold too, except for the stop inside
  /// [restartTrackingSession] ([keepHold]).
  void stopTrackingSession({bool keepHold = false}) {
    debugPrint('🛑 [DelegateTrackingEngine] Stopping tracking session');
    if (!keepHold) _hold = null;
    _lastDocSeen = false;
    _lastDocCheckInMs = null;
    _lastDocCheckOutMs = null;
    _session++;
    _cancelPositionStream();
    _observeLifecycle(false);
    _remoteConfigSeen = false;
    _remoteConfigSubscription?.cancel();
    _remoteConfigSubscription = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _isTracking = false;
    _remoteTrackingEnabled = true;
    _activeDelegateId = null;
    _publishUi();
    _shiftCheckInTime = null;
    _lastPingRequestSeen = null;
    _lastPingRequestAnsweredAt = null;
    _deferredPingTimer?.cancel();
    _deferredPingTimer = null;
    _deferredPingData = null;
    _lastRecordedPosition = null;
    _lastPingTime = null;
    _lastPingAttemptAt = null;
    _lastStreamEventAt = null;
    _streamEnded = false;
  }

  /// TAS-708: the session is on but sends nothing: its stream closed, or no
  /// ping or point for the interval plus [staleMargin] (Android stopped the
  /// service, or the timers froze). A session the supervisor paused, or one
  /// waiting for the app to come back (TAS-707), is silent on purpose.
  bool isStaleAt(DateTime now) {
    if (!_isTracking || !_remoteTrackingEnabled || _streamWaitsForResume) {
      return false;
    }
    if (_streamEnded) return true;
    final last = [_lastPingAttemptAt, _lastStreamEventAt]
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    if (last == null) return false;
    return now.difference(last) > _interval + staleMargin;
  }

  /// TAS-708: starts a dead session again for the same delegate. The caller
  /// checked that the shift is still open and passes its check-in time, so
  /// the server check-out guard (TAS-710) still covers it.
  Future<void> restartTrackingSession({
    required String delegateId,
    DateTime? shiftCheckInTime,
  }) async {
    final interval = _interval;
    final checkIn = shiftCheckInTime ?? _shiftCheckInTime;
    debugPrint('♻️ [DelegateTrackingEngine] Restarting a silent session');
    stopTrackingSession(keepHold: true);
    await startTrackingSession(
      delegateId: delegateId,
      interval: interval,
      shiftCheckInTime: checkIn,
    );
  }

  /// TAS-710: see [shift_rules.shiftClosedOnServer].
  @visibleForTesting
  static bool shiftClosedOnServer(
    Map<String, dynamic> data,
    DateTime? shiftCheckInTime,
  ) => shift_rules.shiftClosedOnServer(data, shiftCheckInTime);
}

/// TAS-1049: the saved app language, or null. A failed read never blocks
/// tracking: the notification falls back to Arabic.
Future<String?> trackingNotificationLanguage() async {
  try {
    return LocaleProvider.savedLanguageCode(
      await SharedPreferences.getInstance(),
    );
  } catch (e) {
    debugPrint('⚠️ [DelegateTrackingEngine] app language unreadable: $e');
    return null;
  }
}

/// TAS-364: the shift notification (message 4.1 in
/// USER-SCENARIOS/01-delegate-messages.md). Shown while tracking runs and
/// removed when the session stops (check-out or logout).
/// TAS-1049: in the app language; `en` is English, anything else Arabic
/// (lookupAppLocalizations throws for other codes).
ForegroundNotificationConfig trackingForegroundNotification({
  String? languageCode,
}) {
  final l10n = lookupAppLocalizations(
    Locale(languageCode == 'en' ? 'en' : 'ar'),
  );
  return ForegroundNotificationConfig(
    notificationTitle: l10n.trackingNotificationTitle,
    notificationText: l10n.trackingNotificationText,
    enableWakeLock: true,
    setOngoing: true,
    // Release builds shrink resources and drop mipmap/ic_launcher (the
    // geolocator default), so without an explicit icon Android replaced
    // this notification with "<app> is running". launcher_icon is kept
    // because the manifest and local notifications use it.
    notificationIcon: AndroidResource(name: 'launcher_icon', defType: 'mipmap'),
  );
}

/// TAS-783: the doc [DelegateTrackingEngine.holdStaleDoc] keeps the engine
/// away from, by its `checkInTime` / `checkOutTime` (captured from the last
/// snapshot, or the next one).
class _StaleDocHold {
  _StaleDocHold(this.delegateId);

  final String delegateId;
  bool captured = false;
  int? checkInMs;
  int? checkOutMs;

  void capture(int? checkIn, int? checkOut) {
    captured = true;
    checkInMs = checkIn;
    checkOutMs = checkOut;
  }
}

/// TAS-850: what the delegate's screens show about live tracking.
@immutable
class LiveTrackingUiState {
  const LiveTrackingUiState({
    this.sessionActive = false,
    this.liveOn = false,
    this.supervisorTurnedOn = 0,
  });

  /// A shift's tracking session runs (between check-in and check-out).
  final bool sessionActive;

  /// The location is shared now (session on and the supervisor's switch on).
  final bool liveOn;

  /// Counts the times the supervisor switched tracking from off to on during
  /// a session (the «قام مشرفك بتشغيل التتبع المباشر» notice).
  final int supervisorTurnedOn;

  @override
  bool operator ==(Object other) =>
      other is LiveTrackingUiState &&
      other.sessionActive == sessionActive &&
      other.liveOn == liveOn &&
      other.supervisorTurnedOn == supervisorTurnedOn;

  @override
  int get hashCode => Object.hash(sessionActive, liveOn, supervisorTurnedOn);
}
