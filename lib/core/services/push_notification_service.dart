import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../firebase_options.dart';
import '../config/env.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('[FCM-BG] Init error: $e');
  }
}

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  static const AndroidNotificationChannel _urgentChannel =
      AndroidNotificationChannel(
    'vehicle_alerts_high',
    'Vehicle QR & Urgent Alerts',
    description:
        'Instant notifications for Vehicle QR scans, masked calls, and urgent requests.',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationChannel _generalChannel =
      AndroidNotificationChannel(
    'general_updates',
    'Community & Order Updates',
    description:
        'Notifications for comments, reactions, followers, orders, and verification.',
    importance: Importance.high,
    playSound: true,
  );

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  bool _initialized = false;
  void Function(String route)? _onNavigate;
  String? _lastSyncedToken;

  Future<void> initialize({void Function(String route)? onNavigate}) async {
    if (onNavigate != null) {
      _onNavigate = onNavigate;
    }
    if (_initialized || kIsWeb) return;
    _initialized = true;

    try {
      // 1. Initialize local notifications plugin (handles foreground heads-up banners)
      const androidSettings =
          AndroidInitializationSettings('@drawable/ic_stat_hm');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _localNotifications.initialize(
        const InitializationSettings(
          android: androidSettings,
          iOS: darwinSettings,
        ),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            try {
              final decoded = jsonDecode(payload);
              if (decoded is Map<String, dynamic>) {
                _handleNavigationFromData(decoded);
              }
            } catch (_) {}
          }
        },
      );

      // 2. Register Android notification channels
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(_urgentChannel);
        await androidPlugin.createNotificationChannel(_generalChannel);
      }

      // 3. Ensure iOS shows notifications even while app is in foreground
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // 4. Foreground FCM listener -> display heads-up local notification
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        _showForegroundNotification(message);
      });

      // 5. Notification tap when app is in background
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        _handleNavigationFromData(message.data);
      });

      // 6. Notification tap that launched the app from terminated state
      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        Future.delayed(const Duration(milliseconds: 600), () {
          _handleNavigationFromData(initialMessage.data);
        });
      }

      // 7. Auto-sync whenever Firebase rotates the device token
      FirebaseMessaging.instance.onTokenRefresh.listen((String newToken) async {
        _lastSyncedToken = null;
        await _uploadToken(newToken);
      });
    } catch (e) {
      debugPrint('[PushNotificationService] initialize failed: $e');
    }
  }

  void setNavigator(void Function(String route) onNavigate) {
    _onNavigate = onNavigate;
  }

  /// Request permission and register the current device's FCM token with the backend.
  Future<void> syncDeviceToken() async {
    if (kIsWeb) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return;
      if (_lastSyncedToken == token) return;

      await _uploadToken(token);
    } catch (e) {
      debugPrint('[PushNotificationService] syncDeviceToken failed: $e');
    }
  }

  Future<void> _uploadToken(String token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return;

      final platform = Platform.isIOS ? 'ios' : 'android';
      final baseUrl = Env.apiUrl.replaceAll(RegExp(r'/+$'), '');
      await _dio.post(
        '$baseUrl/api/tags-qr/device-token',
        data: {
          'token': token.trim(),
          'platform': platform,
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer $idToken',
            'Content-Type': 'application/json',
          },
        ),
      );
      _lastSyncedToken = token;
      debugPrint('[PushNotificationService] Registered FCM token ($platform).');
    } catch (e) {
      debugPrint('[PushNotificationService] _uploadToken failed: $e');
    }
  }

  /// Remove this device's FCM token from the backend before signing out.
  Future<void> unregisterDeviceToken() async {
    if (kIsWeb) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final token = _lastSyncedToken ?? await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return;

      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return;

      final baseUrl = Env.apiUrl.replaceAll(RegExp(r'/+$'), '');
      await _dio.delete(
        '$baseUrl/api/tags-qr/device-token',
        queryParameters: {'token': token.trim()},
        options: Options(
          headers: {'Authorization': 'Bearer $idToken'},
        ),
      );
      _lastSyncedToken = null;
      debugPrint('[PushNotificationService] Unregistered FCM token.');
    } catch (e) {
      debugPrint('[PushNotificationService] unregisterDeviceToken failed: $e');
    }
  }

  Color _parseHexColor(String? hex) {
    if (hex == null || hex.isEmpty) return const Color(0xFFD4AF37);
    final cleaned = hex.replaceFirst('#', '').trim();
    if (cleaned.length != 6) return const Color(0xFFD4AF37);
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    return parsed != null ? Color(parsed) : const Color(0xFFD4AF37);
  }

  Future<ByteArrayAndroidBitmap?> _downloadAvatarBitmap(String? url) async {
    if (url == null || url.trim().isEmpty) return null;
    try {
      final resp = await _dio.get<List<int>>(
        url.trim(),
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 3),
          sendTimeout: const Duration(seconds: 3),
        ),
      );
      final bytes = resp.data;
      if (bytes != null && bytes.isNotEmpty) {
        return ByteArrayAndroidBitmap(Uint8List.fromList(bytes));
      }
    } catch (_) {
      // Fall back gracefully without avatar if download times out
    }
    return null;
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ?? message.data['title']?.toString();
    final body = notification?.body ?? message.data['body']?.toString();
    if (title == null && body == null) return;

    final type = (message.data['type'] ?? '').toString();
    final isUrgent =
        type == 'vehicle_tag_alert' || type == 'chat_request';
    final channel = isUrgent ? _urgentChannel : _generalChannel;

    final accentColor = _parseHexColor(message.data['accentColor']?.toString());
    final subText = message.data['subText']?.toString();
    final groupKey = message.data['groupKey']?.toString();
    final imageUrl =
        message.data['imageUrl']?.toString() ?? notification?.android?.imageUrl;
    final largeIcon = await _downloadAvatarBitmap(imageUrl);

    final safeTitle = title ?? 'Healing Milestones';
    final safeBody = body ?? '';

    try {
      await _localNotifications.show(
        message.hashCode,
        safeTitle,
        safeBody,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            importance: channel.importance,
            priority: isUrgent ? Priority.max : Priority.high,
            icon: '@drawable/ic_stat_hm',
            color: accentColor,
            subText: (subText != null && subText.isNotEmpty) ? subText : null,
            largeIcon: largeIcon,
            groupKey:
                (groupKey != null && groupKey.isNotEmpty) ? groupKey : null,
            styleInformation: BigTextStyleInformation(
              safeBody,
              contentTitle: safeTitle,
              summaryText:
                  (subText != null && subText.isNotEmpty) ? subText : null,
            ),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (e) {
      debugPrint('[PushNotificationService] foreground display error: $e');
    }
  }

  void _handleNavigationFromData(Map<String, dynamic> data) {
    final navigate = _onNavigate;
    if (navigate == null) return;

    final type = (data['type'] ?? '').toString();
    switch (type) {
      case 'vehicle_tag_alert':
      case 'low_call_credits':
      case 'order_update':
        navigate('/tag');
        return;
      case 'story_comment':
      case 'story_reaction':
      case 'story_verified':
        final storyId = data['storyId']?.toString();
        if (storyId != null && storyId.isNotEmpty) {
          navigate('/story/$storyId');
        }
        return;
      case 'milestone_comment':
      case 'milestone_reaction':
      case 'journey_follow':
        final journeyId = data['journeyId']?.toString();
        if (journeyId != null && journeyId.isNotEmpty) {
          navigate('/journey/$journeyId');
        }
        return;
      case 'new_follower':
        final uid = data['followerUid']?.toString();
        if (uid != null && uid.isNotEmpty) {
          navigate('/user/$uid');
        }
        return;
      case 'chat_request':
      case 'chat_accepted':
        navigate('/connect');
        return;
      case 'verification_update':
        navigate('/profile');
        return;
      default:
        return;
    }
  }
}
