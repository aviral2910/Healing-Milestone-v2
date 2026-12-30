import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:go_router/go_router.dart';
import 'package:healing_milestones/core/models/comment_model.dart';
import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/journey/data/providers/journey_providers.dart';
import 'package:healing_milestones/features/journey/data/providers/paginated_journey_comments_provider.dart';
import 'package:healing_milestones/features/journey/data/providers/paginated_journey_milestones_provider.dart';
import 'package:healing_milestones/features/posts/data/paginated_comments_provider.dart';
import 'package:healing_milestones/features/posts/data/story_providers.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/chat_input_field.dart';
import 'package:healing_milestones/shared/widgets/moderation_actions.dart';
import 'package:healing_milestones/shared/widgets/quick_emoji_bar.dart';
import 'package:shimmer/shimmer.dart';
import 'package:timeago/timeago.dart' as timeago;

enum CommentThreadType { story, journey }

void _invalidateCommentProviders(
  WidgetRef ref, {
  required CommentThreadType threadType,
  required String targetId,
  required String ownerId,
  String? journeyId,
}) {
  if (threadType == CommentThreadType.story) {
    ref.invalidate(paginatedCommentsProvider(targetId));
    ref.invalidate(paginatedStoriesProvider);
    ref.invalidate(userStoriesProvider(ownerId));
  } else {
    ref.invalidate(paginatedJourneyCommentsProvider(targetId));
    if (journeyId != null) {
      ref.invalidate(paginatedJourneyMilestonesProvider(journeyId));
      ref.invalidate(
        paginatedJourneyMilestonesProvider(journeyId, isPublic: true),
      );
    }
    ref.invalidate(recommendedMilestonesProvider);
    ref.invalidate(followingMilestonesProvider);
    ref.invalidate(myFloatingMilestonesProvider);
    ref.invalidate(allCheckinsProvider);
  }
}

class UniversalCommentsThread extends ConsumerStatefulWidget {
  final String targetId;
  final String ownerId;
  final String? journeyId; // Only for journey comments
  final CommentThreadType threadType;
  final ScrollController? scrollController;

  const UniversalCommentsThread({
    super.key,
    required this.targetId,
    required this.ownerId,
    required this.threadType,
    this.journeyId,
    this.scrollController,
  });

  @override
  ConsumerState<UniversalCommentsThread> createState() =>
      _UniversalCommentsThreadState();
}

