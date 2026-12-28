import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api_service.dart';
import '../models/notification_models.dart';
import 'notification_api.dart';

const AndroidNotificationChannel _androidChannel = AndroidNotificationChannel(
  'speed_exp_notifications',
  'إشعارات بنيان المالي',
  description: 'إشعارات المستخلصات والسندات والعهد والشيكات',
  importance: Importance.high,
);

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Ignore if Firebase is not configured on this build target.
  }
}

class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _firebaseReady = false;
  String? _lastRegisteredToken;
  ApiService? _boundApiService;
  void Function()? _onForegroundNotification;
  ValueChanged<AppNotificationModel>? _onTapNotification;
  AppNotificationModel? _pendingTap;

  void _tap(Map<String, dynamic> data) {
    final item = AppNotificationModel.fromJson(data);
    final callback = _onTapNotification;
    if (callback == null) {
      _pendingTap = item;
    } else {
      callback(item);
    }
  }

  bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String get _platformName =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  Future<void> initialize() async {
    if (_initialized || !_isSupportedPlatform) return;
    _initialized = true;

    try {
      await Firebase.initializeApp();
      _firebaseReady = true;
    } catch (_) {
      _firebaseReady = false;
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    const androidInit = AndroidInitializationSettings('ic_stat_bunyan');
    const darwinInit = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        final payload = details.payload;
        if (payload == null) return;
        try {
          final data = jsonDecode(payload);
          if (data is Map<String, dynamic>) _tap(data);
        } on FormatException {
          _tap({'entityType': payload});
        }
      },
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_androidChannel);

    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );

    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (_) {}

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      _onForegroundNotification?.call();
      final notification = message.notification;
      if (notification == null) return;

      _localNotifications.show(
        notification.hashCode,
        notification.title ?? 'بنيان المالي',
        notification.body ?? '',
        NotificationDetails(
          android: AndroidNotificationDetails(
            _androidChannel.id,
            _androidChannel.name,
            channelDescription: _androidChannel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: 'ic_stat_bunyan',
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: jsonEncode(message.data),
      );
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _tap(message.data);
    });

    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      _tap(initialMessage.data);
    }

    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      final api = _boundApiService;
      if (api != null && api.client.hasToken) {
        unawaited(_registerToken(api, newToken));
      }
    });
  }

  void bindCallbacks({
    void Function()? onForegroundNotification,
    ValueChanged<AppNotificationModel>? onTapNotification,
  }) {
    _onForegroundNotification = onForegroundNotification;
    _onTapNotification = onTapNotification;
    final pending = _pendingTap;
    if (pending != null && onTapNotification != null) {
      _pendingTap = null;
      onTapNotification(pending);
    }
  }

  Future<void> syncTokenWithBackend(ApiService apiService) async {
    _boundApiService = apiService;
    if (!_isSupportedPlatform || !_firebaseReady) return;
    if (!apiService.client.hasToken) return;

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _registerToken(apiService, token);
      }
    } catch (_) {
      // Never block app login/startup if FCM token fetch fails.
    }
  }

  Future<void> _registerToken(ApiService apiService, String token) async {
    try {
      await apiService.registerDeviceToken(token, platform: _platformName);
      _lastRegisteredToken = token;
    } catch (_) {}
  }

  Future<void> unregisterFromBackend(ApiService apiService) async {
    final token = _lastRegisteredToken;
    _lastRegisteredToken = null;
    _boundApiService = null;
    if (!_isSupportedPlatform || !_firebaseReady || token == null) return;
    if (!apiService.client.hasToken) return;

    try {
      await apiService.unregisterDeviceToken(token);
    } catch (_) {}
  }
}
