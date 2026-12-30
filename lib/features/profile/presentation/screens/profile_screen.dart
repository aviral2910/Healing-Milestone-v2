import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/posts/data/story_providers.dart';
import 'package:healing_milestones/shared/utils/share_utils.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

import '../../../../core/models/story_model.dart';
import '../../../../core/presentation/widgets/user_badge.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../features/journey/data/providers/journey_providers.dart';
import '../../../../features/journey/presentation/widgets/public_journey_carousel.dart';
import '../../../../features/milestone/presentation/providers/post_creation_state.dart';
import '../../../../features/settings/presentation/screens/settings_screen.dart';
import '../../../../shared/widgets/story_card.dart';
import '../../../awareness/presentation/screens/vehicle_qr_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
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

  Future<void> _refreshProfile(String userId) async {
    ref.invalidate(userStoriesProvider(userId));
    ref.invalidate(userTaggedStoriesProvider(userId));
    ref.invalidate(bookmarkedStoriesProvider(userId));
    ref.invalidate(userJourneysProvider(userId));
    ref.invalidate(userStreamProvider(userId));
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  void _openCreateStory() {
    HapticFeedback.selectionClick();
    ref.read(postCreationControllerProvider.notifier).reset();
    context.push(AppRoutes.create);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final isAuthLoading = ref.watch(
      authProvider.select((state) => state.isLoading),
    );
    final isLoggedIn = ref.watch(
      currentUserProvider.select((user) => user != null),
    );
    final userId = ref.watch(
      currentUserProvider.select((user) => user?.userId),
    );

    if (isAuthLoading) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: const Center(child: AppLoader()),
      );
    }

    if (!isLoggedIn || userId == null) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(
            'Profile',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Icon(
                    Icons.person_outline_rounded,
                    size: 38,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Your Healing Profile',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Sign in to share your stories, bookmark inspiring journeys, and manage your healing milestones.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 32),
                Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(100),
                  child: Ink(
                    width: double.infinity,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: AppTheme.primaryGradient(context),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: InkWell(
                      onTap: () => context.push(AppRoutes.login),
                      borderRadius: BorderRadius.circular(100),
                      child: Center(
                        child: Text(
                          'Sign In or Create Account',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onPrimary,
                          ),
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

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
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
                centerTitle: false,
                titleSpacing: 20,
                title: Text(
                  'Profile',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Center(
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(100),
                        child: Ink(
                          decoration: BoxDecoration(
                            gradient: AppTheme.primaryGradient(context),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: InkWell(
                            onTap: _openCreateStory,
                            borderRadius: BorderRadius.circular(100),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Create',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme.colorScheme.onPrimary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.more_vert_rounded),
                    onPressed: () {
                      context.push(
                        AppRoutes.settings,
                        extra: MenuContext.profile,
                      );
                    },
                  ),
                  const SizedBox(width: 4),
                ],
              ),
              SliverToBoxAdapter(
                child: Consumer(
                  builder: (context, ref, child) {
                    final user = ref.watch(currentUserProvider);
                    if (user == null) return const SizedBox.shrink();
                    final liveStoriesCount =
                        ref.watch(userStoriesProvider(user.userId)).value?.length ??
                        user.ownStories.length;

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(height: 10),
                          AppAvatar(
                            imageUrl: user.profilePicture,
                            radius: 44,
                            role: user.role,
                            showRing: true,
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

                          // Admin shortcut (if healingmilestones admin)
                          if (user.username?.toLowerCase() ==
                              'healingmilestones') ...[
                            Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(100),
                              child: Ink(
                                width: double.infinity,
                                height: 44,
                                decoration: BoxDecoration(
                                  gradient: AppTheme.primaryGradient(context),
                                  borderRadius: BorderRadius.circular(100),
                                ),
                                child: InkWell(
                                  onTap: () =>
                                      context.push(AppRoutes.adminSubmissions),
                                  borderRadius: BorderRadius.circular(100),
                                  child: Center(
                                    child: Text(
                                      'Admin · Review Web Submissions',
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: theme.colorScheme.onPrimary,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],

                          // Clean Pill Action Row
                          Row(
                            children: [
                              Expanded(
                                child: _ProfileActionPill(
                                  icon: Icons.edit_outlined,
                                  label: 'Edit Profile',
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    context.push(AppRoutes.editProfile);
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              _ProfileActionPill(
                                icon: Icons.qr_code_2_rounded,
                                label: 'QR Tag',
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const VehicleQrScreen(),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 10),
                              _ProfileIconCircleButton(
                                icon: Icons.share_outlined,
                                tooltip: 'Share Profile',
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  showProfileShareOptions(
                                    context,
                                    user.userId,
                                    displayName: user.displayName,
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    );
                  },
                ),
              ),
              // Public Journeys Preview (auto-hides if none)
              SliverToBoxAdapter(
                child: Consumer(
                  builder: (context, ref, _) {
                    final user = ref.watch(currentUserProvider);
                    if (user == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PublicJourneyCarousel(
                        userId: user.userId,
                        userName: user.displayName,
                      ),
                    );
                  },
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
                    unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                    dividerColor: Colors.transparent,
                    labelStyle: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    unselectedLabelStyle: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    tabs: const [
                      Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.auto_awesome_mosaic_rounded, size: 17),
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
                      Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bookmark_border_rounded, size: 17),
                            SizedBox(width: 6),
                            Text('Saved'),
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
              // Own Stories
              Consumer(
                builder: (context, ref, child) {
                  final userStoriesAsync = ref.watch(
                    userStoriesProvider(userId),
                  );
                  return userStoriesAsync.when(
                    skipLoadingOnReload: true,
                    loading: () => const Center(child: AppLoader.small()),
                    error: (err, stack) => _ProfileErrorState(
                      message: 'Could not load stories right now.',
                      onRetry: () => _refreshProfile(userId),
                    ),
                    data: (stories) => _StoryList(
                      stories: stories,
                      onRefresh: () => _refreshProfile(userId),
                      emptyIcon: Icons.auto_stories_outlined,
                      emptyTitle: 'Share your first story',
                      emptySubtitle:
                          'Inspire the community with a milestone, reflection, or lesson from your healing path.',
                      emptyActionLabel: 'Create Story',
                      onEmptyAction: _openCreateStory,
                    ),
                  );
                },
              ),
              // Tagged Stories
              Consumer(
                builder: (context, ref, child) {
                  final taggedAsync = ref.watch(
                    userTaggedStoriesProvider(userId),
                  );
                  return taggedAsync.when(
                    skipLoadingOnReload: true,
                    loading: () => const Center(child: AppLoader.small()),
                    error: (err, stack) => _ProfileErrorState(
                      message: 'Could not load tagged stories.',
                      onRetry: () => _refreshProfile(userId),
                    ),
                    data: (stories) => _StoryList(
                      stories: stories,
                      onRefresh: () => _refreshProfile(userId),
                      emptyIcon: Icons.person_pin_outlined,
                      emptyTitle: 'No tagged stories yet',
                      emptySubtitle:
                          'Stories where others tag or mention you will appear here.',
                    ),
                  );
                },
              ),
              // Saved / Bookmarks
              Consumer(
                builder: (context, ref, child) {
                  final bookmarkedAsync = ref.watch(
                    bookmarkedStoriesProvider(userId),
                  );
                  return bookmarkedAsync.when(
                    skipLoadingOnReload: true,
                    loading: () => const Center(child: AppLoader.small()),
                    error: (err, stack) => _ProfileErrorState(
                      message: 'Could not load saved stories.',
                      onRetry: () => _refreshProfile(userId),
                    ),
                    data: (stories) => _StoryList(
                      stories: stories,
                      onRefresh: () => _refreshProfile(userId),
                      emptyIcon: Icons.bookmark_border_rounded,
                      emptyTitle: 'No saved stories yet',
                      emptySubtitle:
                          'Bookmark stories you want to come back to anytime.',
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ProfileActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: hairline),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: primary),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileIconCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ProfileIconCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(100),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              shape: BoxShape.circle,
              border: Border.all(color: hairline),
            ),
            child: Icon(
              icon,
              size: 19,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ProfileErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: onRetry,
              child: Text(
                'Try Again',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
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
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;

  const _StoryList({
    required this.stories,
    required this.onRefresh,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptySubtitle,
    this.emptyActionLabel,
    this.onEmptyAction,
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
                  if (emptyActionLabel != null && onEmptyAction != null) ...[
                    const SizedBox(height: 18),
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(100),
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: AppTheme.primaryGradient(context),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: InkWell(
                          onTap: onEmptyAction,
                          borderRadius: BorderRadius.circular(100),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 11,
                            ),
                            child: Text(
                              emptyActionLabel!,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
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
          parent: BouncingScrollPhysics(),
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
