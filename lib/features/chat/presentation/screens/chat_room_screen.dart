import 'package:healing_milestones/core/router/app_routes.dart';

import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/moderation_actions.dart';
import 'dart:io';
import 'package:healing_milestones/features/journey/presentation/screens/journey_detail_screen.dart';
import 'package:healing_milestones/features/milestone/presentation/screens/story_detail_screen.dart';
import 'package:healing_milestones/features/profile/presentation/screens/public_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:healing_milestones/shared/widgets/chat_input_field.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:healing_milestones/shared/widgets/quick_emoji_bar.dart';
import 'package:flutter/cupertino.dart';
import 'dart:ui';
import 'package:shimmer/shimmer.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:healing_milestones/features/chat/presentation/providers/batch_media_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/chat/presentation/providers/chat_providers.dart';
import 'package:healing_milestones/features/chat/data/models/chat_models.dart';
import 'package:timeago/timeago.dart' as timeago;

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

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() { setState(() {}); });
    _textController.addListener(() {
      if (_hasText != _textController.text.isNotEmpty) {
        setState(() {
          _hasText = _textController.text.isNotEmpty;
        });
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _pickAndSendImage() async {
    final pickedFile = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70, // Compress image natively
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (pickedFile == null) return;

    // Show Full-Screen Image Preview with View Once toggle
    bool? isViewOnce = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _ImagePreviewScreen(imageFile: File(pickedFile.path)),
      ),
    );

    if (isViewOnce == null) return; // User cancelled

    final user = ref.read(currentUserProvider);
    if (user == null || user.userId == null) return;

    setState(() => _isSending = true);
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendMessage(
            roomId: widget.roomId,
            senderId: user.userId!,
            imageFile: File(pickedFile.path),
            isViewOnce: isViewOnce,
          );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to send image: $e')));
    } finally {
      setState(() => _isSending = false);
    }
  }

  Future<void> _sendTextMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    final user = ref.read(currentUserProvider);
    if (user == null || user.userId == null) return;

    _textController.clear();
    setState(() => _isSending = true);

    try {
      await ref
          .read(chatRepositoryProvider)
          .sendMessage(
            roomId: widget.roomId,
            senderId: user.userId!,
            text: text,
          );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to send message: $e')));
    } finally {
      setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(chatMessagesProvider(widget.roomId));
    final currentUser = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Builder(
          builder: (context) {
            final theme = Theme.of(context);

            if (widget.roomType == 'support') {
              return Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: theme.colorScheme.primary,
                    child: Icon(
                      Icons.support_agent,
                      color: theme.colorScheme.onPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Healing Milestones Support',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              );
            }

            String? otherUserId;
            if (widget.roomId.startsWith('chat_') && currentUser != null) {
              final parts = widget.roomId.split('_');
              if (parts.length == 3) {
                if (parts[1] == currentUser.userId)
                  otherUserId = parts[2];
                else if (parts[2] == currentUser.userId)
                  otherUserId = parts[1];
              }
            }

            if (otherUserId == null)
              return Text('Chat', style: theme.textTheme.titleMedium);

            final otherUserAsync = ref.watch(userByIdProvider(otherUserId));
            return otherUserAsync.when(
              data: (user) {
                if (user == null)
                  return Text('User', style: theme.textTheme.titleMedium);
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
                      AppAvatar(imageUrl: user.profilePicture, radius: 18),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          user.displayName,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              },
              loading: () =>
                  Text('Loading...', style: theme.textTheme.titleMedium),
              error: (_, __) =>
                  Text('Chat', style: theme.textTheme.titleMedium),
            );
          },
        ),
        actions: [
          if (widget.roomType != 'support' &&
              widget.roomId.startsWith('chat_') &&
              currentUser != null)
            Builder(
              builder: (ctx) {
                String? otherUid;
                final parts = widget.roomId.split('_');
                if (parts.length == 3) {
                  if (parts[1] == currentUser.userId) {
                    otherUid = parts[2];
                  } else if (parts[2] == currentUser.userId) {
                    otherUid = parts[1];
                  }
                }
                if (otherUid == null) return const SizedBox.shrink();
                final targetUid = otherUid;
                return PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (value) async {
                    if (value == 'report_chat') {
                      await showReportContentSheet(
                        ctx,
                        ref,
                        targetType: 'chat',
                        targetId: widget.roomId,
                        targetLabel: 'Conversation',
                      );
                    } else if (value == 'block_user') {
                      final blocked = await confirmAndBlockUser(
                        ctx,
                        ref,
                        targetUserId: targetUid,
                        displayName: 'this user',
                      );
                      if (blocked && mounted) {
                        Navigator.of(context).maybePop();
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'report_chat',
                      child: Row(
                        children: [
                          Icon(Icons.flag_outlined,
                              size: 19, color: Colors.orange),
                          SizedBox(width: 8),
                          Text('Report Chat',
                              style: TextStyle(color: Colors.orange)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'block_user',
                      child: Row(
                        children: [
                          Icon(Icons.block_rounded,
                              size: 19, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Block User',
                              style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: messagesAsync.when(
              data: (messages) {
                // Trigger batch fetch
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
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (journeyIds.isNotEmpty)
                    ref
                        .read(batchMediaProvider.notifier)
                        .loadJourneys(journeyIds);
                  if (storyIds.isNotEmpty)
                    ref.read(batchMediaProvider.notifier).loadStories(storyIds);

                  // Mark chat as read
                  if (currentUser?.userId != null) {
                    ref
                        .read(chatRepositoryProvider)
                        .markAsRead(widget.roomId, currentUser!.userId!);
                  }
                });

                if (messages.isEmpty) {
                  return const Center(child: Text('Say hi!'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 130, top: 16),
                  reverse: true, // Newest at bottom
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isMe = msg.senderId == currentUser?.userId;
                    return _MessageBubble(
                      msg: msg,
                      isMe: isMe,
                      roomId: widget.roomId,
                    );
                  },
                );
              },
              loading: () => const Center(child: AppLoader()),
              error: (e, st) => Center(child: Text('Error: $e')),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildInputArea(context),
          ),
        ],
      ),
    );
  }

  final List<String> _quickEmojis = [
    '❤️',
    '🫂',
    '🙌',
    '✨',
    '🌻',
    '🔥',
    '👏',
    '💯',
    '💪',
    '🙏',
  ];

  Widget _buildQuickEmojis(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      color: Colors.transparent,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: _quickEmojis.map((emoji) {
            return Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  final currentText = _textController.text;
                  final selection = _textController.selection;
                  if (selection.isValid && selection.start >= 0) {
                    final newText = currentText.replaceRange(
                      selection.start,
                      selection.end,
                      emoji,
                    );
                    _textController.value = TextEditingValue(
                      text: newText,
                      selection: TextSelection.collapsed(
                        offset: selection.start + emoji.length,
                      ),
                    );
                  } else {
                    _textController.text = currentText + emoji;
                    _textController.selection = TextSelection.collapsed(
                      offset: _textController.text.length,
                    );
                  }

                  // Trigger state update to show send button
                  setState(() {});
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 18)),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildInputArea(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QuickEmojiBar(
            textController: _textController,
            focusNode: _focusNode,
            onEmojiTapped: () => setState(() {}),
          ),
          Container(
            padding: const EdgeInsets.only(
              left: 12.0,
              right: 12.0,
              bottom: 24.0,
            ),
            color: theme.scaffoldBackgroundColor,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ChatInputField(
                    controller: _textController,
                    focusNode: _focusNode,
                    isLoading: _isSending,
                    hasText: _hasText,
                    onSend: _sendTextMessage,
                    trailingIcon: IconButton(
                      icon: Icon(
                        Icons.image_outlined,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                      onPressed: _pickAndSendImage,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends ConsumerWidget {
  Widget _buildViewOnceImage(
    BuildContext context,
    WidgetRef ref,
    ChatMessage msg,
    bool isMe,
  ) {
    if (msg.isViewed) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.withOpacity(0.3)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.remove_red_eye_outlined,
              color: Colors.grey.shade600,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'Opened',
              style: TextStyle(
                color: Colors.grey.shade600,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      );
    }

    if (isMe) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.withOpacity(0.3)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.timer_rounded,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'Photo Sent',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: () async {
        if (msg.imageUrl == null) return;
        // View the photo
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

        // Once popped, mark as viewed!
        ref.read(chatRepositoryProvider).markMessageAsViewed(roomId, msg.id);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Theme.of(context).colorScheme.primary,
              Theme.of(context).colorScheme.secondary,
            ],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.timer_rounded, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text(
              'Tap to View Photo',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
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

  final ChatMessage msg;
  final bool isMe;
  final String roomId;

  const _MessageBubble({
    required this.msg,
    required this.isMe,
    required this.roomId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Sleek monochrome palette
    final sentColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFF1C1C1E);

    final receivedColor = isDark
        ? const Color(0xFF1C1C1E)
        : const Color(0xFFF1F1F1);

    final sentTextColor = Colors.white;
    final receivedTextColor = isDark ? Colors.white : Colors.black87;

    return GestureDetector(
      onLongPress: isMe
          ? () {
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.transparent,
                builder: (ctx) => Container(
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 8),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.dividerColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          'Unsend message?',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          'This message will be unsent for everyone in the chat.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Divider(
                        height: 1,
                        color: theme.dividerColor.withValues(alpha: 0.1),
                      ),
                      InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          ref
                              .read(chatRepositoryProvider)
                              .deleteMessage(roomId, msg.id);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Unsend',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        color: theme.dividerColor.withValues(alpha: 0.1),
                      ),
                      InkWell(
                        onTap: () => Navigator.pop(ctx),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Cancel',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              );
            }
          : null,
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: isMe ? sentColor : receivedColor,
            borderRadius: BorderRadius.circular(22).copyWith(
              bottomRight: isMe
                  ? const Radius.circular(6)
                  : const Radius.circular(22),
              bottomLeft: isMe
                  ? const Radius.circular(22)
                  : const Radius.circular(6),
            ),
          ),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (msg.imageUrl != null || msg.isViewOnce)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: msg.isViewOnce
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
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: CachedNetworkImage(
                              imageUrl: msg.imageUrl ?? '',
                              fit: BoxFit.cover,
                              placeholder: (context, url) => _buildShimmerBox(
                                context,
                                double.infinity,
                                200,
                              ),
                              errorWidget: (context, url, error) =>
                                  const SizedBox(
                                    height: 100,
                                    child: Center(
                                      child: Icon(Icons.error_outline),
                                    ),
                                  ),
                            ),
                          ),
                        ),
                ),
              if (msg.sharedJourneyId != null)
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
                  padding: const EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 12,
                    bottom: 4,
                  ),
                  child: Text(
                    msg.text!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w500,
                      letterSpacing: .7,
                      color: isMe ? sentTextColor : receivedTextColor,
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              if (msg.createdAt != null)
                Padding(
                  padding: const EdgeInsets.only(
                    left: 12,
                    right: 12,
                    bottom: 8,
                    top: 2,
                  ),
                  child: Text(
                    timeago.format(msg.createdAt!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: isMe
                          ? sentTextColor.withValues(alpha: 0.6)
                          : receivedTextColor.withValues(alpha: 0.6),
                    ),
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
    final mediaState = ref.watch(batchMediaProvider);
    final fgColor = isMe ? Colors.white : theme.colorScheme.onSurface;
    final bgColor = isMe
        ? Colors.black.withValues(alpha: 0.15)
        : Colors.black.withValues(alpha: 0.1);

    String? imageUrl;
    String? title;

    if (isJourney) {
      if (!mediaState.journeys.containsKey(id)) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: _buildShimmerBox(context, double.infinity, 80, radius: 12),
        );
      }
      final journey = mediaState.journeys[id];
      if (journey == null) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            'Journey unavailable',
            style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
          ),
        );
      }
      imageUrl = null;
      title = journey.title;
    } else {
      if (!mediaState.stories.containsKey(id)) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: _buildShimmerBox(context, double.infinity, 160, radius: 12),
        );
      }
      final story = mediaState.stories[id];
      if (story == null) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            'Post unavailable',
            style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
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
                title: title ?? 'Shared Journey',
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
        decoration: BoxDecoration(
          color: bgColor,
          // No border radius here since the outer bubble clips it now!
        ),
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
                height: 120,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.black.withValues(alpha: 0.3),
                      Colors.black.withValues(alpha: 0.1),
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(
                    isJourney
                        ? Icons.folder_special_rounded
                        : Icons.menu_book_rounded,
                    size: 48,
                    color: isJourney
                        ? theme.colorScheme.primary.withValues(alpha: 0.8)
                        : Colors.white.withValues(alpha: 0.5),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(
                left: 16,
                right: 16,
                top: 12,
                bottom: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isJourney
                            ? Icons.folder_special_rounded
                            : Icons.menu_book_rounded,
                        size: 14,
                        color: fgColor.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isJourney ? 'Shared Journey' : 'Shared Post',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: fgColor.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title ?? 'Untitled',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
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
    final fgColor = isMe ? Colors.white : theme.colorScheme.onSurface;
    final bgColor = isMe
        ? Colors.black.withValues(alpha: 0.15)
        : Colors.black.withValues(alpha: 0.1);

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
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          // No border radius here since the outer bubble clips it now!
        ),
        child: userAsync.when(
          data: (user) {
            if (user == null) return const Text('User not found');
            return Row(
              children: [
                AppAvatar(imageUrl: user.profilePicture, radius: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.displayName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: fgColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (user.username != null)
                        Text(
                          '@${user.username}',
                          style: TextStyle(
                            fontSize: 12,
                            color: fgColor.withValues(alpha: 0.8),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
          loading: () =>
              _buildShimmerBox(context, double.infinity, 60, radius: 12),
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
          // Image Preview
          Positioned.fill(
            child: InteractiveViewer(
              child: Center(
                child: Image.file(widget.imageFile, fit: BoxFit.contain),
              ),
            ),
          ),

          // Bottom Controls
          Positioned(
            bottom: 40,
            left: 30,
            right: 30,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(40),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(40),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Left: Cancel Button
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.pop(context, null),
                      ),

                      // Middle: View Once Toggle
                      GestureDetector(
                        onTap: () => setState(() => isViewOnce = !isViewOnce),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isViewOnce
                                ? theme.colorScheme.primary
                                : Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isViewOnce
                                    ? Icons.timer_rounded
                                    : Icons.timer_outlined,
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'View Once',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Right: Send Button
                      GestureDetector(
                        onTap: () => Navigator.pop(context, isViewOnce),
                        child: Container(
                          height: 48,
                          width: 48,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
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
