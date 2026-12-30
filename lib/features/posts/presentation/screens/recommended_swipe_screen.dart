import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:healing_milestones/core/models/paginated_response.dart';
import 'package:healing_milestones/core/models/story_model.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/posts/data/story_providers.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:healing_milestones/shared/widgets/server_healing_loader.dart';
import 'package:healing_milestones/shared/widgets/swipe_story_card.dart';

import '../../../../main.dart';

class RecommendedSwipeScreen extends ConsumerStatefulWidget {
  final ScrollController? scrollController;
  final bool isActiveTab;
  final VoidCallback onSearchTapped;

  const RecommendedSwipeScreen({
    Key? key,
    this.scrollController,
    required this.isActiveTab,
    required this.onSearchTapped,
  }) : super(key: key);

  @override
  ConsumerState<RecommendedSwipeScreen> createState() =>
      _RecommendedSwipeScreenState();
}

class _RecommendedSwipeScreenState extends ConsumerState<RecommendedSwipeScreen>
    with AutomaticKeepAliveClientMixin {
  late PageController _pageController;
  final Set<String> _viewedStoryIds = {};
  int _currentPage = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 1.0);
    _pageController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!mounted) return;

    // Fetch next page if nearing the end (within 500 pixels)
    if (_pageController.position.pixels >=
        _pageController.position.maxScrollExtent - 500) {
      ref.read(recommendedStoriesProvider.notifier).fetchNextPage();
    }
  }

  @override
  void dispose() {
    _pageController.removeListener(_onScroll);
    _pageController.dispose();
    super.dispose();
  }

  String _truncateContent(String text, int maxLength) {
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength)}...';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final storiesAsync = ref.watch(recommendedStoriesProvider);
    final selectedTag = ref.watch(selectedTagProvider);
    final theme = Theme.of(context);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: theme.colorScheme.primary,
        backgroundColor: theme.colorScheme.surface,
        onRefresh: () async {
          final _ = await ref.refresh(recommendedStoriesProvider.future);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          controller: widget.scrollController,
          slivers: [
            if (storiesAsync.isLoading)
              const ServerHealingLoader(isSliver: true)
            else if (storiesAsync.hasError && !storiesAsync.hasValue)
              SliverFillRemaining(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 44,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Unable to load stories',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Check your connection and try again.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(100),
                          child: Ink(
                            decoration: BoxDecoration(
                              gradient: AppTheme.primaryGradient(context),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref.invalidate(recommendedStoriesProvider);
                              },
                              borderRadius: BorderRadius.circular(100),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                  vertical: 11,
                                ),
                                child: Text(
                                  'Try Again',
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
                    ),
                  ),
                ),
              )
            else if (storiesAsync.hasValue)
              ..._buildSuccessSlivers(
                context,
                ref,
                storiesAsync.value!,
                theme,
                selectedTag,
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSuccessSlivers(
    BuildContext context,
    WidgetRef ref,
    PaginatedResponse<StoryModel> paginatedResponse,
    ThemeData theme,
    String selectedTag,
  ) {
    // Filter stories based on selected tag
    final filteredStories = selectedTag == 'All'
        ? paginatedResponse.items
        : paginatedResponse.items
              .where((s) => s.hashtagsList.contains(selectedTag))
              .toList();

    return [
      if (filteredStories.isEmpty && !paginatedResponse.isEnd)
        const ServerHealingLoader(isSliver: true)
      else if (filteredStories.isEmpty && paginatedResponse.isEnd)
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildCaughtUpCard(theme),
        )
      else
        SliverFillRemaining(
          hasScrollBody: true,
          child: Builder(
            builder: (context) {
              final itemCount = paginatedResponse.isEnd
                  ? filteredStories.length + 1
                  : filteredStories.length;

              return PageView.builder(
                key: const PageStorageKey('recommended_swipe_page_view'),
                controller: _pageController,
                scrollDirection: Axis.vertical,
                physics: const PageScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                itemCount: itemCount,
                onPageChanged: (index) {
                  if (index < filteredStories.length) {
                    final storyId = filteredStories[index].storyId;
                    final userId = ref.read(authProvider).value?.authUser?.uid;
                    if (userId != null) {
                      ref
                          .read(storyRepositoryProvider)
                          .markStoryAsViewed(storyId, userId);
                    }
                  }
                },
                itemBuilder: (context, index) {
                  if (index == filteredStories.length) {
                    if (!paginatedResponse.isEnd) {
                      final hasError = ref.read(recommendedStoriesProvider).hasError;
                      if (hasError) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.error_outline, color: Color(0xFFA1A1A6)),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: () => ref.read(recommendedStoriesProvider.notifier).fetchNextPage(),
                                child: const Text('Tap to retry', style: TextStyle(color: Color(0xFFD4AF37))),
                              ),
                            ],
                          ),
                        );
                      }
                      return const Center(child: const AppLoader.small());
                    }
                    return _buildCaughtUpCard(theme);
                  }

                  final story = filteredStories[index];

                  return SwipeStoryCard(
                    story: story,
                    content: _truncateContent(story.description, 200),
                    showSwipeHint: index == 0 && filteredStories.length > 1,
                    onTap: () {
                      context.push(AppRoutes.storyDetail(story.storyId));
                    },
                  );
                },
              );
            },
          ),
        ),
    ];
  }

  Widget _buildCaughtUpCard(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                shape: BoxShape.circle,
                border: Border.all(color: primary.withValues(alpha: 0.25)),
              ),
              child: Icon(
                Icons.check_rounded,
                size: 36,
                color: primary,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              "You're all caught up",
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'Take a quiet moment for your own healing journey today.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(100),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient(context),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.invalidate(recommendedStoriesProvider);
                  },
                  borderRadius: BorderRadius.circular(100),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 11,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          size: 16,
                          color: theme.colorScheme.onPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Refresh Stories',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onPrimary,
                            fontWeight: FontWeight.w700,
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
