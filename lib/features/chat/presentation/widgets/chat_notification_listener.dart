import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:healing_milestones/core/services/push_notification_service.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/chat/data/models/chat_models.dart';
import 'package:healing_milestones/features/chat/presentation/providers/chat_providers.dart';

class _TrackedRoomState {
  final int unread;
  final int lastMessageTimeMs;
  final String lastMessageText;
  final String lastMessageSenderId;

  const _TrackedRoomState({
    required this.unread,
    required this.lastMessageTimeMs,
    required this.lastMessageText,
    required this.lastMessageSenderId,
  });
}

/// Watches incoming Firestore chat updates while the app is open and triggers
/// instant local heads-up push notifications (unless that exact chat room is
/// currently open on screen). Deduplicates automatically with foreground FCM.
class ChatNotificationListener extends ConsumerStatefulWidget {
  final Widget child;

  const ChatNotificationListener({super.key, required this.child});

  @override
  ConsumerState<ChatNotificationListener> createState() =>
      _ChatNotificationListenerState();
}

class _ChatNotificationListenerState
    extends ConsumerState<ChatNotificationListener> {
  String? _watchedUserId;
  bool _seededActive = false;
  bool _seededPending = false;
  final Map<String, _TrackedRoomState> _roomSnapshots = {};

  void _resetForUser(String? uid) {
    _watchedUserId = uid;
    _seededActive = false;
    _seededPending = false;
    _roomSnapshots.clear();
  }

  void _handleRoomsUpdate({
    required List<ChatRoom> rooms,
    required String myUid,
    required bool isPendingStream,
  }) {
    final alreadySeeded = isPendingStream ? _seededPending : _seededActive;

    if (!alreadySeeded) {
      for (final room in rooms) {
        _roomSnapshots[room.id] = _TrackedRoomState(
          unread: room.unreadCount[myUid] ?? 0,
          lastMessageTimeMs: room.lastMessageTime?.millisecondsSinceEpoch ?? 0,
          lastMessageText: room.lastMessageText,
          lastMessageSenderId: room.lastMessageSenderId,
        );
      }
      if (isPendingStream) {
        _seededPending = true;
      } else {
        _seededActive = true;
      }
      return;
    }

    final now = DateTime.now();
    for (final room in rooms) {
      final unread = room.unreadCount[myUid] ?? 0;
      final msgTimeMs = room.lastMessageTime?.millisecondsSinceEpoch ?? 0;
      final senderUid = room.lastMessageSenderId.trim();
      final text = room.lastMessageText;

      final prev = _roomSnapshots[room.id];
      _roomSnapshots[room.id] = _TrackedRoomState(
        unread: unread,
        lastMessageTimeMs: msgTimeMs,
        lastMessageText: text,
        lastMessageSenderId: senderUid,
      );

      if (room.status == 'declined') continue;
      if (senderUid.isEmpty || senderUid == myUid) continue;
      if (unread <= 0) continue;

      final bool isNewMessage;
      if (prev == null) {
        final msgTime = room.lastMessageTime;
        // Avoid notifying for stale rooms that appeared due to reconnect/cache.
        isNewMessage =
            msgTime == null || now.difference(msgTime).inMinutes.abs() <= 5;
      } else {
        isNewMessage =
            unread > prev.unread ||
            (msgTimeMs > prev.lastMessageTimeMs &&
                (text != prev.lastMessageText ||
                    senderUid != prev.lastMessageSenderId));
      }

      if (!isNewMessage) continue;
      if (PushNotificationService.instance.isChatRoomOpen(room.id)) continue;

      unawaited(
        _notifyIncomingMessage(
          room: room,
          senderUid: senderUid,
          isPendingRequest:
              isPendingStream ||
              (room.status == 'pending' && room.initiatorId != myUid),
        ),
      );
    }
  }

  Future<void> _notifyIncomingMessage({
    required ChatRoom room,
    required String senderUid,
    required bool isPendingRequest,
  }) async {
    String senderName = room.type == 'support' ? 'Support' : 'New message';
    String? avatarUrl;

    if (room.type != 'support') {
      try {
        final sender = await ref
            .read(userByIdProvider(senderUid).future)
            .timeout(const Duration(seconds: 2));
        if (sender != null) {
          final display = sender.displayName.trim();
          final username = (sender.username ?? '').trim();
          if (display.isNotEmpty) {
            senderName = display;
          } else if (username.isNotEmpty) {
            senderName = username;
          }
          avatarUrl = sender.profilePicture;
        }
      } catch (_) {
        // Fall back to generic sender title if profile lookup fails/times out.
      }
    }

    if (!mounted) return;
    if (PushNotificationService.instance.isChatRoomOpen(room.id)) return;

    await PushNotificationService.instance.showLocalChatNotification(
      roomId: room.id,
      roomType: room.type,
      senderUid: senderUid,
      senderName: senderName,
      body: room.lastMessageText.trim().isEmpty
          ? 'Sent you a message'
          : room.lastMessageText,
      avatarUrl: avatarUrl,
      isPendingRequest: isPendingRequest,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = ref.watch(currentUserProvider)?.userId;
    if (currentUid != _watchedUserId) {
      _resetForUser(currentUid);
    }

    if (currentUid != null && currentUid.isNotEmpty) {
      ref.listen<AsyncValue<List<ChatRoom>>>(activeChatsProvider, (_, next) {
        final rooms = next.value;
        if (rooms != null && _watchedUserId == currentUid) {
          _handleRoomsUpdate(
            rooms: rooms,
            myUid: currentUid,
            isPendingStream: false,
          );
        }
      });

      ref.listen<AsyncValue<List<ChatRoom>>>(pendingRequestsProvider, (
        _,
        next,
      ) {
        final rooms = next.value;
        if (rooms != null && _watchedUserId == currentUid) {
          _handleRoomsUpdate(
            rooms: rooms,
            myUid: currentUid,
            isPendingStream: true,
          );
        }
      });
    }

    return widget.child;
  }
}
