import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/chat/presentation/providers/chat_providers.dart';
import 'package:healing_milestones/features/chat/presentation/screens/chat_room_screen.dart';
import 'package:healing_milestones/features/posts/data/story_providers.dart';
import 'package:healing_milestones/shared/utils/share_utils.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:healing_milestones/shared/widgets/moderation_actions.dart';

import '../../../../core/models/story_model.dart';
import '../../../../core/presentation/widgets/user_badge.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../features/journey/data/providers/journey_providers.dart';
import '../../../../features/journey/presentation/widgets/public_journey_carousel.dart';
import '../../../../shared/widgets/story_card.dart';

class PublicProfileScreen extends ConsumerStatefulWidget {
  final String userId;

  const PublicProfileScreen({super.key, required this.userId});

  @override
  ConsumerState<PublicProfileScreen> createState() =>
      _PublicProfileScreenState();
}

class _PublicProfileScreenState extends ConsumerState<PublicProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isFollowLoading = false;
  bool _isStartingChat = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _formatCount(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}K';
    return count.toString();
  }

  Future<void> _refresh() async {
    ref.invalidate(userByIdProvider(widget.userId));
    ref.invalidate(userStoriesProvider(widget.userId));
    ref.invalidate(userTaggedStoriesProvider(widget.userId));
    ref.invalidate(userJourneysProvider(widget.userId));
    ref.invalidate(isFollowingProvider(widget.userId));
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final userAsync = ref.watch(userByIdProvider(widget.userId));
    final currentUser = ref.watch(currentUserProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: userAsync.when(
          loading: () => const Center(child: AppLoader.small()),
          error: (err, stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Failed to load user profile.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _refresh,
                  child: Text(
                    'Try Again',
                    style: TextStyle(
                      color: primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          data: (user) {
            if (user == null) {
              return const Center(child: Text('User not found.'));
            }

            final bool isSelf =
                currentUser != null && currentUser.userId == user.userId;
            final liveStoriesCount =
                ref.watch(userStoriesProvider(user.userId)).value?.length ??
                user.ownStories.length;

            return SafeArea(
              top: true,
              bottom: false,
              child: NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  return [
                    SliverAppBar(
                      floating: true,
                      snap: true,
                      backgroundColor: theme.scaffoldBackgroundColor,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      leading: IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 20,
                        ),
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go(AppRoutes.home);
                          }
                        },
                      ),
                      actions: [
                        IconButton(
                          tooltip: 'Share Profile',
                          icon: const Icon(Icons.share_outlined, size: 21),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            showProfileShareOptions(
                              context,
                              user.userId,
                              displayName: user.displayName,
                            );
                          },
                        ),
                        if (currentUser != null && !isSelf)
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert_rounded),
                            color: theme.colorScheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            onSelected: (value) async {
                              if (value == 'report_user') {
                                await showReportContentSheet(
                                  context,
                                  ref,
                                  targetType: 'user',
                                  targetId: user.userId,
                                  targetLabel: 'User',
                                );
                              } else if (value == 'block_user') {
                                final blocked = await confirmAndBlockUser(
                                  context,
                                  ref,
                                  targetUserId: user.userId,
                                  displayName: user.displayName,
                                );
                                if (blocked && context.mounted) {
                                  Navigator.of(context).maybePop();
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'report_user',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.flag_outlined,
                                      size: 19,
                                      color: primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Report User',
                                      style: TextStyle(
                                        color: theme.colorScheme.onSurface,
                                      ),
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
                                      color: coral,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Block User',
                                      style: TextStyle(color: coral),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const SizedBox(height: 6),
                            Hero(
                              tag: 'profile-avatar-${user.userId}',
                              child: AppAvatar(
                                imageUrl: user.profilePicture,
                                radius: 44,
                                role: user.role,
                                showRing: true,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    user.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 21,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                UserBadge(
                                  role: user.role,
                                  isVerified: user.isVerified,
                                  iconSize: 19,
                                ),
                              ],
                            ),
                            if (user.username != null &&
                                user.username!.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                '@${user.username}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: primary,
                                ),
                              ),
                            ],
                            if (user.specialty != null &&
                                user.specialty!.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: primary.withValues(
                                    alpha: isDark ? 0.13 : 0.09,
                                  ),
                                  borderRadius: BorderRadius.circular(100),
                                  border: Border.all(
                                    color: primary.withValues(alpha: 0.28),
                                  ),
                                ),
                                child: Text(
                                  user.specialty!.trim(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                            if (user.bio != null &&
                                user.bio!.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  user.bio!.trim(),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontSize: 14,
                                    height: 1.45,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),

                            // Sleek Hairline Stats Strip
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: hairline),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _StatColumn(
                                      label: 'Stories',
                                      count: _formatCount(liveStoriesCount),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        _tabController.animateTo(0);
                                      },
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 28,
                                    color: hairline,
                                  ),
                                  Expanded(
                                    child: _StatColumn(
                                      label: 'Followers',
                                      count: _formatCount(user.followersCount),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        context.push(
                                          AppRoutes.userList,
                                          extra: {
                                            'title': 'Followers',
                                            'targetUserId': user.userId,
                                            'listType': 'followers',
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 28,
                                    color: hairline,
                                  ),
                                  Expanded(
                                    child: _StatColumn(
                                      label: 'Following',
                                      count: _formatCount(user.followingCount),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        context.push(
                                          AppRoutes.userList,
                                          extra: {
                                            'title': 'Following',
                                            'targetUserId': user.userId,
                                            'listType': 'following',
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Action Row: Edit Profile if self; Follow + Message otherwise
                            if (isSelf)
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () =>
                                      context.push(AppRoutes.editProfile),
                                  borderRadius: BorderRadius.circular(100),
                                  child: Container(
                                    height: 46,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.surface,
                                      borderRadius: BorderRadius.circular(100),
                                      border: Border.all(color: hairline),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.edit_outlined,
                                          size: 17,
                                          color: primary,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Edit Profile',
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            else
                              Consumer(
                                builder: (context, ref, child) {
                                  final me = ref.watch(currentUserProvider);
                                  final isFollowing =
                                      ref
                                          .watch(
                                            isFollowingProvider(user.userId),
                                          )
                                          .value ??
                                      false;

                                  return Row(
                                    children: [
                                      Expanded(
                                        child: Material(
                                          color: Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(100),
                                          child: Ink(
                                            height: 46,
                                            decoration: BoxDecoration(
                                              gradient: !isFollowing
                                                  ? AppTheme.primaryGradient(
                                                      context,
                                                    )
                                                  : null,
                                              color: isFollowing
                                                  ? theme.colorScheme.surface
                                                  : null,
                                              borderRadius:
                                                  BorderRadius.circular(100),
                                              border: isFollowing
                                                  ? Border.all(color: hairline)
                                                  : null,
                                            ),
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(100),
                                              onTap: _isFollowLoading
                                                  ? null
                                                  : () async {
                                                      if (me == null) {
                                                        context.push(
                                                          AppRoutes.login,
                                                        );
                                                        return;
                                                      }
                                                      HapticFeedback.selectionClick();
                                                      setState(
                                                        () => _isFollowLoading =
                                                            true,
                                                      );
                                                      try {
                                                        await ref
                                                            .read(
                                                              authProvider
                                                                  .notifier,
                                                            )
                                                            .toggleFollow(
                                                              user.userId,
                                                            );
                                                        ref.invalidate(
                                                          isFollowingProvider(
                                                            user.userId,
                                                          ),
                                                        );
                                                        final _ = await ref
                                                            .refresh(
                                                              userStreamProvider(
                                                                me.userId,
                                                              ).future,
                                                            );
                                                        ref.invalidate(
                                                          userByIdProvider(
                                                            user.userId,
                                                          ),
                                                        );
                                                      } finally {
                                                        if (mounted) {
                                                          setState(
                                                            () =>
                                                                _isFollowLoading =
                                                                    false,
                                                          );
                                                        }
                                                      }
                                                    },
                                              child: Center(
                                                child: _isFollowLoading
                                                    ? const SizedBox(
                                                        width: 18,
                                                        height: 18,
                                                        child:
                                                            AppLoader.small(),
                                                      )
                                                    : Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          if (isFollowing) ...[
                                                            Icon(
                                                              Icons
                                                                  .check_rounded,
                                                              size: 16,
                                                              color: primary,
                                                            ),
                                                            const SizedBox(
                                                              width: 5,
                                                            ),
                                                          ],
                                                          Text(
                                                            isFollowing
                                                                ? 'Following'
                                                                : 'Follow',
                                                            style: theme
                                                                .textTheme
                                                                .labelLarge
                                                                ?.copyWith(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  fontSize:
                                                                      14.5,
                                                                  color: isFollowing
                                                                      ? theme
                                                                            .colorScheme
                                                                            .onSurface
                                                                      : theme
                                                                            .colorScheme
                                                                            .onPrimary,
                                                                ),
                                                          ),
                                                        ],
                                                      ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(100),
                                          onTap: _isStartingChat
                                              ? null
                                              : () async {
                                                  if (me == null) {
                                                    context.push(
                                                      AppRoutes.login,
                                                    );
                                                    return;
                                                  }
                                                  HapticFeedback.selectionClick();
                                                  setState(
                                                    () =>
                                                        _isStartingChat = true,
                                                  );
                                                  try {
                                                    final isMutual =
                                                        me.followingList
                                                            .contains(
                                                              user.userId,
                                                            ) &&
                                                        me.followersList
                                                            .contains(
                                                              user.userId,
                                                            );
                                                    await ref
                                                        .read(
                                                          chatRepositoryProvider,
                                                        )
                                                        .requestChat(
                                                          user.userId,
                                                          isMutual: isMutual,
                                                        );

                                                    if (context.mounted) {
                                                      final uids = [
                                                        me.userId,
                                                        user.userId,
                                                      ]..sort();
                                                      final roomId =
                                                          'chat_${uids[0]}_${uids[1]}';
                                                      Navigator.of(context).push(
                                                        MaterialPageRoute(
                                                          builder: (_) =>
                                                              ChatRoomScreen(
                                                                roomId: roomId,
                                                                roomType:
                                                                    'peer',
                                                              ),
                                                        ),
                                                      );
                                                    }
                                                  } catch (e) {
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      ).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            'Could not start chat: $e',
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  } finally {
                                                    if (mounted) {
                                                      setState(
                                                        () => _isStartingChat =
                                                            false,
                                                      );
                                                    }
                                                  }
                                                },
                                          child: Container(
                                            height: 46,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 18,
                                            ),
                                            decoration: BoxDecoration(
                                              color: theme.colorScheme.surface,
                                              borderRadius:
                                                  BorderRadius.circular(100),
                                              border: Border.all(
                                                color: hairline,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (_isStartingChat)
                                                  const SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child: AppLoader.small(),
                                                  )
                                                else
                                                  Icon(
                                                    Icons
                                                        .chat_bubble_outline_rounded,
                                                    size: 17,
                                                    color: primary,
                                                  ),
                                                const SizedBox(width: 7),
                                                Text(
                                                  'Message',
                                                  style: theme
                                                      .textTheme
                                                      .labelLarge
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 13.5,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: PublicJourneyCarousel(
                          userId: user.userId,
                          userName: user.displayName,
                        ),
                      ),
                    ),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _SliverAppBarDelegate(
                        hairline: hairline,
                        tabBar: TabBar(
                          controller: _tabController,
                          indicatorColor: primary,
                          indicatorWeight: 2.5,
                          indicatorSize: TabBarIndicatorSize.label,
                          labelColor: primary,
                          unselectedLabelColor:
                              theme.colorScheme.onSurfaceVariant,
                          dividerColor: Colors.transparent,
                          labelStyle: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          unselectedLabelStyle: theme.textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                          tabs: const [
                            Tab(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_awesome_mosaic_rounded,
                                    size: 17,
                                  ),
                                  SizedBox(width: 6),
                                  Text('Stories'),
                                ],
                              ),
                            ),
                            Tab(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.person_pin_outlined, size: 17),
                                  SizedBox(width: 6),
                                  Text('Tagged'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ];
                },
                body: TabBarView(
                  controller: _tabController,
                  children: [
                    // Stories Tab
                    Consumer(
                      builder: (context, ref, child) {
                        final userStoriesAsync = ref.watch(
                          userStoriesProvider(widget.userId),
                        );
                        return userStoriesAsync.when(
                          loading: () => const Center(child: AppLoader.small()),
                          error: (err, stack) => Center(
                            child: Text(
                              'Could not load stories right now.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          data: (stories) => _StoryList(
                            stories: stories,
                            onRefresh: _refresh,
                            emptyIcon: Icons.auto_stories_outlined,
                            emptyTitle: 'No stories shared yet',
                            emptySubtitle:
                                'When ${user.displayName} publishes a story, it will show up here.',
                          ),
                        );
                      },
                    ),
                    // Tagged Tab
                    Consumer(
                      builder: (context, ref, child) {
                        final taggedStoriesAsync = ref.watch(
                          userTaggedStoriesProvider(widget.userId),
                        );
                        return taggedStoriesAsync.when(
                          loading: () => const Center(child: AppLoader.small()),
                          error: (err, stack) => Center(
                            child: Text(
                              'Could not load tagged stories.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          data: (stories) => _StoryList(
                            stories: stories,
                            onRefresh: _refresh,
                            emptyIcon: Icons.person_pin_outlined,
                            emptyTitle: 'No tagged stories yet',
                            emptySubtitle:
                                'Stories mentioning ${user.displayName} will appear here.',
                          ),
                        );
                      },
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

class _StoryList extends StatelessWidget {
  final List<StoryModel> stories;
  final Future<void> Function() onRefresh;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptySubtitle;

  const _StoryList({
    required this.stories,
    required this.onRefresh,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptySubtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    if (stories.isEmpty) {
      return RefreshIndicator(
        color: primary,
        backgroundColor: theme.colorScheme.surface,
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(24, 36, 24, 96),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: hairline),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(emptyIcon, size: 22, color: primary),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    emptyTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    emptySubtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: primary,
      backgroundColor: theme.colorScheme.surface,
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: stories.length,
        itemBuilder: (context, index) {
          final story = stories[index];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 20.0),
                child: StoryCard(
                  story: story,
                  onTap: () =>
                      context.push(AppRoutes.storyDetail(story.storyId)),
                  content: story.shortDescription,
                ),
              ),
              if (index < stories.length - 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20.0),
                  child: Divider(color: hairline, thickness: 1),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  final String label;
  final String count;
  final VoidCallback? onTap;

  const _StatColumn({required this.label, required this.count, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            count,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final Color hairline;

  _SliverAppBarDelegate({required this.tabBar, required this.hairline});

  @override
  double get minExtent => tabBar.preferredSize.height + 1;

  @override
  double get maxExtent => tabBar.preferredSize.height + 1;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(bottom: BorderSide(color: hairline)),
      ),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _SliverAppBarDelegate oldDelegate) {
    return oldDelegate.hairline != hairline || oldDelegate.tabBar != tabBar;
  }
}
