import 'package:healing_milestones/shared/widgets/qr_share_preview.dart';
import 'package:healing_milestones/shared/utils/share_utils.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../../core/presentation/widgets/healing_error_view.dart';
import '../../../../core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/providers/journey_providers.dart';
import '../../data/providers/paginated_journey_milestones_provider.dart';
import '../../data/models/journey_models.dart';
import 'timeline_node.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

class PublicJourneyDetailOverlay extends ConsumerStatefulWidget {
  final String journeyId;
  final String title;
  final List<String>? categories;
  final String? authorName;
  final String? authorAvatar;
  final String? authorId;
  final String? authorRole;
  final bool authorIsVerified;
  final bool isMine;
  final MilestoneVisibility visibility;
  final bool initialIsFollowing;

  const PublicJourneyDetailOverlay({
    Key? key,
    required this.journeyId,
    required this.title,
    this.categories,
    this.authorName,
    this.authorAvatar,
    this.authorId,
    this.authorRole,
    this.authorIsVerified = false,
    required this.isMine,
    required this.visibility,
    this.initialIsFollowing = false,
  }) : super(key: key);

  @override
  ConsumerState<PublicJourneyDetailOverlay> createState() =>
      _PublicJourneyDetailOverlayState();

  static Future<void> show(
    BuildContext context, {
    required String journeyId,
    required String title,
    List<String>? categories,
    String? authorName,
    String? authorAvatar,
    String? authorId,
    String? authorRole,
    bool authorIsVerified = false,
    required bool isMine,
    required MilestoneVisibility visibility,
    bool initialIsFollowing = false,
  }) {
    return showGeneralDialog(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (context, animation, secondaryAnimation) {
        return PublicJourneyDetailOverlay(
          journeyId: journeyId,
          title: title,
          categories: categories,
          authorName: authorName,
          authorAvatar: authorAvatar,
          authorId: authorId,
          authorRole: authorRole,
          authorIsVerified: authorIsVerified,
          isMine: isMine,
          visibility: visibility,
          initialIsFollowing: initialIsFollowing,
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: SlideTransition(
            position:
                Tween<Offset>(
                  begin: const Offset(0, 0.05),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          ),
        );
      },
    );
  }
}

class _PublicJourneyDetailOverlayState
    extends ConsumerState<PublicJourneyDetailOverlay> {
  late bool _isFollowing;
  bool _isLoadingFollow = false;

  @override
  void initState() {
    super.initState();
    _isFollowing = widget.initialIsFollowing;
  }

  Future<void> _toggleFollow() async {
    if (_isLoadingFollow) return;
    setState(() => _isLoadingFollow = true);

    try {
      final repo = ref.read(journeyRepositoryProvider);
      if (_isFollowing) {
        await repo.unfollowJourney(widget.journeyId);
      } else {
        await repo.followJourney(widget.journeyId);
      }
      setState(() {
        _isFollowing = !_isFollowing;
        _isLoadingFollow = false;
      });
      // Optionally refresh the feed
      ref.invalidate(recommendedMilestonesProvider);
      ref.invalidate(followingMilestonesProvider);
      ref.invalidate(recommendedJourneysProvider);
      ref.invalidate(followingJourneysProvider);
    } catch (e) {
      setState(() => _isLoadingFollow = false);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to update: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final milestonesAsync = ref.watch(
      paginatedJourneyMilestonesProvider(widget.journeyId, isPublic: true),
    );

    final milestonesList = milestonesAsync.value?.items ?? [];
    final firstMilestone = milestonesList.isNotEmpty
        ? milestonesList.first
        : null;

    final String? resolvedRole =
        widget.authorRole ?? firstMilestone?.authorRole;
    final bool isVerified =
        widget.visibility != MilestoneVisibility.anonymous &&
        (widget.authorIsVerified || (firstMilestone?.authorIsVerified ?? false));
    final String? authorTitle = firstMilestone?.authorTitle;

    final bool isMyAnonymousJourney =
        widget.visibility == MilestoneVisibility.anonymous && widget.isMine;

    final String displayAuthor =
        widget.visibility == MilestoneVisibility.anonymous
        ? (isMyAnonymousJourney ? 'Anonymous (You)' : 'Anonymous')
        : (widget.authorName ?? 'Anonymous');

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // Full screen glassmorphism background
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
            child: Container(
              color: theme.scaffoldBackgroundColor.withValues(alpha: 0.85),
            ),
          ),

          SafeArea(
            bottom: false,
            child: NotificationListener<ScrollNotification>(
              onNotification: (ScrollNotification scrollInfo) {
                if (scrollInfo.metrics.pixels >= scrollInfo.metrics.maxScrollExtent - 200) {
                  ref.read(paginatedJourneyMilestonesProvider(widget.journeyId, isPublic: true).notifier).fetchNextPage();
                }
                return false;
              },
              child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverAppBar(
                  pinned: true,
                  floating: false,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  leading: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: theme.colorScheme.surface,
                        border: Border.all(
                          color: theme.dividerColor.withValues(alpha: 0.2),
                        ),
                      ),
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 24),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  actions: [
                    if (widget.visibility != MilestoneVisibility.private)
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.surface,
                            border: Border.all(
                              color: theme.dividerColor.withValues(alpha: 0.2),
                            ),
                          ),
                          child: IconButton(
                            onPressed: () {
                              showJourneyShareOptions(
                                context,
                                widget.journeyId,
                                widget.title,
                                isMine: widget.isMine,
                                authorName: displayAuthor,
                              );
                            },
                            icon: const Icon(Icons.share_outlined, size: 22),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                  ],
                ),

                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 8.0,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(24.0),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: theme.dividerColor.withValues(alpha: 0.1),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: theme.colorScheme.shadow.withValues(
                              alpha: 0.05,
                            ),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    if (widget.visibility !=
                                            MilestoneVisibility.anonymous &&
                                        widget.authorId != null) {
                                      final authorId = widget.authorId!;
                                      final router = GoRouter.of(context);
                                      Navigator.of(context).pop();
                                      WidgetsBinding.instance
                                          .addPostFrameCallback((_) {
                                        router.push(
                                          AppRoutes.publicProfile(authorId),
                                        );
                                      });
                                    }
                                  },
                                  child: Row(
                                    children: [
                                      AppAvatar(
                                        imageUrl: widget.authorAvatar,
                                        radius: 20,
                                        role: resolvedRole,
                                        isAnonymous:
                                            widget.visibility ==
                                            MilestoneVisibility.anonymous,
                                        showRing: true,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Journey by',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant
                                                        .withValues(alpha: 0.8),
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0.5,
                                                  ),
                                            ),
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    displayAuthor,
                                                    style: theme
                                                        .textTheme
                                                        .titleMedium
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          letterSpacing: -0.3,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (isVerified) ...[
                                                  const SizedBox(width: 4),
                                                  UserBadge(
                                                    role: UserBadge.parseRole(
                                                      resolvedRole,
                                                    ),
                                                    isVerified: true,
                                                    iconSize: 15,
                                                  ),
                                                ],
                                              ],
                                            ),
                                            if (authorTitle != null &&
                                                authorTitle.isNotEmpty)
                                              Text(
                                                authorTitle,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .primary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          Text(
                            widget.title,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.5,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          if (widget.categories != null && widget.categories!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              child: Row(
                                children: widget.categories!.map((cat) => Padding(
                                  padding: const EdgeInsets.only(right: 8.0),
                                  child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: theme.colorScheme.primary.withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  '#${cat.toUpperCase()}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                                )).toList(),
                              ),
                            ),
                          ],
                          if (!widget.isMine) ...[
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: FilledButton.icon(
                                onPressed: _isLoadingFollow
                                    ? null
                                    : _toggleFollow,
                                icon: _isLoadingFollow
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: const AppLoader.small(),
                                      )
                                    : Icon(
                                        _isFollowing
                                            ? Icons.check_rounded
                                            : Icons.add_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  _isFollowing ? 'Following' : 'Follow Journey',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _isFollowing
                                      ? theme.dividerColor
                                      : theme.colorScheme.primary.withValues(
                                          alpha: 1,
                                        ),
                                  foregroundColor: _isFollowing
                                      ? theme.textTheme.bodyMedium?.color
                                      : (theme.colorScheme.primary
                                                    .computeLuminance() >
                                                0.25
                                            ? Colors.black
                                            : Colors.white),
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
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

                milestonesAsync.when(
                  data: (state) {
                        final milestones = state.items;
                    if (milestones.isEmpty) {
                      return SliverToBoxAdapter(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(40.0),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 48,
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.3,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Journey is empty',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'This user hasn\'t logged any public steps here yet.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    // Backend already returns sorted newest first
                    final sortedMilestones = milestones;

                    return SliverPadding(
                      padding: const EdgeInsets.only(
                        left: 16,
                        right: 8,
                        top: 24,
                        bottom: 100,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final milestone = sortedMilestones[index];
                          return TimelineNode(
                            milestone: milestone,
                            isReversed: true,
                          );
                        }, childCount: sortedMilestones.length),
                      ),
                    );
                  },
                  loading: () => const SliverToBoxAdapter(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(40.0),
                        child: const AppLoader(),
                      ),
                    ),
                  ),
                  error: (err, stack) => SliverToBoxAdapter(
                    child: HealingErrorView(
                      error: err,
                      onRetry: () => ref.invalidate(paginatedJourneyMilestonesProvider(widget.journeyId, isPublic: true)),
                    ),
                  ),
                ),
              ],
            ),
            ),
          ),
        ],
      ),
    );
  }
}
