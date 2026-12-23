import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:healing_milestones/shared/widgets/chat_input_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:go_router/go_router.dart';
import 'package:healing_milestones/core/models/comment_model.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/posts/data/paginated_comments_provider.dart';
import 'package:healing_milestones/features/posts/data/story_providers.dart';
import 'package:healing_milestones/features/journey/data/providers/paginated_journey_comments_provider.dart';
import 'package:healing_milestones/features/journey/data/providers/journey_providers.dart';
import 'package:healing_milestones/features/journey/data/providers/paginated_journey_milestones_provider.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:healing_milestones/shared/widgets/moderation_actions.dart';
import 'package:healing_milestones/shared/widgets/quick_emoji_bar.dart';
import 'package:timeago/timeago.dart' as timeago;

enum CommentThreadType { story, journey }

class UniversalCommentsThread extends ConsumerStatefulWidget {
  final String targetId;
  final String ownerId;
  final String? journeyId; // Only for journey comments
  final CommentThreadType threadType;

  const UniversalCommentsThread({
    Key? key,
    required this.targetId,
    required this.ownerId,
    required this.threadType,
    this.journeyId,
  }) : super(key: key);

  @override
  ConsumerState<UniversalCommentsThread> createState() =>
      _UniversalCommentsThreadState();
}

