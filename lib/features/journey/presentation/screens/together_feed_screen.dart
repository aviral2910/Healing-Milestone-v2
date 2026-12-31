import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import 'package:healing_milestones/core/models/offset_paginated_state.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

import '../../../../core/widgets/shared_headers.dart';
import '../../../../shared/widgets/guest_auth_wall.dart';
import '../../../../shared/widgets/server_healing_loader.dart';
import '../../../auth/data/auth_provider.dart';
import '../../data/models/journey_models.dart';
import '../../data/providers/journey_providers.dart';
import '../widgets/together_feed_card.dart';
import '../widgets/walking_with_carousel.dart';

class TogetherFeedScreen extends ConsumerStatefulWidget {
  const TogetherFeedScreen({super.key});

  @override
  ConsumerState<TogetherFeedScreen> createState() => _TogetherFeedScreenState();
}

class _TogetherFeedScreenState extends ConsumerState<TogetherFeedScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final isAuthenticated = ref.watch(
      authProvider.select((s) => s.value?.status == AuthStatus.authenticated),
    );
    final hasAuthError = ref.watch(
      authProvider.select((s) => s.hasError),
    );

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              CommonSliverAppBar(
                onSearchTapped: () => context.push(AppRoutes.search),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverAppBarDelegate(
                  hairline: hairline,
                  tabBar: TabBar(
                    controller: _tabController,
                    labelColor: primary,
                    unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                    indicatorColor: primary,
                    indicatorWeight: 2.5,
                    indicatorSize: TabBarIndicatorSize.label,
                    labelStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                    unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                    dividerColor: Colors.transparent,
                    tabs: const [
                      Tab(text: 'For You'),
                      Tab(text: 'Following'),
                    ],
                  ),
                ),
              ),
            ];
          },
          body: TabBarView(
            controller: _tabController,
            children: [
              _TogetherFeedTab(
                milestoneProvider: recommendedMilestonesProvider,
                journeyProvider: recommendedJourneysProvider,
                carouselTitle: 'Recommended Journeys',
                isFollowingTab: false,
              ),
              hasAuthError
                  ? const ServerHealingLoader()
                  : isAuthenticated
                  ? _TogetherFeedTab(
                      milestoneProvider: followingMilestonesProvider,
                      journeyProvider: followingJourneysProvider,
                      carouselTitle: 'Following Journeys',
                      isFollowingTab: true,
                      onExploreForYou: () {
                        HapticFeedback.selectionClick();
                        _tabController.animateTo(0);
                      },
                    )
                  : const GuestAuthWallWidget(
                      title: 'Follow Healing Journeys',
                      subtitle:
                          'Create an account to follow community members and stay updated on their milestones.',
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TogetherFeedTab extends ConsumerWidget {
  final dynamic milestoneProvider;
  final dynamic journeyProvider;
  final String carouselTitle;
  final bool isFollowingTab;
  final VoidCallback? onExploreForYou;

  const _TogetherFeedTab({
    required this.milestoneProvider,
    required this.journeyProvider,
    required this.carouselTitle,
    required this.isFollowingTab,
    this.onExploreForYou,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );
    final AsyncValue<OffsetPaginatedState<JourneyMilestoneModel>> feedAsync =
        ref.watch(milestoneProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(journeyProvider);
        final _ = await ref.refresh(milestoneProvider.future);
      },
      color: primary,
      backgroundColor: theme.colorScheme.surface,
      child: NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification scrollInfo) {
          if (scrollInfo.metrics.pixels >=
              scrollInfo.metrics.maxScrollExtent - 240) {
            ref.read(milestoneProvider.notifier).fetchNextPage();
          }
          return false;
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: WalkingWithCarousel(
                  provider: journeyProvider,
                  title: carouselTitle,
                ),
              ),
            ),
            feedAsync.when(
              data: (state) {
                final feed = state.items;
                if (feed.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 28, 20, 96),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 28,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: hairline),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: primary.withValues(
                                  alpha: isDark ? 0.14 : 0.10,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isFollowingTab
                                    ? Icons.people_outline_rounded
                                    : Icons.timeline_rounded,
                                size: 24,
                                color: primary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              isFollowingTab
                                  ? 'No updates from followed journeys'
                                  : 'No community milestones yet',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isFollowingTab
                                  ? 'Follow healing journeys and people from For You to walk alongside their updates here.'
                                  : 'Check back soon or share a public check-in from My Path.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.45,
                                fontSize: 13,
                              ),
                            ),
                            if (isFollowingTab && onExploreForYou != null) ...[
                              const SizedBox(height: 20),
                              Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(100),
                                child: Ink(
                                  decoration: BoxDecoration(
                                    gradient: AppTheme.primaryGradient(context),
                                    borderRadius: BorderRadius.circular(100),
                                  ),
                                  child: InkWell(
                                    onTap: onExploreForYou,
                                    borderRadius: BorderRadius.circular(100),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 22,
                                        vertical: 11,
                                      ),
                                      child: Text(
                                        'Explore For You',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color:
                                                  theme.colorScheme.onPrimary,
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
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      if (index == feed.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28.0),
                          child: Center(child: AppLoader.small()),
                        );
                      }

                      final milestone = feed[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: TogetherFeedCard(
                          milestone: milestone,
                          index: index,
                        ),
                      );
                    }, childCount: feed.length + (state.isEnd ? 0 : 1)),
                  ),
                );
              },
              loading: () => SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                sliver: SliverToBoxAdapter(
                  child: _TogetherFeedShimmer(isDark: isDark),
                ),
              ),
              error: (e, st) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 36, 20, 96),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 26,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: hairline),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 32,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Could not load milestones',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Please check your connection and try again.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextButton(
                          onPressed: () {
                            ref.invalidate(journeyProvider);
                            ref.invalidate(milestoneProvider);
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            backgroundColor: primary.withValues(
                              alpha: isDark ? 0.14 : 0.10,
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
            ),
          ],
        ),
      ),
    );
  }
}

class _TogetherFeedShimmer extends StatelessWidget {
  final bool isDark;

  const _TogetherFeedShimmer({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.06);
    final highlightColor = isDark
        ? Colors.white.withValues(alpha: 0.13)
        : Colors.black.withValues(alpha: 0.11);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.08 : 0.06,
    );

    return Shimmer.fromColors(
      baseColor: baseColor,
      highlightColor: highlightColor,
      child: Column(
        children: List.generate(3, (i) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 12,
                            width: 120,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 10,
                            width: 72,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: 22,
                      width: 64,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  height: 12,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 12,
                  width: 230,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: 28,
                      width: 56,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      height: 28,
                      width: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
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
