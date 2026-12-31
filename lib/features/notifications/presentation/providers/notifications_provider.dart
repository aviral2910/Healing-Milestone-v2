import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../medical_vault/presentation/providers/vault_access_provider.dart';

class AppNotificationItem {
  final String id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final String? imageUrl;
  final bool isRead;
  final DateTime? createdAt;

  const AppNotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.data = const {},
    this.imageUrl,
    this.isRead = false,
    this.createdAt,
  });

  AppNotificationItem copyWith({bool? isRead}) {
    return AppNotificationItem(
      id: id,
      type: type,
      title: title,
      body: body,
      data: data,
      imageUrl: imageUrl,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }

  factory AppNotificationItem.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt']?.toString();
    return AppNotificationItem(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'general',
      title: json['title']?.toString() ?? 'Notification',
      body: json['body']?.toString() ?? '',
      data: json['data'] is Map
          ? Map<String, dynamic>.from(json['data'] as Map)
          : const {},
      imageUrl: json['imageUrl']?.toString(),
      isRead: json['isRead'] == true,
      createdAt: rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null,
    );
  }
}

class NotificationsFeedData {
  final List<AppNotificationItem> items;
  final int unreadCount;
  final bool hasMore;

  const NotificationsFeedData({
    this.items = const [],
    this.unreadCount = 0,
    this.hasMore = false,
  });

  factory NotificationsFeedData.empty() => const NotificationsFeedData();

  factory NotificationsFeedData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map(
                (m) =>
                    AppNotificationItem.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList()
        : const <AppNotificationItem>[];
    return NotificationsFeedData(
      items: items,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      hasMore: json['hasMore'] == true,
    );
  }
}

class NotificationsRepository {
  final ApiClient _apiClient;

  NotificationsRepository(this._apiClient);

  Future<NotificationsFeedData> fetchNotifications({
    int skip = 0,
    int limit = 40,
  }) async {
    try {
      final res = await _apiClient.dio.get(
        '/api/notifications',
        queryParameters: {'skip': skip, 'limit': limit},
      );
      if (res.data is Map) {
        return NotificationsFeedData.fromJson(
          Map<String, dynamic>.from(res.data as Map),
        );
      }
      return NotificationsFeedData.empty();
    } catch (_) {
      return NotificationsFeedData.empty();
    }
  }

  Future<int> fetchUnreadCount() async {
    try {
      final res = await _apiClient.dio.get('/api/notifications/unread-count');
      if (res.data is Map) {
        return (res.data['unreadCount'] as num?)?.toInt() ?? 0;
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> markRead(String notificationId) async {
    try {
      await _apiClient.dio.post('/api/notifications/$notificationId/read');
    } catch (_) {}
  }

  Future<void> markAllRead() async {
    try {
      await _apiClient.dio.post('/api/notifications/read-all');
    } catch (_) {}
  }

  Future<void> deleteNotification(String notificationId) async {
    try {
      await _apiClient.dio.delete('/api/notifications/$notificationId');
    } catch (_) {}
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>((
  ref,
) {
  return NotificationsRepository(ref.watch(apiClientProvider));
});

final notificationsFeedProvider = FutureProvider<NotificationsFeedData>((
  ref,
) async {
  final uid = ref.watch(currentUserProvider.select((u) => u?.userId));
  if (uid == null || uid.isEmpty) return NotificationsFeedData.empty();
  return ref.watch(notificationsRepositoryProvider).fetchNotifications();
});

final unreadNotificationsCountProvider = FutureProvider<int>((ref) async {
  final uid = ref.watch(currentUserProvider.select((u) => u?.userId));
  if (uid == null || uid.isEmpty) return 0;
  return ref.watch(notificationsRepositoryProvider).fetchUnreadCount();
});

/// Unified badge count driving the Home AppBar bell icon dot:
/// combines unread in-app notifications + any pending Medical Vault OTP approvals.
final totalNotificationBadgeCountProvider = Provider<int>((ref) {
  final unread = ref.watch(unreadNotificationsCountProvider).value ?? 0;
  final pendingVault =
      ref.watch(vaultAccessSummaryProvider).value?.pendingCount ?? 0;
  return unread + pendingVault;
});
