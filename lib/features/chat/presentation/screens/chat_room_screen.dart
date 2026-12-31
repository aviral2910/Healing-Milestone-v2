import 'dart:io';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';

import 'package:healing_milestones/core/models/user_model.dart';
import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/services/push_notification_service.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/chat/data/models/chat_models.dart';
import 'package:healing_milestones/features/chat/presentation/providers/batch_media_provider.dart';
import 'package:healing_milestones/features/chat/presentation/providers/chat_providers.dart';
import 'package:healing_milestones/features/journey/data/models/journey_models.dart';
import 'package:healing_milestones/features/journey/presentation/screens/journey_detail_screen.dart';
import 'package:healing_milestones/features/journey/presentation/widgets/checkin_content_view.dart';
import 'package:healing_milestones/features/milestone/presentation/screens/story_detail_screen.dart';
import 'package:healing_milestones/features/profile/presentation/screens/public_profile_screen.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:healing_milestones/shared/widgets/chat_input_field.dart';
import 'package:healing_milestones/shared/widgets/moderation_actions.dart';
import 'package:healing_milestones/shared/widgets/quick_emoji_bar.dart';

class ChatRoomScreen extends ConsumerStatefulWidget {
  final String roomId;
  final String roomType;

  const ChatRoomScreen({
    super.key,
    required this.roomId,
    required this.roomType,
  });

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final _imagePicker = ImagePicker();
  bool _isSending = false;
  bool _hasText = false;
  bool _markingRead = false;

  @override
  void initState() {
    super.initState();
    PushNotificationService.instance.enterChatRoom(widget.roomId);
    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _textController.addListener(() {
      final nonEmpty = _textController.text.trim().isNotEmpty;
      if (_hasText != nonEmpty) {
        setState(() => _hasText = nonEmpty);
      }
    });
  }

