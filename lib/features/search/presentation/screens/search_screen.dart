import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:go_router/go_router.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../features/journey/data/providers/journey_providers.dart';
import '../../../../features/journey/presentation/widgets/public_journey_carousel.dart';
import '../../../../shared/widgets/story_card.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../posts/data/hashtag_repository.dart';
import '../../data/search_providers.dart';
import '../widgets/user_profile_card.dart';

class SearchScreen extends ConsumerStatefulWidget {
  final ScrollController? scrollController;
  final bool isActiveTab;
  final String? initialQuery;

  const SearchScreen({
    super.key,
    this.scrollController,
    this.isActiveTab = true,
    this.initialQuery,
  });

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late final TabController _tabController;
  Timer? _debounce;
  String? _selectedHashtag;
  bool _isFocused = false;

  List<String> _recentSearches = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _focusNode.addListener(_handleFocusChange);
    _loadRecentSearches();

    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchController.text = widget.initialQuery!;
      Future.microtask(() {
        if (!mounted) return;
        ref
            .read(globalSearchQueryProvider.notifier)
            .updateQuery(widget.initialQuery!);
      });
    } else {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(globalSearchQueryProvider.notifier).updateQuery('');
      });
    }
  }

  void _handleFocusChange() {
    if (mounted && _isFocused != _focusNode.hasFocus) {
      setState(() => _isFocused = _focusNode.hasFocus);
    }
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _recentSearches = prefs.getStringList('recent_searches') ?? [];
      });
    }
  }

  Future<void> _saveRecentSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    List<String> searches = prefs.getStringList('recent_searches') ?? [];
    searches.remove(trimmed);
    searches.insert(0, trimmed);
    if (searches.length > 8) searches = searches.sublist(0, 8);
    await prefs.setStringList('recent_searches', searches);
    if (mounted) {
      setState(() {
        _recentSearches = searches;
      });
    }
  }

  Future<void> _removeRecentSearch(String query) async {
    HapticFeedback.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    final searches = List<String>.from(_recentSearches)..remove(query);
    await prefs.setStringList('recent_searches', searches);
    if (mounted) {
      setState(() {
        _recentSearches = searches;
      });
    }
  }

  Future<void> _clearRecentSearches() async {
    if (_recentSearches.isEmpty) return;
    HapticFeedback.selectionClick();
    final backup = List<String>.from(_recentSearches);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('recent_searches');
    if (!mounted) return;
    setState(() {
      _recentSearches = [];
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Recent searches cleared'),
          duration: const Duration(seconds: 3),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              final p = await SharedPreferences.getInstance();
              await p.setStringList('recent_searches', backup);
              if (mounted) {
                setState(() => _recentSearches = backup);
              }
            },
          ),
        ),
      );
  }

  @override
  void didUpdateWidget(covariant SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActiveTab && !oldWidget.isActiveTab) {
      _clearQuery();
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _tabController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _clearQuery() {
    _debounce?.cancel();
    _searchController.clear();
    _selectedHashtag = null;
    ref.read(globalSearchQueryProvider.notifier).updateQuery('');
    if (mounted) setState(() {});
  }

  void _onSearchChanged(String query) {
    setState(() {}); // Refresh clear button immediately
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      ref.read(globalSearchQueryProvider.notifier).updateQuery(query.trim());
      if (query.trim().isNotEmpty && _selectedHashtag != null) {
        setState(() {
          _selectedHashtag = null;
        });
      }
    });
  }

  void _submitSearch(String query) {
    _saveRecentSearch(query);
    FocusScope.of(context).unfocus();
  }

  void _openUserProfile(String userId) {
    _submitSearch(_searchController.text);
    final currentUser = ref.read(currentUserProvider);
    if (currentUser?.userId == userId) {
      context.push(AppRoutes.profile);
    } else {
      context.push(AppRoutes.publicProfile(userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final query = ref.watch(globalSearchQueryProvider);
    final bool showResultTabs = query.isNotEmpty && _selectedHashtag == null;
    final bool canPop = Navigator.of(context).canPop();
    final bool hasInputOrTag =
        _searchController.text.isNotEmpty ||
        query.isNotEmpty ||
        _selectedHashtag != null;

    return PopScope(
      canPop: _selectedHashtag == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedHashtag != null) {
          setState(() => _selectedHashtag = null);
        }
      },
      child: Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Column(
          children: [
            // --- CLEAN PILL SEARCH BAR HEADER ---
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  if (canPop) ...[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: theme.colorScheme.surface,
                        border: Border.all(
                          color: theme.dividerColor.withValues(alpha: 0.22),
                        ),
                      ),
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                          color: _isFocused
                              ? primary.withValues(alpha: 0.7)
                              : theme.dividerColor.withValues(alpha: 0.22),
                          width: _isFocused ? 1.4 : 1.0,
                        ),
                      ),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _focusNode,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                        onChanged: _onSearchChanged,
                        onSubmitted: _submitSearch,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Search people, doctors, journeys...',
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.7),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: _isFocused
                                ? primary
                                : theme.colorScheme.onSurfaceVariant,
                            size: 21,
                          ),
                          suffixIcon: hasInputOrTag
                              ? IconButton(
                                  icon: Icon(
                                    Icons.close_rounded,
                                    color: theme.colorScheme.onSurfaceVariant,
                                    size: 19,
                                  ),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    _clearQuery();
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // --- FILTER TABS (Only visible when actively searching) ---
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: showResultTabs
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TabBar(
                          controller: _tabController,
                          isScrollable: true,
                          dividerColor: Colors.transparent,
                          tabAlignment: TabAlignment.start,
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicatorPadding: EdgeInsets.zero,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                          ),
                          indicator: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            gradient: AppTheme.primaryGradient(context),
                          ),
                          labelColor: theme.colorScheme.onPrimary,
                          unselectedLabelColor:
                              theme.colorScheme.onSurfaceVariant,
                          labelStyle: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                          unselectedLabelStyle: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                          tabs: const [
                            Tab(text: 'Top', height: 36),
                            Tab(text: 'People', height: 36),
                            Tab(text: 'Stories', height: 36),
                            Tab(text: 'Journeys', height: 36),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            // --- BODY ---
            Expanded(
              child: _selectedHashtag != null
                  ? _buildHashtagFeed(ref)
                  : query.isEmpty
                  ? _buildEmptyState()
                  : _buildResultsState(ref, query),
            ),
          ],
        ),
      ),
    ),
    );
  }

  String _truncateContent(String text, int length) {
    if (text.length <= length) return text;
    int end = text.lastIndexOf(' ', length);
    if (end == -1) end = length;
    return '${text.substring(0, end)}...';
  }

  Widget _buildHashtagFeed(WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final storiesAsync = ref.watch(hashtagStoriesProvider(_selectedHashtag!));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: primary.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tag_rounded, size: 16, color: primary),
                    const SizedBox(width: 4),
                    Text(
                      _selectedHashtag!,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedHashtag = null);
                },
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
                label: const Text('All Topics'),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: storiesAsync.when(
            loading: () => const Center(child: AppLoader()),
            error: (err, stack) => _buildFriendlyEmpty(
              icon: Icons.error_outline_rounded,
              title: 'Could not load #$_selectedHashtag',
              subtitle: 'Pull down to try again.',
            ),
            data: (stories) {
              if (stories.isEmpty) {
                return _buildFriendlyEmpty(
                  icon: Icons.tag_rounded,
                  title: 'No stories under #$_selectedHashtag yet',
                  subtitle: 'Try exploring another trending topic.',
                  actionLabel: 'Back to Discover',
                  onAction: () => setState(() => _selectedHashtag = null),
                );
              }
              return RefreshIndicator(
                color: primary,
                backgroundColor: theme.colorScheme.surface,
                onRefresh: () async {
                  // ignore: unused_result
                  ref.refresh(hashtagStoriesProvider(_selectedHashtag!));
                },
                child: AnimationLimiter(
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: stories.length,
                    itemBuilder: (context, index) {
                      return AnimationConfiguration.staggeredList(
                        position: index,
                        duration: const Duration(milliseconds: 340),
                        child: SlideAnimation(
                          verticalOffset: 30.0,
                          child: FadeInAnimation(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: StoryCard(
                                story: stories[index],
                                content: _truncateContent(
                                  stories[index].description,
                                  180,
                                ),
                                onTap: () {
                                  context.push(
                                    AppRoutes.storyDetail(
                                      stories[index].storyId,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final trendingAsync = ref.watch(trendingHashtagsProvider);
    final journeysAsync = ref.watch(recommendedJourneysProvider);

    return CustomScrollView(
      controller: widget.scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        // 1. Recent Searches (compact removable chips + Clear all)
        if (_recentSearches.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 18,
                        color: primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Recent Searches',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  InkWell(
                    onTap: _clearRecentSearches,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.delete_sweep_outlined,
                            size: 15,
                            color: primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Clear all',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _recentSearches.map((search) {
                  return Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: theme.dividerColor.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(20),
                            ),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _searchController.text = search;
                              _onSearchChanged(search);
                              _submitSearch(search);
                            },
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 180,
                                ),
                                child: Text(
                                  search,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(20),
                            ),
                            onTap: () => _removeRecentSearch(search),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(4, 7, 9, 7),
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.09,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],

        // 2. Trending Topics (up to 10 sleek pills)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
            child: Row(
              children: [
                Icon(Icons.trending_up_rounded, size: 19, color: primary),
                const SizedBox(width: 8),
                Text(
                  'Trending Topics',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        trendingAsync.when(
          loading: () => const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: AppLoader.small()),
            ),
          ),
          error: (err, stack) => const SliverToBoxAdapter(
            child: SizedBox.shrink(),
          ),
          data: (tags) {
            if (tags.isEmpty) {
              return SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'No trending topics yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }
            final displayTags = tags.take(10).toList();
            return SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildHashtagWrap(displayTags),
              ),
            );
          },
        ),

        // 3. Explore Journeys (Discover Hub)
        journeysAsync.when(
          loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
          error: (_, __) => const SliverToBoxAdapter(child: SizedBox.shrink()),
          data: (journeys) {
            if (journeys.isEmpty) {
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            }
            return SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.explore_outlined,
                          size: 19,
                          color: primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Explore Journeys',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 156,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: journeys.length.clamp(0, 10),
                      itemBuilder: (context, index) {
                        return PublicJourneyItem(journey: journeys[index]);
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 36)),
      ],
    );
  }

  Widget _buildResultsState(WidgetRef ref, String query) {
    return TabBarView(
      controller: _tabController,
      children: [
        _buildGlobalSearchTabView(ref, query),
        _buildPeopleSearchTabView(ref, query),
        _buildStoriesSearchTabView(ref, query),
        _buildJourneysSearchTabView(ref, query),
      ],
    );
  }

  Widget _buildPeopleSearchTabView(WidgetRef ref, String query) {
    final stateAsync = ref.watch(paginatedPeopleProvider);

    return stateAsync.when(
      loading: () => const Center(child: AppLoader()),
      error: (err, stack) => _buildFriendlyEmpty(
        icon: Icons.error_outline_rounded,
        title: 'Search unavailable',
        subtitle: 'Please try again in a moment.',
      ),
      data: (state) {
        if (state.items.isEmpty && !state.isLoadingMore) {
          return _buildFriendlyEmpty(
            icon: Icons.people_outline_rounded,
            title: 'No people found for "$query"',
            subtitle: 'Try searching by display name, username, or specialty.',
          );
        }

        return NotificationListener<ScrollNotification>(
          onNotification: (scrollInfo) {
            if (!state.isLoadingMore &&
                state.hasMore &&
                scrollInfo.metrics.pixels >=
                    scrollInfo.metrics.maxScrollExtent - 200) {
              ref.read(paginatedPeopleProvider.notifier).loadMore();
            }
            return false;
          },
          child: ListView.builder(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            itemCount: state.items.length + (state.isLoadingMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= state.items.length) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: AppLoader.small(),
                  ),
                );
              }
              final user = state.items[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10.0),
                child: UserProfileCard(
                  user: user,
                  isListRow: true,
                  onTap: () => _openUserProfile(user.userId),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildStoriesSearchTabView(WidgetRef ref, String query) {
    final stateAsync = ref.watch(paginatedStoriesProvider);

    return stateAsync.when(
      loading: () => const Center(child: AppLoader()),
      error: (err, stack) => _buildFriendlyEmpty(
        icon: Icons.error_outline_rounded,
        title: 'Search unavailable',
        subtitle: 'Please try again in a moment.',
      ),
      data: (state) {
        if (state.items.isEmpty && !state.isLoadingMore) {
          return _buildFriendlyEmpty(
            icon: Icons.auto_stories_outlined,
            title: 'No stories found for "$query"',
            subtitle: 'Try a broader keyword or browse trending topics.',
          );
        }

        return NotificationListener<ScrollNotification>(
          onNotification: (scrollInfo) {
            if (!state.isLoadingMore &&
                state.hasMore &&
                scrollInfo.metrics.pixels >=
                    scrollInfo.metrics.maxScrollExtent - 200) {
              ref.read(paginatedStoriesProvider.notifier).loadMore();
            }
            return false;
          },
          child: ListView.builder(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            itemCount: state.items.length + (state.isLoadingMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= state.items.length) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: AppLoader.small(),
                  ),
                );
              }
              final story = state.items[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 14.0),
                child: StoryCard(
                  story: story,
                  content: _truncateContent(story.description, 180),
                  onTap: () {
                    _submitSearch(_searchController.text);
                    context.push(AppRoutes.storyDetail(story.storyId));
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildJourneysSearchTabView(WidgetRef ref, String query) {
    final stateAsync = ref.watch(paginatedJourneysProvider);

    return stateAsync.when(
      loading: () => const Center(child: AppLoader()),
      error: (err, stack) => _buildFriendlyEmpty(
        icon: Icons.error_outline_rounded,
        title: 'Search unavailable',
        subtitle: 'Please try again in a moment.',
      ),
      data: (state) {
        if (state.items.isEmpty && !state.isLoadingMore) {
          return _buildFriendlyEmpty(
            icon: Icons.folder_open_rounded,
            title: 'No journeys found for "$query"',
            subtitle: 'Try searching by category or healing topic.',
          );
        }

        return NotificationListener<ScrollNotification>(
          onNotification: (scrollInfo) {
            if (!state.isLoadingMore &&
                state.hasMore &&
                scrollInfo.metrics.pixels >=
                    scrollInfo.metrics.maxScrollExtent - 200) {
              ref.read(paginatedJourneysProvider.notifier).loadMore();
            }
            return false;
          },
          child: GridView.builder(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.92,
            ),
            itemCount: state.items.length + (state.isLoadingMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= state.items.length) {
                return const Center(child: AppLoader.small());
              }
              return PublicJourneyItem(journey: state.items[index]);
            },
          ),
        );
      },
    );
  }

  Widget _buildGlobalSearchTabView(WidgetRef ref, String query) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final searchAsync = ref.watch(globalSearchProvider);

    return searchAsync.when(
      loading: () => const Center(child: AppLoader()),
      error: (err, stack) => _buildFriendlyEmpty(
        icon: Icons.error_outline_rounded,
        title: 'Search unavailable',
        subtitle: 'Pull down to try again.',
      ),
      data: (result) {
        if (result == null ||
            (result.people.isEmpty &&
                result.tags.isEmpty &&
                result.stories.isEmpty &&
                result.journeys.isEmpty)) {
          return _buildFriendlyEmpty(
            icon: Icons.search_off_rounded,
            title: 'Nothing found for "$query"',
            subtitle: 'Try a different keyword or explore trending topics.',
            actionLabel: 'Clear Search',
            onAction: _clearQuery,
          );
        }

        return RefreshIndicator(
          color: primary,
          backgroundColor: theme.colorScheme.surface,
          onRefresh: () async {
            // ignore: unused_result
            ref.refresh(globalSearchProvider);
          },
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              if (result.people.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _SectionHeader(
                    title: 'People',
                    onSeeAll: () => _tabController.animateTo(1),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 186,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: result.people.length,
                      itemBuilder: (context, index) {
                        final user = result.people[index];
                        return Container(
                          width: 148,
                          margin: const EdgeInsets.only(right: 12),
                          child: UserProfileCard(
                            user: user,
                            onTap: () => _openUserProfile(user.userId),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],

              if (result.tags.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: _SectionHeader(title: 'Topics'),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _buildHashtagWrap(result.tags),
                  ),
                ),
              ],

              if (result.journeys.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _SectionHeader(
                    title: 'Journeys',
                    onSeeAll: () => _tabController.animateTo(3),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 156,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: result.journeys.length,
                      itemBuilder: (context, index) {
                        return PublicJourneyItem(
                          journey: result.journeys[index],
                        );
                      },
                    ),
                  ),
                ),
              ],

              if (result.stories.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _SectionHeader(
                    title: 'Stories',
                    onSeeAll: () => _tabController.animateTo(2),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final story = result.stories[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 7,
                      ),
                      child: StoryCard(
                        story: story,
                        content: _truncateContent(story.description, 180),
                        onTap: () {
                          _submitSearch(_searchController.text);
                          context.push(AppRoutes.storyDetail(story.storyId));
                        },
                      ),
                    );
                  }, childCount: result.stories.length),
                ),
              ],

              const SliverToBoxAdapter(child: SizedBox(height: 36)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFriendlyEmpty({
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.22),
                ),
              ),
              child: Icon(
                icon,
                size: 28,
                color: primary.withValues(alpha: 0.85),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  foregroundColor: primary,
                  side: BorderSide(color: primary.withValues(alpha: 0.5)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHashtagWrap(List<String> tags) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return AnimationLimiter(
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: List.generate(tags.length, (index) {
          final tag = tags[index];
          return AnimationConfiguration.staggeredList(
            position: index,
            duration: const Duration(milliseconds: 280),
            child: FadeInAnimation(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    FocusScope.of(context).unfocus();
                    _submitSearch(tag);
                    setState(() {
                      _selectedHashtag = tag;
                      _searchController.clear();
                      ref
                          .read(globalSearchQueryProvider.notifier)
                          .updateQuery('');
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.tag_rounded, color: primary, size: 14),
                        const SizedBox(width: 5),
                        Text(
                          tag,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;

  const _SectionHeader({required this.title, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (onSeeAll != null)
            TextButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                onSeeAll!();
              },
              style: TextButton.styleFrom(
                foregroundColor: primary,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'See all',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