class _UniversalCommentsThreadState
    extends ConsumerState<UniversalCommentsThread> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    final user = ref.read(currentUserProvider);
    if (user == null) {
      context.push(AppRoutes.login);
      return;
    }

    if (widget.threadType == CommentThreadType.story) {
      final comment = CommentModel(
        commentId: '',
        storyId: widget.targetId,
        commentText: text,
        userId: user.userId,
        createdAt: DateTime.now(),
      );
      await ref.read(commentRepositoryProvider).addComment(comment);

      ref.invalidate(paginatedCommentsProvider(widget.targetId));
      ref.invalidate(paginatedStoriesProvider);
      ref.invalidate(userStoriesProvider(widget.ownerId));
    } else {
      await ref
          .read(journeyRepositoryProvider)
          .addMilestoneComment(widget.targetId, text);

      ref.invalidate(paginatedJourneyCommentsProvider(widget.targetId));
      if (widget.journeyId != null) {
        ref.invalidate(paginatedJourneyMilestonesProvider(widget.journeyId!));
      }
      ref.invalidate(recommendedMilestonesProvider);
      ref.invalidate(followingMilestonesProvider);
    }

    _commentController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final commentsAsync = widget.threadType == CommentThreadType.story
        ? ref.watch(paginatedCommentsProvider(widget.targetId))
        : ref.watch(paginatedJourneyCommentsProvider(widget.targetId));

    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: commentsAsync.when(
              data: (response) {
                final comments = response.items;
                if (comments.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16.0),
                      child: Text(
                        'No comments yet. Be the first!',
                        style: TextStyle(
                          color:
                              (Theme.of(context).textTheme.bodySmall?.color ??
                              Colors.grey),
                        ),
                      ),
                    ),
                  );
                }

                return NotificationListener<ScrollNotification>(
                  onNotification: (ScrollNotification scrollInfo) {
                    if (scrollInfo.metrics.pixels >=
                        scrollInfo.metrics.maxScrollExtent - 50) {
                      if (widget.threadType == CommentThreadType.story) {
                        ref
                            .read(
                              paginatedCommentsProvider(
                                widget.targetId,
                              ).notifier,
                            )
                            .fetchNextPage();
                      } else {
                        ref
                            .read(
                              paginatedJourneyCommentsProvider(
                                widget.targetId,
                              ).notifier,
                            )
                            .fetchNextPage();
                      }
                    }
                    return false;
                  },
                  child: AnimationLimiter(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: comments.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 24),
                      itemBuilder: (context, index) {
                        final comment = comments[index];
                        return AnimationConfiguration.staggeredList(
                          position: index,
                          duration: const Duration(milliseconds: 375),
                          child: SlideAnimation(
                            verticalOffset: 50.0,
                            child: FadeInAnimation(
                              child: _CommentBubble(
                                comment: comment,
                                targetId: widget.targetId,
                                ownerId: widget.ownerId,
                                threadType: widget.threadType,
                                journeyId: widget.journeyId,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
              loading: () => const Center(child: AppLoader()),
              error: (e, st) => Center(child: Text('Error: $e')),
            ),
          ),

          // Input Field
          Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                QuickEmojiBar(
                  textController: _commentController,
                  focusNode: _focusNode,
                  onEmojiTapped: () => setState(() {}),
                  alwaysVisible: true,
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    border: Border(
                      top: BorderSide(color: theme.dividerColor, width: 0.5),
                    ),
                  ),
                  child: ChatInputField(
                    controller: _commentController,
                    focusNode: _focusNode,
                    hintText: 'Add a comment...',
                    onSend: _submitComment,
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

class _CommentBubble extends ConsumerWidget {
  final CommentModel comment;
  final String targetId;
  final String ownerId;
  final CommentThreadType threadType;
  final String? journeyId;

  const _CommentBubble({
    Key? key,
    required this.comment,
    required this.targetId,
    required this.ownerId,
    required this.threadType,
    this.journeyId,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(userByIdProvider(comment.userId));
    final currentUser = ref.watch(currentUserProvider);
    final isOwner = currentUser?.userId == comment.userId;
    final isStoryOwner = currentUser?.userId == ownerId;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        userAsync.when(
          data: (user) => GestureDetector(
            onTap: () {
              if (user != null) {
                Navigator.pop(context); // Close bottom sheet
                context.push(
                  AppRoutes.publicProfile(user.userId),
                  extra: user,
                );
              }
            },
            child: AppAvatar(imageUrl: user?.profilePicture, radius: 16),
          ),
          loading: () => const AppAvatar(imageUrl: null, radius: 16),
          error: (_, __) => const AppAvatar(imageUrl: null, radius: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onLongPress: currentUser != null
                ? () {
                    showModalBottomSheet<void>(
                      context: context,
                      builder: (sheetCtx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isOwner || isStoryOwner)
                              ListTile(
                                leading: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                title: const Text(
                                  'Delete Comment',
                                  style: TextStyle(color: Colors.red),
                                ),
                                onTap: () async {
                                  Navigator.pop(sheetCtx);
                                  if (threadType == CommentThreadType.story) {
                                    await ref
                                        .read(commentRepositoryProvider)
                                        .deleteComment(
                                          targetId,
                                          comment.commentId,
                                        );
                                    ref.invalidate(
                                      paginatedCommentsProvider(targetId),
                                    );
                                    ref.invalidate(paginatedStoriesProvider);
                                    ref.invalidate(userStoriesProvider(ownerId));
                                  } else {
                                    await ref
                                        .read(journeyRepositoryProvider)
                                        .deleteMilestoneComment(
                                          targetId,
                                          comment.commentId,
                                        );
                                    ref.invalidate(
                                      paginatedJourneyCommentsProvider(targetId),
                                    );
                                    if (journeyId != null) {
                                      ref.invalidate(
                                        paginatedJourneyMilestonesProvider(
                                          journeyId!,
                                        ),
                                      );
                                    }
                                    ref.invalidate(
                                      recommendedMilestonesProvider,
                                    );
                                    ref.invalidate(followingMilestonesProvider);
                                  }
                                },
                              ),
                            if (!isOwner) ...[
                              ListTile(
                                leading: const Icon(
                                  Icons.flag_outlined,
                                  color: Colors.orange,
                                ),
                                title: const Text('Report Comment'),
                                onTap: () {
                                  Navigator.pop(sheetCtx);
                                  showReportContentSheet(
                                    context,
                                    ref,
                                    targetType: 'comment',
                                    targetId: comment.commentId,
                                    targetLabel: 'Comment',
                                  );
                                },
                              ),
                              if (comment.userId.isNotEmpty)
                                ListTile(
                                  leading: const Icon(
                                    Icons.block_rounded,
                                    color: Colors.red,
                                  ),
                                  title: const Text(
                                    'Block User',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                  onTap: () async {
                                    Navigator.pop(sheetCtx);
                                    await confirmAndBlockUser(
                                      context,
                                      ref,
                                      targetUserId: comment.userId,
                                      displayName: 'this user',
                                      onBlocked: () {
                                        if (threadType ==
                                            CommentThreadType.story) {
                                          ref.invalidate(
                                            paginatedCommentsProvider(targetId),
                                          );
                                        }
                                      },
                                    );
                                  },
                                ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }
                : null,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(
                  16,
                ).copyWith(topLeft: const Radius.circular(4)),
                border: Border.all(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  userAsync.when(
                    data: (user) => Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          user?.displayName ??
                              '@${user?.username ?? 'Anonymous'}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color:
                                (Theme.of(context).textTheme.bodySmall?.color ??
                                Colors.grey),
                          ),
                        ),
                        Text(
                          timeago.format(comment.createdAt),
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                Theme.of(context).textTheme.bodySmall?.color
                                    ?.withValues(alpha: 0.6) ??
                                Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    loading: () => const Text('Loading...'),
                    error: (_, __) => const Text('Error'),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    comment.commentText,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

void showUniversalCommentsBottomSheet(
  BuildContext context, {
  required String targetId,
  required String ownerId,
  required CommentThreadType threadType,
  String? journeyId,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).scaffoldBackgroundColor.withValues(alpha: 0.85),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(
                color: Theme.of(context).primaryColor.withValues(alpha: 0.35),
                width: 0.5,
              ),
            ),
          ),
          child: DraggableScrollableSheet(
            initialChildSize: 0.78,
            minChildSize: 0.4,
            maxChildSize: 0.95,
            expand: false,
            builder: (context, scrollController) {
              return Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24.0,
                      vertical: 4.0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Theme.of(context).colorScheme.surface,
                            border: Border.all(
                              color: Theme.of(
                                context,
                              ).dividerColor.withValues(alpha: 0.2),
                            ),
                          ),
                          child: IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded, size: 24),
                            style: IconButton.styleFrom(
                              padding: const EdgeInsets.all(12),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Comments',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Divider(
                    height: 1,
                    color: Theme.of(
                      context,
                    ).dividerColor.withValues(alpha: 0.2),
                  ),
                  Expanded(
                    child: UniversalCommentsThread(
                      targetId: targetId,
                      ownerId: ownerId,
                      threadType: threadType,
                      journeyId: journeyId,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
