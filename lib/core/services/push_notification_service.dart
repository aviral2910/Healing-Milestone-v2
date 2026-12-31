import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../firebase_options.dart';
import '../config/env.dart';
import '../router/app_routes.dart';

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

class PushNotificationService with WidgetsBindingObserver {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  static const String _prefsCacheKey = 'hm_notification_prefs_v1';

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
  void Function(Map<String, dynamic> data)? _onNotificationReceived;
  String? _lastSyncedToken;

  final List<String> _openChatRoomStack = [];
  bool _isAppForeground = true;

  final Map<String, DateTime> _notifiedChatMessageIds = {};
  final Map<String, List<DateTime>> _pendingFcmFromLocal = {};
  final Map<String, List<DateTime>> _pendingLocalFromFcm = {};

  String? get activeChatRoomId =>
      _openChatRoomStack.isEmpty ? null : _openChatRoomStack.last;

  bool isChatRoomOpen(String? roomId) {
    if (roomId == null || roomId.isEmpty) return false;
    return _isAppForeground && activeChatRoomId == roomId;
  }

  void enterChatRoom(String roomId) {
    if (roomId.isEmpty) return;
    _openChatRoomStack.remove(roomId);
    _openChatRoomStack.add(roomId);
    cancelChatRoomNotification(roomId);
  }

  void leaveChatRoom(String roomId) {
    _openChatRoomStack.remove(roomId);
  }

  int _notificationIdForChatRoom(String roomId) =>
      (roomId.hashCode & 0x7fffffff) ^ 0x43484154;

