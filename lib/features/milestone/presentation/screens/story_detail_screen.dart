import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/features/milestone/presentation/widgets/expanded_tts_bar.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/moderation_actions.dart';

import '../../../../core/models/media_attachment.dart';
import '../../../../core/models/story_model.dart';
import '../../../../core/models/user_model.dart';
import '../../../../core/presentation/widgets/user_badge.dart';
import '../../../../core/presentation/widgets/verified_story_badge.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/interaction_section.dart';
import '../../../accessibility/data/accessibility_providers.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../posts/data/story_providers.dart';
import '../../../posts/presentation/widgets/post_display_widget.dart';
import '../providers/post_creation_state.dart';
import '../widgets/milestone_media_gallery.dart';
import 'immersive_reading_screen.dart';

class StoryDetailScreen extends HookConsumerWidget {
  final String milestoneId;

  const StoryDetailScreen({super.key, required this.milestoneId});

  String _formatDate(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inDays > 0) return '${difference.inDays}d ago';
    if (difference.inHours > 0) return '${difference.inHours}h ago';
    if (difference.inMinutes > 0) return '${difference.inMinutes}m ago';
    return 'Just now';
  }

  void _navigateBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  Future<void> _openFocusMode(
    BuildContext context,
    ScrollController mainScrollController,
    String content, {
    double initialDy = 120.0,
  }) async {
    if (content.trim().isEmpty) return;
    HapticFeedback.selectionClick();
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [SystemUiOverlay.bottom],
    );
    if (!context.mounted) return;

    final delta = await Navigator.of(context).push<double>(
      PageRouteBuilder(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (ctx, animation, secondaryAnimation) => FadeTransition(
          opacity: animation,
          child: ImmersiveReadingScreen(content: content, initialDy: initialDy),
        ),
      ),
    );

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    if (delta != null && delta != 0 && mainScrollController.hasClients) {
      final target = (mainScrollController.offset + delta).clamp(
        0.0,
        mainScrollController.position.maxScrollExtent,
      );
      mainScrollController.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storyAsync = ref.watch(storyByIdProvider(milestoneId));
    final theme = AppTheme.storyTheme(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final mainScrollController = useScrollController();
    final readingProgress = useValueNotifier<double>(0.0);
    final storyBodyKey = useMemoized(GlobalKey.new);

    double currentBodyDy() {
      final renderBox =
          storyBodyKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox != null && renderBox.hasSize) {
        return renderBox.localToGlobal(Offset.zero).dy;
      }
      return 120.0;
    }

    useEffect(() {
      void onScroll() {
        if (!mainScrollController.hasClients) return;
        final maxExtent = mainScrollController.position.maxScrollExtent;
        if (maxExtent <= 0) {
          readingProgress.value = 0.0;
        } else {
          readingProgress.value = (mainScrollController.offset / maxExtent)
              .clamp(0.0, 1.0);
        }
      }

      mainScrollController.addListener(onScroll);
      return () => mainScrollController.removeListener(onScroll);
    }, [mainScrollController]);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _navigateBack(context);
      },
      child: Theme(
        data: theme,
        child: storyAsync.when(
          loading: () => Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: const Center(child: AppLoader()),
          ),
          error: (error, stack) => Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                onPressed: () => _navigateBack(context),
              ),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 40,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Could not load this story',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(storyByIdProvider(milestoneId)),
                      style: TextButton.styleFrom(
                        foregroundColor: primary,
                        backgroundColor: primary.withValues(
                          alpha: isDark ? 0.14 : 0.10,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                      child: const Text(
                        'Try Again',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          data: (story) {
            if (story == null) {
              return Scaffold(
                backgroundColor: theme.scaffoldBackgroundColor,
                appBar: AppBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  leading: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                    ),
                    onPressed: () => _navigateBack(context),
                  ),
                ),
                body: Center(
                  child: Text(
                    'Story not found',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }

            final userAsync = story.author != null
                ? AsyncData<UserModel?>(story.author)
                : ref.watch(userByIdProvider(story.authorId));

            final String? coverUrl =
                story.mainImage.isNotEmpty && story.mainImage.startsWith('http')
                ? story.mainImage
                : null;
            final MediaAttachment? coverAttachment = coverUrl != null
                ? MediaAttachment(
                    mediaId: 'main',
                    url: coverUrl,
                    title: 'Cover Image',
                    description: '',
                    isSensitive: false,
                    uploadedAt: story.publishedAt,
                  )
                : null;

            final List<MediaAttachment> extraMedia = [];
            for (var i = 0; i < story.imageAssets.length; i++) {
              final url = story.imageAssets[i];
              if (url.isNotEmpty && url != coverUrl) {
                extraMedia.add(
                  MediaAttachment(
                    mediaId: 'asset_$i',
                    url: url,
                    title: 'Image ${i + 1}',
                    description: '',
                    isSensitive: false,
                    uploadedAt: story.publishedAt,
                  ),
                );
              }
            }

            return Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              bottomNavigationBar: InteractionSection(
                story: story,
                isCompactBar: true,
              ),
              body: RefreshIndicator(
                color: primary,
                backgroundColor: theme.colorScheme.surface,
                onRefresh: () async {
                  ref.invalidate(storyByIdProvider(milestoneId));
                  await Future<void>.delayed(const Duration(milliseconds: 250));
                },
                child: CustomScrollView(
                  controller: mainScrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    SliverAppBar(
                      pinned: true,
                      backgroundColor: theme.scaffoldBackgroundColor,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      leading: IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 20,
                        ),
                        onPressed: () => _navigateBack(context),
                      ),
                      actions: [
                        if (story.description.trim().isNotEmpty)
                          IconButton(
                            tooltip: 'Focus Reading Mode',
                            icon: Icon(
                              Icons.fullscreen_rounded,
                              size: 22,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            onPressed: () => _openFocusMode(
                              context,
                              mainScrollController,
                              story.description,
                              initialDy: currentBodyDy(),
                            ),
                          ),
                        Consumer(
                          builder: (context, ref, child) {
                            final accessibilityState = ref.watch(
                              accessibilityProvider,
                            );
                            final isGreyscale =
                                accessibilityState.isGreyscaleMode;
                            if (accessibilityState.showGreyscaleFloatingIcon) {
                              return const SizedBox.shrink();
                            }
                            return IconButton(
                              icon: Icon(
                                isGreyscale
                                    ? Icons.auto_stories_rounded
                                    : Icons.auto_stories_outlined,
                                size: 21,
                                color: isGreyscale
                                    ? primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              tooltip: 'Toggle Reading Mode (Greyscale)',
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(accessibilityProvider.notifier)
                                    .toggleGreyscaleMode();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isGreyscale
                                          ? 'Reading Mode Off'
                                          : 'Reading Mode On (Eye-friendly Greyscale)',
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        _StoryMenuButton(story: story, coral: coral),
                      ],
                      bottom: PreferredSize(
                        preferredSize: const Size.fromHeight(2.5),
                        child: ValueListenableBuilder<double>(
                          valueListenable: readingProgress,
                          builder: (context, progress, _) {
                            return LinearProgressIndicator(
                              value: progress,
                              minHeight: 2.5,
                              backgroundColor: hairline,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                primary,
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (story.isHidden)
                            GestureDetector(
                              onTap: () async {
                                final url = Uri.parse(
                                  'mailto:support@healingmilestones.in?subject=Hidden%20Story%20Appeal',
                                );
                                if (await canLaunchUrl(url)) {
                                  await launchUrl(url);
                                }
                              },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 20,
                                ),
                                color: Colors.orange.withValues(alpha: 0.9),
                                child: const Text(
                                  'Hidden by admin · Visible only to you. Tap to email support@healingmilestones.in.',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),

                          // ─── 1. Editorial Header ───
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (story.isVerified) ...[
                                  const VerifiedStoryBadge(),
                                  const SizedBox(height: 12),
                                ],
                                Text(
                                  story.heading.isNotEmpty
                                      ? story.heading
                                      : 'A Healing Journey',
                                  style: theme.textTheme.headlineLarge
                                      ?.copyWith(
                                        fontSize: 27,
                                        height: 1.24,
                                        letterSpacing: -0.3,
                                        fontWeight: FontWeight.w700,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                ),
                                const SizedBox(height: 18),

                                // Author Row + Inline Follow Pill
                                _StoryAuthorRow(
                                  story: story,
                                  userAsync: userAsync,
                                  formattedDate: _formatDate(story.publishedAt),
                                ),
                              ],
                            ),
                          ),

                          // ─── 2. Cover Image Hero (right below header!) ───
                          if (coverAttachment != null) ...[
                            const SizedBox(height: 20),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  Navigator.of(context).push(
                                    PageRouteBuilder<void>(
                                      pageBuilder: (_, __, ___) =>
                                          FullScreenMediaViewer(
                                            media: coverAttachment,
                                          ),
                                      transitionsBuilder:
                                          (_, anim, __, child) =>
                                              FadeTransition(
                                                opacity: anim,
                                                child: child,
                                              ),
                                    ),
                                  );
                                },
                                child: Hero(
                                  tag: 'media-${coverAttachment.mediaId}',
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(20),
                                    child: CachedNetworkImage(
                                      imageUrl: coverAttachment.url,
                                      memCacheWidth: 1000,
                                      width: double.infinity,
                                      height: 230,
                                      fit: BoxFit.cover,
                                      placeholder: (_, __) =>
                                          Shimmer.fromColors(
                                            baseColor: primary.withValues(
                                              alpha: 0.08,
                                            ),
                                            highlightColor: primary.withValues(
                                              alpha: 0.18,
                                            ),
                                            child: Container(
                                              height: 230,
                                              color: Colors.white,
                                            ),
                                          ),
                                      errorWidget: (_, __, ___) => Container(
                                        height: 180,
                                        color: theme.colorScheme.surface,
                                        child: Center(
                                          child: Icon(
                                            Icons.image_not_supported_outlined,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            size: 36,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],

                          // ─── 3. Read Aloud Bar ───
                          if (story.description.trim().isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: Container(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: hairline),
                                ),
                                child: ExpandedTTSBar(story: story),
                              ),
                            ),
                          ],

                          // ─── 4. Story Editorial Content (Lora serif untouched — tap to enter Focus Mode!) ───
                          GestureDetector(
                            key: storyBodyKey,
                            behavior: HitTestBehavior.opaque,
                            onTap: story.description.trim().isNotEmpty
                                ? () => _openFocusMode(
                                    context,
                                    mainScrollController,
                                    story.description,
                                    initialDy: currentBodyDy(),
                                  )
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
                              child: PostDisplayWidget(
                                content: story.description,
                              ),
                            ),
                          ),

                          // ─── 5. Hashtags & Tagged People ───
                          if (story.hashtagsList.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              child: _ExpandableTagsList(
                                tags: story.hashtagsList,
                              ),
                            ),
                          ],
                          if (story.taggedUsers.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              child: _TaggedPeopleList(
                                taggedUsers: story.taggedUsers,
                              ),
                            ),
                          ],

                          // ─── 6. Additional Media Gallery (if any beyond cover) ───
                          if (extraMedia.isNotEmpty) ...[
                            const SizedBox(height: 28),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'More Photos',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 17,
                                        ),
                                  ),
                                  const SizedBox(height: 14),
                                  MilestoneMediaGallery(media: extraMedia),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 44),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StoryAuthorRow extends ConsumerStatefulWidget {
  final StoryModel story;
  final AsyncValue<UserModel?> userAsync;
  final String formattedDate;

  const _StoryAuthorRow({
    required this.story,
    required this.userAsync,
    required this.formattedDate,
  });

  @override
  ConsumerState<_StoryAuthorRow> createState() => _StoryAuthorRowState();
}

class _StoryAuthorRowState extends ConsumerState<_StoryAuthorRow> {
  bool _isFollowLoading = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    final story = widget.story;
    final userAsync = widget.userAsync;
    final currentUser = ref.watch(currentUserProvider);
    final bool canFollow =
        story.displayAuthorName &&
        story.authorId.isNotEmpty &&
        currentUser?.userId != story.authorId;
    final bool isFollowing = canFollow
        ? (ref.watch(isFollowingProvider(story.authorId)).value ?? false)
        : false;

    final int readMins = story.readingTime > 0 ? story.readingTime : 1;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: story.displayAuthorName && story.authorId.isNotEmpty
                ? () {
                    HapticFeedback.selectionClick();
                    if (currentUser?.userId == story.authorId) {
                      context.push(AppRoutes.profile);
                    } else {
                      context.push(AppRoutes.publicProfile(story.authorId));
                    }
                  }
                : null,
            child: Row(
              children: [
                AppAvatar(
                  imageUrl: userAsync.value?.profilePicture,
                  radius: 21,
                  role: userAsync.value?.role ?? story.authorRole,
                  isAnonymous: !story.displayAuthorName,
                  showRing: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: userAsync.when(
                              data: (user) {
                                String authorText = 'Author';
                                if (!story.displayAuthorName) {
                                  authorText = 'Anonymous';
                                } else if (user?.displayName.isNotEmpty ??
                                    false) {
                                  authorText = user!.displayName;
                                } else if (user?.username?.isNotEmpty ??
                                    false) {
                                  authorText = '@${user!.username}';
                                }
                                return Text(
                                  authorText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                );
                              },
                              loading: () => Text(
                                !story.displayAuthorName
                                    ? 'Anonymous'
                                    : 'Loading...',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              error: (_, __) => Text(
                                !story.displayAuthorName
                                    ? 'Anonymous'
                                    : 'Author',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          UserBadge(
                            role: userAsync.value?.role ?? story.authorRole,
                            isVerified:
                                story.displayAuthorName &&
                                ((userAsync.value?.isVerified ?? false) ||
                                    story.isAuthorVerified),
                            iconSize: 15,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.formattedDate} · $readMins min read',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (canFollow) ...[
          const SizedBox(width: 10),
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(100),
            child: Ink(
              decoration: BoxDecoration(
                gradient: !isFollowing
                    ? AppTheme.primaryGradient(context)
                    : null,
                color: isFollowing ? theme.colorScheme.surface : null,
                borderRadius: BorderRadius.circular(100),
                border: isFollowing ? Border.all(color: hairline) : null,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(100),
                onTap: _isFollowLoading
                    ? null
                    : () async {
                        if (currentUser == null) {
                          context.push(AppRoutes.login);
                          return;
                        }
                        HapticFeedback.selectionClick();
                        setState(() => _isFollowLoading = true);
                        try {
                          await ref
                              .read(authProvider.notifier)
                              .toggleFollow(story.authorId);
                          ref.invalidate(isFollowingProvider(story.authorId));
                          final _ = await ref.refresh(
                            userStreamProvider(currentUser.userId).future,
                          );
                          ref.invalidate(userByIdProvider(story.authorId));
                        } finally {
                          if (mounted) {
                            setState(() => _isFollowLoading = false);
                          }
                        }
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: _isFollowLoading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: AppLoader.small(),
                        )
                      : Text(
                          isFollowing ? 'Following' : 'Follow',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: isFollowing
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.onPrimary,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _StoryMenuButton extends ConsumerWidget {
  final StoryModel story;
  final Color coral;

  const _StoryMenuButton({required this.story, required this.coral});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final currentUser = ref.watch(currentUserProvider);
    if (currentUser == null) return const SizedBox.shrink();

    final isAuthor = currentUser.userId == story.authorId;

    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (value) async {
        if (value == 'edit') {
          ref
              .read(postCreationControllerProvider.notifier)
              .initializeWithStory(story);
          context.push(AppRoutes.createPostManual);
        } else if (value == 'delete') {
          final confirm = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Delete Story'),
              content: const Text(
                'Are you sure you want to delete this story? This action cannot be undone.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('Delete', style: TextStyle(color: coral)),
                ),
              ],
            ),
          );

          if (confirm == true) {
            try {
              if (story.mainImage.isNotEmpty) {
                await ref
                    .read(storageRepositoryProvider)
                    .deleteImageFromUrl(story.mainImage);
              }
              for (final asset in story.imageAssets) {
                if (asset.isNotEmpty) {
                  await ref
                      .read(storageRepositoryProvider)
                      .deleteImageFromUrl(asset);
                }
              }

              await ref.read(storyRepositoryProvider).deleteStory(story.storyId);
              final updatedUser = currentUser.copyWith(
                ownStories: currentUser.ownStories
                    .where((id) => id != story.storyId)
                    .toList(),
              );
              await ref.read(authProvider.notifier).updateProfile(updatedUser);

              ref.invalidate(paginatedStoriesProvider);
              ref.invalidate(userStoriesProvider(currentUser.userId));

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Story deleted successfully')),
                );
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(AppRoutes.home);
                }
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed to delete: $e')),
                );
              }
            }
          }
        } else if (value == 'request_verification') {
          try {
            final updatedStory = story.copyWith(verificationStatus: 'pending');
            await ref.read(storyRepositoryProvider).updateStory(updatedStory);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Verification request submitted'),
                ),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Failed to request verification: $e')),
              );
            }
          }
        } else if (value == 'report') {
          context.push(AppRoutes.reportStory(story.storyId));
        } else if (value == 'block_author' && story.authorId.isNotEmpty) {
          final blocked = await confirmAndBlockUser(
            context,
            ref,
            targetUserId: story.authorId,
            displayName: 'this author',
          );
          if (blocked && context.mounted) {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.home);
            }
          }
        }
      },
      itemBuilder: (context) => [
        if (isAuthor) ...[
          const PopupMenuItem(
            value: 'edit',
            child: Row(
              children: [
                Icon(Icons.edit_outlined, size: 19),
                SizedBox(width: 10),
                Text('Edit Story'),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                Icon(Icons.delete_outline_rounded, size: 19, color: coral),
                const SizedBox(width: 10),
                Text('Delete Story', style: TextStyle(color: coral)),
              ],
            ),
          ),
          if (story.verificationStatus == 'none' ||
              story.verificationStatus == 'rejected')
            const PopupMenuItem(
              value: 'request_verification',
              child: Row(
                children: [
                  Icon(Icons.verified_outlined, size: 19),
                  SizedBox(width: 10),
                  Text('Request Verification'),
                ],
              ),
            ),
        ] else ...[
          PopupMenuItem(
            value: 'report',
            child: Row(
              children: [
                Icon(
                  Icons.flag_outlined,
                  size: 19,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                const Text('Report Content'),
              ],
            ),
          ),
          if (story.authorId.isNotEmpty)
            PopupMenuItem(
              value: 'block_author',
              child: Row(
                children: [
                  Icon(Icons.block_rounded, size: 19, color: coral),
                  const SizedBox(width: 10),
                  Text('Block Author', style: TextStyle(color: coral)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _ExpandableTagsList extends StatefulWidget {
  final List<String> tags;

  const _ExpandableTagsList({required this.tags});

  @override
  State<_ExpandableTagsList> createState() => _ExpandableTagsListState();
}

class _ExpandableTagsListState extends State<_ExpandableTagsList> {
  bool _isExpanded = false;
  static const int _initialVisibleCount = 4;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final showToggle = widget.tags.length > _initialVisibleCount;
    final visibleTags = _isExpanded
        ? widget.tags
        : widget.tags.take(_initialVisibleCount).toList();

    return Wrap(
      spacing: 7.0,
      runSpacing: 7.0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...visibleTags.map((tag) {
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                context.push('${AppRoutes.search}?q=$tag');
              },
              borderRadius: BorderRadius.circular(100),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  '#$tag',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: primary,
                  ),
                ),
              ),
            ),
          );
        }),
        if (showToggle)
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _isExpanded = !_isExpanded);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                _isExpanded
                    ? 'Show less'
                    : '+${widget.tags.length - _initialVisibleCount} more',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TaggedPeopleList extends ConsumerWidget {
  final List<UserModel> taggedUsers;

  const _TaggedPeopleList({required this.taggedUsers});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WITH',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: taggedUsers.map((user) {
            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  final currentUser = ref.read(currentUserProvider);
                  if (currentUser?.userId == user.userId) {
                    context.push(AppRoutes.profile);
                  } else {
                    context.push(AppRoutes.publicProfile(user.userId));
                  }
                },
                borderRadius: BorderRadius.circular(100),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(5, 5, 11, 5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppAvatar(
                        imageUrl: user.profilePicture,
                        radius: 11,
                        role: user.role,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        user.username?.isNotEmpty == true
                            ? '@${user.username}'
                            : user.displayName,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (user.isVerified) ...[
                        const SizedBox(width: 4),
                        UserBadge(
                          role: user.role,
                          isVerified: true,
                          iconSize: 12,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