  @override
  void didUpdateWidget(covariant ChatRoomScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomId != widget.roomId) {
      PushNotificationService.instance.leaveChatRoom(oldWidget.roomId);
      PushNotificationService.instance.enterChatRoom(widget.roomId);
    }
  }

  @override
  void dispose() {
    PushNotificationService.instance.leaveChatRoom(widget.roomId);
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String? _resolveOtherUserId(UserModel? currentUser, ChatRoom? room) {
    if (widget.roomType == 'support' || currentUser == null) return null;
    if (room != null && room.participants.isNotEmpty) {
      for (final p in room.participants) {
        if (p != currentUser.userId) return p;
      }
    }
    if (widget.roomId.startsWith('chat_')) {
      final parts = widget.roomId.split('_');
      if (parts.length == 3) {
        if (parts[1] == currentUser.userId) return parts[2];
        if (parts[2] == currentUser.userId) return parts[1];
      }
    }
    return null;
  }

  Future<void> _pickAndSendImage() async {
    final pickedFile = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (pickedFile == null || !mounted) return;

    final bool? isViewOnce = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _ImagePreviewScreen(imageFile: File(pickedFile.path)),
      ),
    );
    if (isViewOnce == null || !mounted) return;

    final user = ref.read(currentUserProvider);
    if (user == null) return;

    setState(() => _isSending = true);
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendMessage(
            roomId: widget.roomId,
            senderId: user.userId,
            imageFile: File(pickedFile.path),
            isViewOnce: isViewOnce,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send image: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _sendTextMessage([String? presetText]) async {
    final text = (presetText ?? _textController.text).trim();
    if (text.isEmpty || _isSending) return;

    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final bool usedInput = presetText == null;
    if (usedInput) _textController.clear();
    setState(() => _isSending = true);

    try {
      await ref
          .read(chatRepositoryProvider)
          .sendMessage(
            roomId: widget.roomId,
            senderId: user.userId,
            text: text,
          );
    } catch (e) {
      // Restore draft if sending failed so user never loses typed text
      if (usedInput && mounted && _textController.text.isEmpty) {
        _textController.text = text;
        _textController.selection = TextSelection.collapsed(
          offset: text.length,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send message: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _maybeMarkAsRead(ChatRoom? room, UserModel? currentUser) {
    if (room == null || currentUser == null || _markingRead) return;
    final unread = room.unreadCount[currentUser.userId] ?? 0;
    if (unread <= 0) return;

    _markingRead = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await ref
            .read(chatRepositoryProvider)
            .markAsRead(widget.roomId, currentUser.userId);
      } catch (_) {
        // Ignore transient write errors
      } finally {
        _markingRead = false;
      }
    });
  }

  String _subtitleForUser(UserModel user) {
    if (user.role == UserRole.healthcareProfessional &&
        (user.specialty?.trim().isNotEmpty ?? false)) {
      return user.specialty!.trim();
    }
    if (user.role == UserRole.organization &&
        (user.services?.trim().isNotEmpty ?? false)) {
      return user.services!.trim();
    }
    if (user.username != null && user.username!.trim().isNotEmpty) {
      return '@${user.username!.trim()}';
    }
    return 'Tap to view profile';
  }

  bool _isSameCalendarDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  String _formatDateHeader(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(local.year, local.month, local.day);
    final diff = today.difference(msgDay).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (local.year == now.year) return DateFormat('EEE, MMM d').format(local);
    return DateFormat('MMM d, yyyy').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final messagesAsync = ref.watch(chatMessagesProvider(widget.roomId));
    final roomAsync = ref.watch(chatRoomProvider(widget.roomId));
    final room = roomAsync.value;
    final currentUser = ref.watch(currentUserProvider);

    _maybeMarkAsRead(room, currentUser);

    final String? otherUserId = _resolveOtherUserId(currentUser, room);
    final otherUser = otherUserId != null
        ? ref.watch(userByIdProvider(otherUserId)).value
        : null;

    final bool isIncomingRequest =
        room != null &&
        currentUser != null &&
        room.status == 'pending' &&
        room.initiatorId != currentUser.userId &&
        widget.roomType != 'support';

    final bool isOutgoingRequest =
        room != null &&
        currentUser != null &&
        room.status == 'pending' &&
        room.initiatorId == currentUser.userId &&
        widget.roomType != 'support';

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.08 : 0.06,
            ),
          ),
        ),
        title: _buildHeaderTitle(
          context: context,
          theme: theme,
          primary: primary,
          otherUserId: otherUserId,
        ),
        actions: [
          if (widget.roomType != 'support' && otherUserId != null)
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              onSelected: (value) async {
                if (value == 'view_profile') {
                  context.push(
                    AppRoutes.publicProfile(otherUserId),
                    extra: otherUser,
                  );
                } else if (value == 'report_chat') {
                  await showReportContentSheet(
                    context,
                    ref,
                    targetType: 'chat',
                    targetId: widget.roomId,
                    targetLabel: 'Conversation',
                  );
                } else if (value == 'block_user') {
                  final blocked = await confirmAndBlockUser(
                    context,
                    ref,
                    targetUserId: otherUserId,
                    displayName: otherUser?.displayName ?? 'this user',
                  );
                  if (blocked && mounted) {
                    Navigator.of(context).maybePop();
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'view_profile',
                  child: Row(
                    children: [
                      Icon(
                        Icons.person_outline_rounded,
                        size: 19,
                        color: theme.colorScheme.onSurface,
                      ),
                      const SizedBox(width: 10),
                      const Text('View Profile'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'report_chat',
                  child: Row(
                    children: [
                      Icon(
                        Icons.flag_outlined,
                        size: 19,
                        color: Colors.orange,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Report Chat',
                        style: TextStyle(color: Colors.orange),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'block_user',
                  child: Row(
                    children: [
                      Icon(
                        Icons.block_rounded,
                        size: 19,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Block User',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          // --- MESSAGE STREAM ---
          Expanded(
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              behavior: HitTestBehavior.translucent,
              child: messagesAsync.when(
                data: (messages) {
                  // Trigger batch fetch for shared journeys & stories
                  final journeyIds = messages
                      .map((m) => m.sharedJourneyId)
                      .whereType<String>()
                      .toSet()
                      .toList();
                  final storyIds = messages
                      .map((m) => m.sharedStoryId)
                      .whereType<String>()
                      .toSet()
                      .toList();
                  if (journeyIds.isNotEmpty || storyIds.isNotEmpty) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (journeyIds.isNotEmpty) {
                        ref
                            .read(batchMediaProvider.notifier)
                            .loadJourneys(journeyIds);
                      }
                      if (storyIds.isNotEmpty) {
                        ref
                            .read(batchMediaProvider.notifier)
                            .loadStories(storyIds);
                      }
                    });
                  }

                  if (messages.isEmpty) {
                    return _buildEmptyChatState(
                      theme: theme,
                      isDark: isDark,
                      primary: primary,
                      otherUser: otherUser,
                    );
                  }

                  return ListView.builder(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    reverse: true,
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final msg = messages[index];
                      final isMe = msg.senderId == currentUser?.userId;

                      // Because reverse: true, index + 1 is OLDER (visually ABOVE)
                      // and index - 1 is NEWER (visually BELOW).
                      final olderMsg = index + 1 < messages.length
                          ? messages[index + 1]
                          : null;
                      final newerMsg = index - 1 >= 0
                          ? messages[index - 1]
                          : null;

                      final bool showDateHeader =
                          msg.createdAt != null &&
                          (olderMsg == null ||
                              !_isSameCalendarDay(
                                msg.createdAt,
                                olderMsg.createdAt,
                              ));

                      final bool groupedWithAbove =
                          !showDateHeader &&
                          olderMsg != null &&
                          olderMsg.senderId == msg.senderId &&
                          msg.createdAt != null &&
                          olderMsg.createdAt != null &&
                          msg.createdAt!
                                  .difference(olderMsg.createdAt!)
                                  .inMinutes
                                  .abs() <=
                              3;

                      final bool groupedWithBelow =
                          newerMsg != null &&
                          newerMsg.senderId == msg.senderId &&
                          _isSameCalendarDay(
                            msg.createdAt,
                            newerMsg.createdAt,
                          ) &&
                          msg.createdAt != null &&
                          newerMsg.createdAt != null &&
                          newerMsg.createdAt!
                                  .difference(msg.createdAt!)
                                  .inMinutes
                                  .abs() <=
                              3;

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showDateHeader)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.colorScheme.onSurface
                                          .withValues(
                                            alpha: isDark ? 0.10 : 0.08,
                                          ),
                                    ),
                                  ),
                                  child: Text(
                                    _formatDateHeader(msg.createdAt!),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          _MessageBubble(
                            msg: msg,
                            isMe: isMe,
                            roomId: widget.roomId,
                            groupedWithAbove: groupedWithAbove,
                            groupedWithBelow: groupedWithBelow,
                          ),
                        ],
                      );
                    },
                  );
                },
                loading: () => const Center(child: AppLoader()),
                error: (e, st) => Center(child: Text('Error: $e')),
              ),
            ),
          ),

          // --- BOTTOM COMPOSER OR INCOMING REQUEST BANNER ---
          if (isIncomingRequest)
            _buildIncomingRequestBanner(
              theme: theme,
              isDark: isDark,
              otherName: otherUser?.displayName ?? 'This user',
            )
          else ...[
            if (isOutgoingRequest)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.10 : 0.07),
                  border: Border(
                    top: BorderSide(color: primary.withValues(alpha: 0.22)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.schedule_send_rounded,
                      size: 14,
                      color: primary,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        'Message request sent · Waiting for acceptance',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            _buildInputArea(context),
          ],
        ],
      ),
    );
  }

  Widget _buildHeaderTitle({
    required BuildContext context,
    required ThemeData theme,
    required Color primary,
    required String? otherUserId,
  }) {
    if (widget.roomType == 'support') {
      return Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.support_agent_rounded,
              color: theme.colorScheme.onPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Healing Milestones Support',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Icon(Icons.verified_rounded, size: 15, color: primary),
                  ],
                ),
                Text(
                  'Usually replies shortly',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (otherUserId == null) {
      return Text(
        'Chat',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      );
    }

    final otherUserAsync = ref.watch(userByIdProvider(otherUserId));
    return otherUserAsync.when(
      data: (user) {
        if (user == null) {
          return Text(
            'User',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          );
        }
        final isPro =
            user.role == UserRole.healthcareProfessional ||
            user.role == UserRole.organization;
        return GestureDetector(
          onTap: () {
            context.push(
              AppRoutes.publicProfile(user.userId),
              extra: user,
            );
          },
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: [
              AppAvatar(
                imageUrl: user.profilePicture,
                radius: 19,
                role: user.role,
                showRing: isPro,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                            ),
                          ),
                        ),
                        if (user.isVerified) ...[
                          const SizedBox(width: 5),
                          UserBadge(
                            role: user.role,
                            isVerified: user.isVerified,
                            iconSize: 15,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      _subtitleForUser(user),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
      loading: () => Text(
        'Loading...',
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      error: (_, __) => Text(
        'Chat',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildEmptyChatState({
    required ThemeData theme,
    required bool isDark,
    required Color primary,
    required UserModel? otherUser,
  }) {
    final bool isSupport = widget.roomType == 'support';
    final bool isPro =
        otherUser != null &&
        (otherUser.role == UserRole.healthcareProfessional ||
            otherUser.role == UserRole.organization);

    final List<String> starters = isSupport
        ? const [
            'I need help with my account',
            'Question about Vehicle QR Tag',
            'Feedback for the team ✨',
          ]
        : const [
            'Hi! 👋',
            'Hope you’re doing well ✨',
            'Thanks for sharing your journey 🙏',
          ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSupport)
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.support_agent_rounded,
                  color: theme.colorScheme.onPrimary,
                  size: 34,
                ),
              )
            else if (otherUser != null)
              AppAvatar(
                imageUrl: otherUser.profilePicture,
                radius: 34,
                role: otherUser.role,
                showRing: isPro,
              )
            else
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.waving_hand_rounded, color: primary, size: 30),
              ),
            const SizedBox(height: 14),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    isSupport
                        ? 'Healing Milestones Support'
                        : (otherUser?.displayName ?? 'Start a conversation'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (otherUser != null && otherUser.isVerified) ...[
                  const SizedBox(width: 5),
                  UserBadge(
                    role: otherUser.role,
                    isVerified: otherUser.isVerified,
                    iconSize: 16,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isSupport
                  ? 'Ask us anything — we’re here to help.'
                  : (otherUser != null
                        ? _subtitleForUser(otherUser)
                        : 'Send a message to begin.'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: starters.map((text) {
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _sendTextMessage(text);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: primary.withValues(alpha: isDark ? 0.30 : 0.24),
                        ),
                      ),
                      child: Text(
                        text,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIncomingRequestBanner({
    required ThemeData theme,
    required bool isDark,
    required String otherName,
  }) {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.12 : 0.08,
              ),
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$otherName wants to message you',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Accept to reply, or decline to remove this request.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      await ref
                          .read(chatRepositoryProvider)
                          .declineChat(widget.roomId);
                      if (mounted) Navigator.of(context).maybePop();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurfaceVariant,
                      side: BorderSide(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.18,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Decline',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      HapticFeedback.selectionClick();
                      await ref
                          .read(chatRepositoryProvider)
                          .acceptChat(widget.roomId);
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Accept',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputArea(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.08 : 0.06,
            ),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QuickEmojiBar(
              textController: _textController,
              focusNode: _focusNode,
              onEmojiTapped: () => setState(() {}),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: ChatInputField(
                controller: _textController,
                focusNode: _focusNode,
                isLoading: _isSending,
                hasText: _hasText,
                onSend: _sendTextMessage,
                leadingIcon: IconButton(
                  icon: Icon(
                    Icons.image_outlined,
                    size: 22,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onPressed: _isSending ? null : _pickAndSendImage,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends ConsumerWidget {
  final ChatMessage msg;
  final bool isMe;
  final String roomId;
  final bool groupedWithAbove;
  final bool groupedWithBelow;

  const _MessageBubble({
    required this.msg,
    required this.isMe,
    required this.roomId,
    required this.groupedWithAbove,
    required this.groupedWithBelow,
  });

  Widget _buildViewOnceImage(
    BuildContext context,
    WidgetRef ref,
    ChatMessage msg,
    bool isMe,
  ) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    if (msg.isViewed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.remove_red_eye_outlined,
              color: theme.colorScheme.onSurfaceVariant,
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              'Photo opened',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      );
    }

    if (isMe) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_rounded, color: primary, size: 18),
            const SizedBox(width: 8),
            Text(
              'View-once photo sent',
              style: theme.textTheme.bodySmall?.copyWith(
                color: primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: () async {
        if (msg.imageUrl == null) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              extendBodyBehindAppBar: true,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                iconTheme: const IconThemeData(
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black45, blurRadius: 4)],
                ),
              ),
              body: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                clipBehavior: Clip.none,
                child: Center(
                  child: CachedNetworkImage(imageUrl: msg.imageUrl!),
                ),
              ),
            ),
          ),
        );
        ref.read(chatRepositoryProvider).markMessageAsViewed(roomId, msg.id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient(context),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.timer_rounded,
              color: theme.colorScheme.onPrimary,
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              'Tap to view photo',
              style: TextStyle(
                color: theme.colorScheme.onPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmerBox(
    BuildContext context,
    double width,
    double height, {
    double radius = 8,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.white12 : Colors.black12,
      highlightColor: isDark ? Colors.white24 : Colors.black26,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: isDark ? Colors.white : Colors.black,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }

  void _showMessageActions(BuildContext context, WidgetRef ref) {
    final hasText = msg.text != null && msg.text!.trim().isNotEmpty;
    if (!hasText && !isMe) return;

    HapticFeedback.mediumImpact();
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.35,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              if (hasText) ...[
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: msg.text!.trim()));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Message copied'),
                        duration: Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.copy_rounded,
                          size: 19,
                          color: theme.colorScheme.onSurface,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Copy Text',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (isMe)
                  Divider(
                    height: 1,
                    color: theme.dividerColor.withValues(alpha: 0.14),
                  ),
              ],
              if (isMe)
                InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    ref
                        .read(chatRepositoryProvider)
                        .deleteMessage(roomId, msg.id);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.undo_rounded,
                          size: 19,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Unsend Message',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Divider(
                height: 1,
                color: theme.dividerColor.withValues(alpha: 0.14),
              ),
              InkWell(
                onTap: () => Navigator.pop(ctx),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  child: Center(
                    child: Text(
                      'Cancel',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    // Distinct thematic sent bubble vs clean matte received bubble
    final Color sentBg = Color.alphaBlend(
      primary.withValues(alpha: isDark ? 0.22 : 0.16),
      theme.colorScheme.surface,
    );
    final Color sentBorder = primary.withValues(alpha: isDark ? 0.34 : 0.30);

    final Color receivedBg = theme.colorScheme.surface;
    final Color receivedBorder = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    final Color textColor = theme.colorScheme.onSurface;
    final Color timeColor = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: 0.78,
    );

    // Dynamic bubble corner radii for grouped message runs
    const double big = 20;
    const double small = 6;
    final BorderRadius bubbleRadius = isMe
        ? BorderRadius.only(
            topLeft: const Radius.circular(big),
            bottomLeft: const Radius.circular(big),
            topRight: Radius.circular(groupedWithAbove ? small : big),
            bottomRight: Radius.circular(groupedWithBelow ? small : small),
          )
        : BorderRadius.only(
            topRight: const Radius.circular(big),
            bottomRight: const Radius.circular(big),
            topLeft: Radius.circular(groupedWithAbove ? small : big),
            bottomLeft: Radius.circular(groupedWithBelow ? small : small),
          );

    return GestureDetector(
      onLongPress: () => _showMessageActions(context, ref),
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: EdgeInsets.only(
            top: groupedWithAbove ? 2.5 : 8,
            bottom: groupedWithBelow ? 2.5 : 4,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: isMe ? sentBg : receivedBg,
            borderRadius: bubbleRadius,
            border: Border.all(
              color: isMe ? sentBorder : receivedBorder,
              width: 1,
            ),
          ),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          child: Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (msg.imageUrl != null || msg.isViewOnce)
                msg.isViewOnce
                    ? _buildViewOnceImage(context, ref, msg, isMe)
                    : GestureDetector(
                        onTap: () {
                          if (msg.imageUrl == null) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                backgroundColor: Colors.black,
                                extendBodyBehindAppBar: true,
                                appBar: AppBar(
                                  backgroundColor: Colors.transparent,
                                  elevation: 0,
                                  iconTheme: const IconThemeData(
                                    color: Colors.white,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black45,
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                ),
                                body: InteractiveViewer(
                                  minScale: 1.0,
                                  maxScale: 4.0,
                                  clipBehavior: Clip.none,
                                  child: Center(
                                    child: CachedNetworkImage(
                                      imageUrl: msg.imageUrl!,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: CachedNetworkImage(
                          imageUrl: msg.imageUrl ?? '',
                          fit: BoxFit.cover,
                          placeholder: (context, url) =>
                              _buildShimmerBox(context, double.infinity, 200),
                          errorWidget: (context, url, error) => const SizedBox(
                            height: 100,
                            child: Center(child: Icon(Icons.error_outline)),
                          ),
                        ),
                      ),
              if (msg.sharedCheckIn != null)
                _buildSharedCheckInCard(
                  context: context,
                  data: msg.sharedCheckIn!,
                  isMe: isMe,
                )
              else if (msg.sharedJourneyId != null)
                _buildSharedCard(
                  context: context,
                  ref: ref,
                  id: msg.sharedJourneyId!,
                  isJourney: true,
                  isMe: isMe,
                ),
              if (msg.sharedStoryId != null)
                _buildSharedCard(
                  context: context,
                  ref: ref,
                  id: msg.sharedStoryId!,
                  isJourney: false,
                  isMe: isMe,
                ),
              if (msg.sharedProfileId != null)
                _buildSharedProfileCard(
                  context: context,
                  ref: ref,
                  profileId: msg.sharedProfileId!,
                  isMe: isMe,
                ),
              if (msg.text != null && msg.text!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 3),
                  child: Text(
                    msg.text!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 15,
                      height: 1.4,
                      letterSpacing: 0,
                      color: textColor,
                    ),
                  ),
                ),
              if (msg.createdAt != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 12, 7),
                  child: Align(
                    alignment: isMe
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    widthFactor: 1.0,
                    child: Text(
                      DateFormat.jm().format(msg.createdAt!.toLocal()),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: timeColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSharedCheckInCard({
    required BuildContext context,
    required Map<String, dynamic> data,
    required bool isMe,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    JourneyMilestoneModel? milestone;
    try {
      milestone = JourneyMilestoneModel.fromJson(data);
    } catch (_) {
      milestone = null;
    }

    if (milestone == null) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          'Shared check-in unavailable',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }

    final m = milestone;
    final bool isAnonymous = m.visibility == MilestoneVisibility.anonymous;
    final bool hasProTag = m.professionalTag != null;
    final String badgeText = hasProTag
        ? m.professionalTag!.displayName.toUpperCase()
        : (m.emotionStatus?.displayName.toUpperCase() ?? 'CHECK-IN');
    final Color badgeColor = hasProTag
        ? primary
        : (m.emotionStatus?.category.color ?? primary);
    final String authorLabel = isAnonymous
        ? 'Anonymous'
        : (m.authorName?.trim().isNotEmpty == true ? m.authorName!.trim() : 'Member');

    final rawContent = (m.content ?? '').trim();
    final sections = parseStructuredCheckIn(rawContent);
    final readTime = estimateReadTimeLabel(rawContent);

    final String ctaLabel = m.professionalTag == ProfessionalTag.caseStudy
        ? 'Read Case Study'
        : m.professionalTag == ProfessionalTag.protocol
        ? 'Read Protocol'
        : m.professionalTag == ProfessionalTag.research
        ? 'Read Research'
        : hasProTag
        ? 'Read ${m.professionalTag!.displayName}'
        : 'Open Check-In';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          CheckInReaderSheet.show(context, milestone: m);
        },
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.05 : 0.035,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Compact header bar: Badge + Author
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 12, 13, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(
                          alpha: isDark ? 0.18 : 0.13,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badgeText,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: badgeColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 9.5,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              authorLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                          if (!isAnonymous && m.authorIsVerified) ...[
                            const SizedBox(width: 3),
                            UserBadge(
                              role: UserBadge.parseRole(m.authorRole),
                              isVerified: true,
                              iconSize: 12,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Compact 2-3 line preview (never dumps the whole body!)
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 0, 13, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (sections.isNotEmpty) ...[
                      Text(
                        sections.first.heading.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                          letterSpacing: 0.7,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sections.first.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      if (sections.length > 1) ...[
                        const SizedBox(height: 6),
                        Text(
                          '+${sections.length - 1} more ${sections.length - 1 == 1 ? 'section' : 'sections'}${readTime != null ? ' · $readTime' : ''}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ] else if (rawContent.isNotEmpty) ...[
                      Text(
                        rawContent,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ] else if (m.audioUrl != null && m.audioUrl!.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.graphic_eq_rounded,
                            size: 16,
                            color: primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Voice check-in',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Tap-to-read footer strip
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.10 : 0.08,
                      ),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      ctaLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: primary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSharedCard({
    required BuildContext context,
    required WidgetRef ref,
    required String id,
    required bool isJourney,
    required bool isMe,
  }) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final mediaState = ref.watch(batchMediaProvider);
    final fgColor = theme.colorScheme.onSurface;
    final bgColor = theme.colorScheme.onSurface.withValues(alpha: 0.04);

    String? imageUrl;
    late final String title;

    if (isJourney) {
      if (!mediaState.journeys.containsKey(id)) {
        return Padding(
          padding: const EdgeInsets.all(8.0),
          child: _buildShimmerBox(context, double.infinity, 80, radius: 12),
        );
      }
      final journey = mediaState.journeys[id];
      if (journey == null) {
        return Padding(
          padding: const EdgeInsets.all(12.0),
          child: Text(
            'Journey unavailable',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      }
      imageUrl = null;
      title = journey.title;
    } else {
      if (!mediaState.stories.containsKey(id)) {
        return Padding(
          padding: const EdgeInsets.all(8.0),
          child: _buildShimmerBox(context, double.infinity, 150, radius: 12),
        );
      }
      final story = mediaState.stories[id];
      if (story == null) {
        return Padding(
          padding: const EdgeInsets.all(12.0),
          child: Text(
            'Post unavailable',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      }
      imageUrl = story.mainImage;
      title = story.heading;
    }

    return GestureDetector(
      onTap: () {
        if (isJourney) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => JourneyDetailScreen(
                journeyId: id,
                title: title.isNotEmpty ? title : 'Shared Journey',
              ),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StoryDetailScreen(milestoneId: id),
            ),
          );
        }
      },
      child: Container(
        color: bgColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageUrl != null && imageUrl.isNotEmpty)
              CachedNetworkImage(
                imageUrl: imageUrl,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
                placeholder: (context, url) =>
                    _buildShimmerBox(context, double.infinity, 140),
                errorWidget: (context, url, error) => const SizedBox(
                  height: 140,
                  child: Center(child: Icon(Icons.error_outline)),
                ),
              )
            else
              Container(
                height: 96,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.10),
                ),
                child: Center(
                  child: Icon(
                    isJourney
                        ? Icons.folder_special_rounded
                        : Icons.menu_book_rounded,
                    size: 40,
                    color: primary.withValues(alpha: 0.85),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isJourney
                            ? Icons.folder_special_rounded
                            : Icons.menu_book_rounded,
                        size: 13,
                        color: primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isJourney ? 'SHARED JOURNEY' : 'SHARED STORY',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    title.isNotEmpty ? title : 'Untitled',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: fgColor,
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSharedProfileCard({
    required BuildContext context,
    required WidgetRef ref,
    required String profileId,
    required bool isMe,
  }) {
    final theme = Theme.of(context);
    final fgColor = theme.colorScheme.onSurface;
    final bgColor = theme.colorScheme.onSurface.withValues(alpha: 0.04);

    final userAsync = ref.watch(userByIdProvider(profileId));

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PublicProfileScreen(userId: profileId),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        color: bgColor,
        child: userAsync.when(
          data: (user) {
            if (user == null) return const Text('User not found');
            final isPro =
                user.role == UserRole.healthcareProfessional ||
                user.role == UserRole.organization;
            return Row(
              children: [
                AppAvatar(
                  imageUrl: user.profilePicture,
                  radius: 20,
                  role: user.role,
                  showRing: isPro,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.displayName,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: fgColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (user.isVerified) ...[
                            const SizedBox(width: 4),
                            UserBadge(
                              role: user.role,
                              isVerified: user.isVerified,
                              iconSize: 14,
                            ),
                          ],
                        ],
                      ),
                      if (user.username != null && user.username!.isNotEmpty)
                        Text(
                          '@${user.username}',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            );
          },
          loading: () =>
              _buildShimmerBox(context, double.infinity, 56, radius: 12),
          error: (_, __) => const Text('Error loading profile'),
        ),
      ),
    );
  }
}

class _ImagePreviewScreen extends StatefulWidget {
  final File imageFile;
  const _ImagePreviewScreen({required this.imageFile});

  @override
  State<_ImagePreviewScreen> createState() => _ImagePreviewScreenState();
}

class _ImagePreviewScreenState extends State<_ImagePreviewScreen> {
  bool isViewOnce = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              child: Center(
                child: Image.file(widget.imageFile, fit: BoxFit.contain),
              ),
            ),
          ),
          Positioned(
            bottom: 36,
            left: 24,
            right: 24,
            child: SafeArea(
              top: false,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(40),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: Container(
                    height: 64,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(40),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(context, null),
                        ),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => isViewOnce = !isViewOnce);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              gradient: isViewOnce
                                  ? AppTheme.primaryGradient(context)
                                  : null,
                              color: isViewOnce
                                  ? null
                                  : Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isViewOnce
                                      ? Icons.timer_rounded
                                      : Icons.timer_outlined,
                                  color: isViewOnce
                                      ? theme.colorScheme.onPrimary
                                      : Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'View Once',
                                  style: TextStyle(
                                    color: isViewOnce
                                        ? theme.colorScheme.onPrimary
                                        : Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(context, isViewOnce),
                          child: Container(
                            height: 48,
                            width: 48,
                            decoration: BoxDecoration(
                              gradient: AppTheme.primaryGradient(context),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.arrow_upward_rounded,
                              color: theme.colorScheme.onPrimary,
                              size: 24,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