  Future<void> cancelChatRoomNotification(String roomId) async {
    if (kIsWeb || roomId.isEmpty) return;
    try {
      await _localNotifications.cancel(_notificationIdForChatRoom(roomId));
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = _isAppForeground;
    _isAppForeground = state == AppLifecycleState.resumed;
    if (_isAppForeground && !wasForeground && _openChatRoomStack.isNotEmpty) {
      cancelChatRoomNotification(_openChatRoomStack.last);
    }
  }

  Future<void> initialize({void Function(String route)? onNavigate}) async {
    if (onNavigate != null) {
      _onNavigate = onNavigate;
    }
    if (_initialized || kIsWeb) return;
    _initialized = true;

    try {
      WidgetsBinding.instance.addObserver(this);
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      _isAppForeground =
          lifecycle == null || lifecycle == AppLifecycleState.resumed;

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

      // 3. Let _showForegroundNotification be the single foreground presenter on
      //    iOS too so active-chat suppression works and banners never double-fire.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      // 4. Foreground FCM listener -> display heads-up local notification & refresh inbox badge
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        _onNotificationReceived?.call(message.data);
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

  void setOnNotificationReceived(
    void Function(Map<String, dynamic> data) callback,
  ) {
    _onNotificationReceived = callback;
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

  String _normalizeChatPreview(String text) {
    final normalized = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.length > 140) {
      return '${normalized.substring(0, 137).trimRight()}...';
    }
    return normalized;
  }

  void _pruneChatDedupeMaps(DateTime now) {
    _notifiedChatMessageIds.removeWhere(
      (_, ts) => now.difference(ts) > const Duration(seconds: 60),
    );
    void pruneBucket(Map<String, List<DateTime>> map) {
      map.removeWhere((_, list) {
        list.removeWhere(
          (ts) => now.difference(ts) > const Duration(seconds: 10),
        );
        return list.isEmpty;
      });
    }

    pruneBucket(_pendingFcmFromLocal);
    pruneBucket(_pendingLocalFromFcm);
  }

  /// Cross-source deduplication between FCM foreground push and the live
  /// Firestore foreground listener so a message never triggers two banners,
  /// while repeated identical texts from the same source still notify.
  bool _shouldSkipDuplicateChat({
    required String source,
    required String roomId,
    required String body,
    String? messageId,
  }) {
    final now = DateTime.now();
    _pruneChatDedupeMaps(now);

    final cleanId = messageId?.trim() ?? '';
    if (cleanId.isNotEmpty && _notifiedChatMessageIds.containsKey(cleanId)) {
      return true;
    }

    final key = '$roomId|${_normalizeChatPreview(body)}';
    final oppositeMap =
        source == 'fcm' ? _pendingFcmFromLocal : _pendingLocalFromFcm;
    final sameMap =
        source == 'fcm' ? _pendingLocalFromFcm : _pendingFcmFromLocal;

    final oppositeList = oppositeMap[key];
    if (oppositeList != null && oppositeList.isNotEmpty) {
      oppositeList.removeAt(0);
      if (oppositeList.isEmpty) {
        oppositeMap.remove(key);
      }
      if (cleanId.isNotEmpty) {
        _notifiedChatMessageIds[cleanId] = now;
      }
      return true;
    }

    if (cleanId.isNotEmpty) {
      _notifiedChatMessageIds[cleanId] = now;
    }
    sameMap.putIfAbsent(key, () => <DateTime>[]).add(now);
    return false;
  }

  Future<bool> _isChatNotificationEnabledLocally() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final cached = sp.getString(_prefsCacheKey);
      if (cached == null || cached.isEmpty) return true;
      final decoded = jsonDecode(cached);
      if (decoded is Map<String, dynamic>) {
        if (decoded['enabled'] == false) return false;
        if (decoded['chat'] == false) return false;
      }
    } catch (_) {}
    return true;
  }

  /// Display an instant local push notification for an incoming chat message
  /// while the app is open (skipped if that exact chat room is currently open).
  Future<void> showLocalChatNotification({
    required String roomId,
    required String roomType,
    required String senderUid,
    required String senderName,
    required String body,
    String? avatarUrl,
    String? messageId,
    bool isPendingRequest = false,
  }) async {
    if (kIsWeb || !_initialized) return;
    if (isChatRoomOpen(roomId)) return;
    if (!await _isChatNotificationEnabledLocally()) return;

    final safeBody = _normalizeChatPreview(
      body.trim().isEmpty ? 'Sent you a message' : body,
    );
    if (_shouldSkipDuplicateChat(
      source: 'local',
      roomId: roomId,
      body: safeBody,
      messageId: messageId,
    )) {
      return;
    }

    final safeTitle = senderName.trim().isEmpty ? 'New message' : senderName.trim();
    final subText = isPendingRequest ? 'Message request' : 'Messages';
    final largeIcon = await _downloadAvatarBitmap(avatarUrl);

    // Re-check after async avatar fetch in case the user opened the chat room.
    if (isChatRoomOpen(roomId)) return;

    final payloadData = <String, dynamic>{
      'type': 'chat_message',
      'roomId': roomId,
      'roomType': roomType,
      'senderUid': senderUid,
      if (messageId != null && messageId.trim().isNotEmpty)
        'messageId': messageId.trim(),
    };

    try {
      await _localNotifications.show(
        _notificationIdForChatRoom(roomId),
        safeTitle,
        safeBody,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _urgentChannel.id,
            _urgentChannel.name,
            channelDescription: _urgentChannel.description,
            importance: _urgentChannel.importance,
            priority: Priority.max,
            icon: '@drawable/ic_stat_hm',
            color: const Color(0xFF10B981),
            subText: subText,
            largeIcon: largeIcon,
            groupKey: 'chat_$roomId',
            styleInformation: BigTextStyleInformation(
              safeBody,
              contentTitle: safeTitle,
              summaryText: subText,
            ),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(payloadData),
      );
    } catch (e) {
      debugPrint('[PushNotificationService] local chat display error: $e');
    }
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ?? message.data['title']?.toString();
    final body = notification?.body ?? message.data['body']?.toString();
    if (title == null && body == null) return;

    final type = (message.data['type'] ?? '').toString();
    final roomId = message.data['roomId']?.toString();
    final isChatEvent =
        type == 'chat_message' ||
        type == 'chat_request' ||
        type == 'chat_accepted';

    // Suppress notification if the user is actively viewing this exact chat room.
    if (isChatEvent && isChatRoomOpen(roomId)) {
      return;
    }

    final safeTitle = title ?? 'Healing Milestones';
    final safeBody = body ?? '';

    if (type == 'chat_message' && roomId != null && roomId.isNotEmpty) {
      if (_shouldSkipDuplicateChat(
        source: 'fcm',
        roomId: roomId,
        body: safeBody,
        messageId: message.data['messageId']?.toString(),
      )) {
        return;
      }
    }

    final isUrgent =
        type == 'vehicle_tag_alert' ||
        type == 'chat_message' ||
        type == 'chat_request' ||
        type == 'vault_access_request' ||
        type == 'vault_access_approved';
    final channel = isUrgent ? _urgentChannel : _generalChannel;

    final accentColor = _parseHexColor(message.data['accentColor']?.toString());
    final subText = message.data['subText']?.toString();
    final groupKey = message.data['groupKey']?.toString();
    final imageUrl =
        message.data['imageUrl']?.toString() ?? notification?.android?.imageUrl;
    final largeIcon = await _downloadAvatarBitmap(imageUrl);

    // Re-check after async avatar download in case the user opened the chat.
    if (isChatEvent && isChatRoomOpen(roomId)) {
      return;
    }

    final notificationId =
        (type == 'chat_message' && roomId != null && roomId.isNotEmpty)
            ? _notificationIdForChatRoom(roomId)
            : message.hashCode;

    try {
      await _localNotifications.show(
        notificationId,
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
      case 'vault_access_request':
      case 'vault_access_approved':
      case 'vault_access_revoked':
        navigate('/medical-vault/access');
        return;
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
      case 'chat_message':
      case 'chat_request':
      case 'chat_accepted':
        final roomId = data['roomId']?.toString();
        if (roomId != null && roomId.isNotEmpty) {
          if (isChatRoomOpen(roomId)) return;
          final roomType = (data['roomType'] ?? 'peer').toString();
          navigate(AppRoutes.chatRoom(roomId, roomType: roomType));
          return;
        }
        navigate(AppRoutes.supportChat);
        return;
      case 'verification_update':
        navigate('/profile');
        return;
      default:
        return;
    }
  }
}
