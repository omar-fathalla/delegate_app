import 'package:delegate_app/core/services/push_navigation.dart';
import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:delegate_app/core/services/fcm_device_token_store.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Android notification channel for task notifications.
const AndroidNotificationChannel taskNotificationChannel =
    AndroidNotificationChannel(
      'task_notifications',
      'Task Notifications',
      description: 'Notifications for task assignments',
      importance: Importance.high,
    );

/// Handles Firebase Cloud Messaging setup, token management, and local
/// notification display.
class PushNotificationService {
  final FirebaseMessaging _messaging;
  final FlutterLocalNotificationsPlugin _localNotifications;

  /// TAS-258: legacy `fcm_tokens/{uid}` + per-device `devices/{deviceId}`.
  final FcmDeviceTokenStore _tokens;

  StreamSubscription<String>? _registeredSub;
  String? _initializedUid;

  /// TAS-80: foreground/tap listeners are registered once per service, not
  /// once per login, so a logout + login no longer shows every push twice.
  final FcmListenerRegistry _listeners = FcmListenerRegistry();

  /// Callback invoked when a notification is tapped.
  /// Receives the notification data payload.
  static void Function(Map<String, dynamic> data)? onNotificationTap;

  PushNotificationService({
    required FirebaseFirestore firestore,
    required FirebaseMessaging messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
    FcmDeviceTokenStore? deviceTokens,
  }) : _messaging = messaging,
       _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin(),
       _tokens =
           deviceTokens ??
           FcmDeviceTokenStore(
             firestore: firestore,
             deviceId: FcmInstallId.load,
             platform: kIsWeb ? 'web' : (Platform.isIOS ? 'ios' : 'android'),
           );

  /// Initializes FCM: requests permissions, saves token, subscribes to topics,
  /// and sets up foreground/tap handlers.
  ///
  /// [helpAudience]: whose «new guide video» push this user gets (TAS-1106);
  /// null for roles without «شرح التطبيق».
  Future<void> initialize(
    String delegateUid, {
    HelpAudience? helpAudience,
  }) async {
    if (!WebRuntimePolicy.pushNotificationsEnabled) return;
    if (_initializedUid == delegateUid) {
      debugPrint('FCM: Already initialized for delegate $delegateUid');
      return;
    }
    _initializedUid = delegateUid;

    // 1. Initialize local notifications first (fast, local, no network)
    try {
      await _initLocalNotifications();
    } catch (e) {
      debugPrint('FCM: Local notifications init error: $e');
    }

    // 2. Set up foreground/background message stream listeners
    try {
      _listeners.listenOnce(
        onMessage: FirebaseMessaging.onMessage,
        onMessageOpenedApp: FirebaseMessaging.onMessageOpenedApp,
        onForeground: _handleForegroundMessage,
        onTap: (m) => _handleNotificationTap(m, 'opened'),
      );
    } catch (e) {
      debugPrint('FCM: Message listener setup error: $e');
    }

    // 3. Check for initial message (when app opened from terminated state)
    try {
      final initialMessage = await _messaging
          .getInitialMessage()
          // TAS-597: the first seconds of a cold start are the busiest; a
          // short timeout here dropped the tap silently.
          .timeout(const Duration(seconds: 10));
      if (initialMessage != null) {
        _handleNotificationTap(initialMessage, 'initial');
      }
    } catch (e) {
      debugPrint('FCM: getInitialMessage error: ${e.runtimeType}');
      CrashlyticsService.log(
        'push_initial_message_error ${e.runtimeType}',
      ).ignore();
    }

    // 4. Request permission (firebase_messaging 16.7+: read settings first).
    try {
      final settings = await _messaging.getNotificationSettings().timeout(
        const Duration(seconds: 3),
      );
      if (settings.authorizationStatus == AuthorizationStatus.notDetermined) {
        await _messaging
            .requestPermission(alert: true, badge: true, sound: true)
            .timeout(const Duration(seconds: 4));
      }
    } catch (e) {
      debugPrint('FCM: getNotificationSettings/requestPermission error: $e');
    }

    // 5. Register by Firebase Installation ID (TAS-1090, firebase_messaging
    // 17). Listen first so the registration event is not missed; every FID
    // it reports (first registration, or a new one later) is saved.
    try {
      await _registeredSub?.cancel();
      _registeredSub = _messaging.onRegistered.listen((fid) {
        _saveFid(delegateUid, fid);
      });
    } catch (e) {
      debugPrint('FCM: onRegistered listen error: $e');
    }
    try {
      await _messaging.register().timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('FCM: register error: $e');
    }

    // 7. Subscribe to app_updates topic safely with timeout
    try {
      await _messaging
          .subscribeToTopic('app_updates')
          .timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('FCM: subscribeToTopic error: $e');
    }
    // The other audience's topic is dropped too: a logout without network
    // leaves the previous user's subscription behind.
    for (final audience in HelpAudience.values) {
      try {
        await (audience == helpAudience
                ? _messaging.subscribeToTopic(audience.topic)
                : _messaging.unsubscribeFromTopic(audience.topic))
            .timeout(const Duration(seconds: 4));
      } catch (e) {
        debugPrint('FCM: help videos topic error: $e');
      }
    }

    debugPrint('FCM: Initialized for delegate $delegateUid');
  }