class _UniversalCommentsThreadState
    extends ConsumerState<UniversalCommentsThread> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onStateChanged);
    _commentController.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onStateChanged);
    _commentController.removeListener(_onStateChanged);
    _commentController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _isSubmitting) return;

    final user = ref.read(currentUserProvider);
    if (user == null) {
      context.push(AppRoutes.login);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (widget.threadType == CommentThreadType.story) {
        final comment = CommentModel(
          commentId: '',
          storyId: widget.targetId,
          commentText: text,
          userId: user.userId,
          createdAt: DateTime.now(),
        );
        await ref.read(commentRepositoryProvider).addComment(comment);
      } else {
        await ref
            .read(journeyRepositoryProvider)
            .addMilestoneComment(widget.targetId, text);
      }

      _invalidateCommentProviders(
        ref,
        threadType: widget.threadType,
        targetId: widget.targetId,
        ownerId: widget.ownerId,
        journeyId: widget.journeyId,
      );

      HapticFeedback.lightImpact();
      _commentController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not post comment: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final commentsAsync = widget.threadType == CommentThreadType.story
        ? ref.watch(paginatedCommentsProvider(widget.targetId))
        : ref.watch(paginatedJourneyCommentsProvider(widget.targetId));

    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Column(
      children: [
        Expanded(
          child: commentsAsync.when(
            data: (response) {
              final comments = response.items;
              if (comments.isEmpty) {
                return CustomScrollView(
                  controller: widget.scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: theme.scaffoldBackgroundColor
                                      .withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: theme.dividerColor.withValues(
                                      alpha: 0.22,
                                    ),
                                  ),
                                ),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 24,
                                  color: primary.withValues(alpha: 0.85),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'No comments yet',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Be the first to share a supportive note.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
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

              return NotificationListener<ScrollNotification>(
                onNotification: (ScrollNotification scrollInfo) {
                  if (scrollInfo.metrics.pixels >=
                      scrollInfo.metrics.maxScrollExtent - 80) {
                    if (widget.threadType == CommentThreadType.story) {
                      ref
                          .read(
                            paginatedCommentsProvider(widget.targetId).notifier,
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
                    controller: widget.scrollController,
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                    itemCount: comments.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final comment = comments[index];
                      return AnimationConfiguration.staggeredList(
                        position: index,
                        duration: const Duration(milliseconds: 260),
                        child: SlideAnimation(
                          verticalOffset: 24.0,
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
            loading: () => _CommentsShimmerList(
              scrollController: widget.scrollController,
            ),
            error: (e, st) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load comments',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),

        // Keyboard-safe Bottom Composer
        Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor.withValues(alpha: 0.92),
              border: Border(
                top: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.16),
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  QuickEmojiBar(
                    textController: _commentController,
                    focusNode: _focusNode,
                    onEmojiTapped: () => setState(() {}),
                    alwaysVisible: true,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: ChatInputField(
                      controller: _commentController,
                      focusNode: _focusNode,
                      hintText: 'Add a supportive comment...',
                      isLoading: _isSubmitting,
                      hasText: _commentController.text.trim().isNotEmpty,
                      onSend: _submitComment,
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

class _CommentBubble extends ConsumerWidget {
  final CommentModel comment;
  final String targetId;
  final String ownerId;
  final CommentThreadType threadType;
  final String? journeyId;

  const _CommentBubble({
    required this.comment,
    required this.targetId,
    required this.ownerId,
    required this.threadType,
    this.journeyId,
  });

  void _showActionsSheet(
    BuildContext context,
    WidgetRef ref, {
    required bool isOwner,
    required bool isPostOwner,
    required String displayName,
  }) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.2),
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: theme.dividerColor.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                if (isOwner || isPostOwner)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.red,
                    ),
                    title: const Text(
                      'Delete Comment',
                      style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      try {
                        if (threadType == CommentThreadType.story) {
                          await ref
                              .read(commentRepositoryProvider)
                              .deleteComment(targetId, comment.commentId);
                        } else {
                          await ref
                              .read(journeyRepositoryProvider)
                              .deleteMilestoneComment(
                                targetId,
                                comment.commentId,
                              );
                        }
                        _invalidateCommentProviders(
                          ref,
                          threadType: threadType,
                          targetId: targetId,
                          ownerId: ownerId,
                          journeyId: journeyId,
                        );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to delete: $e')),
                          );
                        }
                      }
                    },
                  ),
                if (!isOwner) ...[
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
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
                          displayName: displayName,
                          onBlocked: () {
                            _invalidateCommentProviders(
                              ref,
                              threadType: threadType,
                              targetId: targetId,
                              ownerId: ownerId,
                              journeyId: journeyId,
                            );
                          },
                        );
                      },
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final userAsync = ref.watch(userByIdProvider(comment.userId));
    final currentUser = ref.watch(currentUserProvider);
    final bool isOwner = currentUser?.userId == comment.userId;
    final bool isPostOwner = currentUser?.userId == ownerId;
    final bool isAuthorComment = comment.userId == ownerId;
    final user = userAsync.value;

    final String resolvedName = user != null
        ? (user.displayName.trim().isNotEmpty
              ? user.displayName.trim()
              : '@${user.username ?? 'Member'}')
        : (userAsync.isLoading ? 'Loading...' : 'Member');

    void openActions() {
      if (currentUser == null) return;
      _showActionsSheet(
        context,
        ref,
        isOwner: isOwner,
        isPostOwner: isPostOwner,
        displayName: resolvedName,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            if (user != null) {
              Navigator.pop(context);
              context.push(AppRoutes.publicProfile(user.userId), extra: user);
            }
          },
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: AppAvatar(
              imageUrl: user?.profilePicture,
              radius: 17,
              role: user?.role.name,
              showRing: true,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: GestureDetector(
            onLongPress: currentUser != null ? openActions : null,
            child: Container(
              padding: const EdgeInsets.fromLTRB(13, 10, 10, 11),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(18).copyWith(
                  topLeft: const Radius.circular(5),
                ),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.18),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: userAsync.isLoading && user == null
                                  ? Shimmer.fromColors(
                                      baseColor:
                                          theme.brightness == Brightness.dark
                                          ? Colors.white10
                                          : Colors.black12,
                                      highlightColor:
                                          theme.brightness == Brightness.dark
                                          ? Colors.white24
                                          : Colors.black26,
                                      child: Container(
                                        width: 88,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                      ),
                                    )
                                  : Text(
                                      resolvedName,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                            ),
                            if (user != null && user.isVerified) ...[
                              const SizedBox(width: 4),
                              UserBadge(
                                role: user.role,
                                isVerified: user.isVerified,
                                iconSize: 12,
                              ),
                            ],
                            if (isAuthorComment) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Author',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 6),
                            Text(
                              '· ${timeago.format(comment.createdAt, locale: 'en_short')}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.75),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (currentUser != null)
                        InkWell(
                          onTap: openActions,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 2, 0, 2),
                            child: Icon(
                              Icons.more_vert_rounded,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    comment.commentText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface,
                      height: 1.45,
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

class _CommentsShimmerList extends StatelessWidget {
  final ScrollController? scrollController;

  const _CommentsShimmerList({this.scrollController});

  static const _skeletonSpecs = [
    (nameWidth: 108.0, line1Factor: 0.94, line2Factor: 0.62),
    (nameWidth: 84.0, line1Factor: 0.78, line2Factor: 0.0),
    (nameWidth: 124.0, line1Factor: 0.96, line2Factor: 0.80),
    (nameWidth: 92.0, line1Factor: 0.86, line2Factor: 0.48),
    (nameWidth: 102.0, line1Factor: 0.72, line2Factor: 0.0),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final base = isDark ? Colors.white10 : Colors.black12;
    final highlight = isDark ? Colors.white24 : Colors.black26;
    final bubbleFill = theme.scaffoldBackgroundColor.withValues(alpha: 0.55);
    final bubbleBorder = theme.dividerColor.withValues(alpha: 0.18);

    return ListView.separated(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      itemCount: _skeletonSpecs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final spec = _skeletonSpecs[index];
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Shimmer.fromColors(
                baseColor: base,
                highlightColor: highlight,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(13, 12, 14, 13),
                decoration: BoxDecoration(
                  color: bubbleFill,
                  borderRadius: BorderRadius.circular(18).copyWith(
                    topLeft: const Radius.circular(5),
                  ),
                  border: Border.all(color: bubbleBorder),
                ),
                child: Shimmer.fromColors(
                  baseColor: base,
                  highlightColor: highlight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: spec.nameWidth,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 28,
                            height: 10,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FractionallySizedBox(
                        widthFactor: spec.line1Factor,
                        child: Container(
                          height: 11,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      if (spec.line2Factor > 0) ...[
                        const SizedBox(height: 7),
                        FractionallySizedBox(
                          widthFactor: spec.line2Factor,
                          child: Container(
                            height: 11,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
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
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        final theme = Theme.of(context);
        final primary = theme.colorScheme.primary;

        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.22),
              ),
            ),
          ),
          child: Column(
            children: [
              // Drag handle + Cohesive Header (matching Visibility & Reader sheets)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.dividerColor.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Consumer(
                          builder: (context, ref, _) {
                            final commentsAsync =
                                threadType == CommentThreadType.story
                                ? ref.watch(
                                    paginatedCommentsProvider(targetId),
                                  )
                                : ref.watch(
                                    paginatedJourneyCommentsProvider(targetId),
                                  );
                            final count = commentsAsync.value?.items.length;

                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Comments',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (count != null && count > 0) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primary.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '$count',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: primary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, size: 22),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: theme.dividerColor.withValues(alpha: 0.16),
              ),
              Expanded(
                child: UniversalCommentsThread(
                  targetId: targetId,
                  ownerId: ownerId,
                  threadType: threadType,
                  journeyId: journeyId,
                  scrollController: scrollController,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
