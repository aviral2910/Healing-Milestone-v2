import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/features/posts/data/story_providers.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:healing_milestones/shared/widgets/server_healing_loader.dart';
import 'package:healing_milestones/shared/widgets/story_card.dart';

import '../../../../main.dart';

class _SliverTagsDelegate extends SliverPersistentHeaderDelegate {
  final List<String> tags;
  final String selectedTag;
  final ValueChanged<String> onTagSelected;
  final Color hairline;
  final double height;

  _SliverTagsDelegate({
    required this.tags,
    required this.selectedTag,
    required this.onTagSelected,
    required this.hairline,
  }) : height = 52;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(bottom: BorderSide(color: hairline)),
      ),
      alignment: Alignment.center,
      child: SizedBox(
        height: 34,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          itemCount: tags.length,
          itemBuilder: (context, index) {
            final tag = tags[index];
            final isSelected = tag == selectedTag;
            final isAll = tag == 'All';
            return Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onTagSelected(tag);
                  },
                  borderRadius: BorderRadius.circular(100),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: isSelected
                            ? primary.withValues(alpha: 0.55)
                            : hairline,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        isAll ? 'All' : '#$tag',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontSize: 12.5,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: isSelected
                              ? primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_SliverTagsDelegate oldDelegate) {
    return oldDelegate.tags != tags ||
        oldDelegate.selectedTag != selectedTag ||
        oldDelegate.hairline != hairline;
  }
}

class PostScreen extends HookConsumerWidget {
  final ScrollController? scrollController;
  final bool isActiveTab;
  final VoidCallback? onSearchTapped;
  final VoidCallback? onExploreForYou;

  const PostScreen({
    super.key,
    this.scrollController,
    this.isActiveTab = true,
    this.onSearchTapped,
    this.onExploreForYou,
  });

  String _truncateContent(String text, int length) {
    if (text.length <= length) return text;
    int end = text.lastIndexOf(' ', length);
    if (end == -1) end = length;
    return '${text.substring(0, end)}...';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useAutomaticKeepAlive();
    final storiesAsync = ref.watch(paginatedStoriesProvider);
    final isPaginating = ref
        .watch(paginatedStoriesProvider.notifier)
        .isLoadingMore;
    final hasMore = ref.watch(paginatedStoriesProvider.notifier).hasMore;

    final targetController =
        scrollController ?? PrimaryScrollController.maybeOf(context);

    useEffect(() {
      if (targetController == null) return null;

      void listener() {
        if (!targetController.hasClients) return;
        for (final position in targetController.positions) {
          if (position.pixels >= position.maxScrollExtent - 500) {
            if (!isPaginating && hasMore) {
              ref.read(paginatedStoriesProvider.notifier).fetchNextPage();
            }
            break;
          }
        }
      }

      targetController.addListener(listener);
      return () => targetController.removeListener(listener);
    }, [targetController, isPaginating, hasMore, ref]);

    final selectedTag = ref.watch(selectedTagProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: primary,
        backgroundColor: theme.colorScheme.surface,
        onRefresh: () async {
          await ref.read(paginatedStoriesProvider.notifier).refresh();
          // ignore: unused_result
          ref.refresh(recommendedStoriesProvider);
        },
        child: CustomScrollView(
          key: const PageStorageKey<String>('timeline_scroll_key'),
          controller: scrollController,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            storiesAsync.when(
              loading: () => const ServerHealingLoader(isSliver: true),
              error: (err, stack) => SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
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
                        const SizedBox(height: 18),
                        TextButton(
                          onPressed: () {
                            ref
                                .read(paginatedStoriesProvider.notifier)
                                .refresh();
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: primary,
                            backgroundColor: primary.withValues(
                              alpha: isDark ? 0.14 : 0.10,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 9,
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
              data: (allStories) {
                final topTags = useMemoized(() {
                  final tagFrequency = <String, int>{};
                  for (final story in allStories) {
                    for (final tag in story.hashtagsList) {
                      tagFrequency[tag] = (tagFrequency[tag] ?? 0) + 1;
                    }
                  }

                  final sortedTags = tagFrequency.keys.toList()
                    ..sort(
                      (a, b) => tagFrequency[b]!.compareTo(tagFrequency[a]!),
                    );

                  return ['All', ...sortedTags.take(9)];
                }, [allStories]);

                final filteredStories = selectedTag == 'All'
                    ? allStories
                    : allStories
                          .where((s) => s.hashtagsList.contains(selectedTag))
                          .toList();

                if (allStories.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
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
                                  Icons.auto_stories_outlined,
                                  size: 24,
                                  color: primary,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No stories from people you follow',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Follow community members in For You to read their latest healing stories here.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  height: 1.45,
                                  fontSize: 13,
                                ),
                              ),
                              if (onExploreForYou != null) ...[
                                const SizedBox(height: 20),
                                Material(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(100),
                                  child: Ink(
                                    decoration: BoxDecoration(
                                      gradient: AppTheme.primaryGradient(
                                        context,
                                      ),
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    child: InkWell(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        onExploreForYou!();
                                      },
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
                    ),
                  );
                }

                return SliverMainAxisGroup(
                  slivers: [
                    if (topTags.length > 1)
                      SliverPersistentHeader(
                        pinned: false,
                        delegate: _SliverTagsDelegate(
                          tags: topTags,
                          selectedTag: selectedTag,
                          hairline: hairline,
                          onTagSelected: (tag) =>
                              ref.read(selectedTagProvider.notifier).state =
                                  tag,
                        ),
                      ),
                    if (filteredStories.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Center(
                            child: Text(
                              'No stories found for #$selectedTag',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final story = filteredStories[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 18.0),
                              child: StoryCard(
                                story: story,
                                content: _truncateContent(
                                  story.description,
                                  180,
                                ),
                                onTap: () {
                                  context.push(
                                    AppRoutes.storyDetail(story.storyId),
                                  );
                                },
                              ),
                            );
                          }, childCount: filteredStories.length),
                        ),
                      ),
                    if (isPaginating)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 28.0),
                          child: Center(child: AppLoader.small()),
                        ),
                      ),
                    if (!hasMore && allStories.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24.0),
                          child: Center(
                            child: Text(
                              "You're all caught up",
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.65),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 88)),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