  /// Drops this user's push registration. Network steps are best-effort and
  /// time out so logout is not stuck offline.
  Future<void> clearToken(String delegateUid) async {
    if (!WebRuntimePolicy.pushNotificationsEnabled) return;
    _initializedUid = null;
    try {
      await _registeredSub?.cancel();
      _registeredSub = null;
    } catch (e) {
      debugPrint('FCM: onRegistered cancel error: $e');
    }
    // Delete the Firestore token docs first, while still signed in (M31
    // f7dbcf37). TAS-258: only this device's doc, and the legacy doc only
    // when it still holds this device's token.
    await _tokens.clear(delegateUid);
    try {
      await Future.wait([
        for (final topic in [
          'app_updates',
          for (final audience in HelpAudience.values) audience.topic,
        ])
          _messaging.unsubscribeFromTopic(topic),
      ]).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('FCM: unsubscribeFromTopic error: $e');
    }
    try {
      await _messaging.unregister().timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('FCM: unregister error: $e');
    }
  }

  Future<void> _saveFid(String delegateUid, String fid) async {
    await _tokens.save(delegateUid, fid);
    debugPrint('FCM: Installation registered for $delegateUid');
  }

  Future<void> _initLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/launcher_icon',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (response) {
        // Handle tap on local notification
        // TAS-584: JSON payload (with permissionId), or the old
        // `type|taskId|organizationId` text.
        final data = decodePushPayload(response.payload);
        if (data != null) {
          _logTap('local', data['type']?.toString(), null);
          onNotificationTap?.call(data);
        }
      },
    );

    // Create Android notification channel
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(taskNotificationChannel);
  }

  void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('FCM foreground message: ${message.notification?.title}');

    final notification = message.notification;
    if (notification == null) return;

    final android = notification.android;
    final data = message.data;

    _localNotifications.show(
      id: notification.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          taskNotificationChannel.id,
          taskNotificationChannel.name,
          channelDescription: taskNotificationChannel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: android?.smallIcon ?? '@mipmap/launcher_icon',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: encodePushPayload(data),
    );
  }

  /// The last FCM message a tap opened. On Android `getInitialMessage()`
  /// returns a tapped message again on the next call (from the activity's
  /// intent), so the next user to sign in would land on it.
  String? _lastTapId;

  void _handleNotificationTap(RemoteMessage message, String source) {
    final id = message.messageId;
    if (source == 'initial' && id != null && id == _lastTapId) return;
    _lastTapId = id;
    _logTap(source, message.data['type']?.toString(), message.messageId);
    onNotificationTap?.call(message.data);
  }

  /// TAS-597: where a tap came from (`initial` / `opened` / `local`), its
  /// type and FCM message id only (no uid, no data: TAS-83). A Crashlytics
  /// breadcrumb, so it is kept in release builds too.
  static void _logTap(String source, String? type, String? messageId) {
    final line =
        'push_tap source=$source type=${type ?? '-'} '
        'id=${messageId ?? '-'}';
    debugPrint(line);
    CrashlyticsService.log(line).ignore();
  }
}

/// Holds the FCM foreground/tap subscriptions so they are created only once
/// for the lifetime of a [PushNotificationService] (TAS-80).
class FcmListenerRegistry {
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;

  bool get isListening => _onMessageSub != null;

  void listenOnce({
    required Stream<RemoteMessage> onMessage,
    required Stream<RemoteMessage> onMessageOpenedApp,
    required void Function(RemoteMessage) onForeground,
    required void Function(RemoteMessage) onTap,
  }) {
    _onMessageSub ??= onMessage.listen(onForeground);
    _onOpenedSub ??= onMessageOpenedApp.listen(onTap);
  }

  Future<void> cancel() async {
    await _onMessageSub?.cancel();
    await _onOpenedSub?.cancel();
    _onMessageSub = null;
    _onOpenedSub = null;
  }
}
