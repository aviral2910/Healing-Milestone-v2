import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:healing_milestones/core/models/user_model.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/interaction_section.dart';

import '../../core/models/story_model.dart';
import '../../core/presentation/widgets/user_badge.dart';
import '../../core/presentation/widgets/verified_story_badge.dart';
import '../../core/theme/app_theme.dart';

class StoryCard extends ConsumerStatefulWidget {
  final StoryModel story;
  final VoidCallback onTap;
  final String content;

  const StoryCard({
    Key? key,
    required this.story,
    required this.onTap,
    required this.content,
  }) : super(key: key);

  @override
  ConsumerState<StoryCard> createState() => _StoryCardState();
}

class _StoryCardState extends ConsumerState<StoryCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  String _formatDate(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inDays > 0) return '${difference.inDays}d ago';
    if (difference.inHours > 0) return '${difference.inHours}h ago';
    if (difference.inMinutes > 0) return '${difference.inMinutes}m ago';
    return 'Just now';
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.985).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.storyTheme(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );
    final userAsync = widget.story.author != null
        ? AsyncData<UserModel?>(widget.story.author)
        : ref.watch(userByIdProvider(widget.story.authorId));
    final canOpenProfile =
        widget.story.displayAuthorName && widget.story.authorId.isNotEmpty;

    return Theme(
      data: theme,
      child: GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: () {
        _controller.reverse();
        widget.onTap();
      },
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: hairline, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.story.isHidden)
                GestureDetector(
                  onTap: () async {
                    final url = Uri.parse('mailto:support@healingmilestones.in?subject=Hidden%20Story%20Appeal');
                    if (await canLaunchUrl(url)) {
                      await launchUrl(url);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.9),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(21),
                        topRight: Radius.circular(21),
                      ),
                    ),
                    child: const Text(
                      '⚠️ Hidden by admin. Visible only to you. Tap here to email support@healingmilestones.in to unhide.',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              // Editorial Header (tappable to open author profile)
              Padding(
                padding: const EdgeInsets.fromLTRB(18.0, 18.0, 18.0, 16.0),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: canOpenProfile
                      ? () {
                          HapticFeedback.selectionClick();
                          context.push(
                            AppRoutes.publicProfile(widget.story.authorId),
                          );
                        }
                      : null,
                  child: Row(
                    children: [
                      AppAvatar(
                        imageUrl: userAsync.value?.profilePicture,
                        radius: 22,
                        role: userAsync.value?.role ?? widget.story.authorRole,
                        isAnonymous: !widget.story.displayAuthorName,
                        showRing: true,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: userAsync.when(
                                    data: (user) {
                                      final displayName = user?.displayName;
                                      final username = user?.username;

                                      String authorText =
                                          'Author ${widget.story.authorId}';
                                      if (!widget.story.displayAuthorName) {
                                        authorText = 'Anonymous';
                                      } else if (displayName != null &&
                                          displayName.isNotEmpty) {
                                        authorText = displayName;
                                      } else if (username != null &&
                                          username.isNotEmpty) {
                                        authorText = '@$username';
                                      }

                                      return Text(
                                        authorText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      );
                                    },
                                    loading: () => Text(
                                      !widget.story.displayAuthorName
                                          ? 'Anonymous'
                                          : 'Loading...',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    error: (_, __) => Text(
                                      !widget.story.displayAuthorName
                                          ? 'Anonymous'
                                          : 'Author',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                UserBadge(
                                  role: userAsync.value?.role ??
                                      widget.story.authorRole,
                                  isVerified: widget.story.displayAuthorName &&
                                      ((userAsync.value?.isVerified ?? false) ||
                                          widget.story.isAuthorVerified),
                                  iconSize: 15,
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                userAsync.maybeWhen(
                                  data: (user) {
                                    if (widget.story.displayAuthorName &&
                                        user != null &&
                                        (user.username?.isNotEmpty ?? false) &&
                                        user.displayName.isNotEmpty) {
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          top: 2.0,
                                          bottom: 2.0,
                                          right: 6.0,
                                        ),
                                        child: Text(
                                          '@${user.username}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color:
                                                    theme.colorScheme.primary,
                                                fontWeight: FontWeight.w500,
                                              ),
                                        ),
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                  orElse: () => const SizedBox.shrink(),
                                ),
                                Text(
                                  _formatDate(widget.story.publishedAt),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.textTheme.bodySmall?.color
                                        ?.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Verified Story Badge (left-aligned above title, matching Story Detail)
              if (widget.story.isVerified)
                const Padding(
                  padding: EdgeInsets.fromLTRB(20.0, 0, 20.0, 10.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: VerifiedStoryBadge(),
                  ),
                ),

              // The Title
              if (widget.story.heading.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(
                      left: 20.0, right: 20.0, bottom: 16.0, top: 0),
                  child: Text(
                    widget.story.heading,
                    style: theme.textTheme.headlineLarge
                        ?.copyWith(fontSize: 20, letterSpacing: 1.1),
                  ),
                ),
              // The Content
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.story.mainImage.isNotEmpty ||
                        widget.story.imageAssets.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CachedNetworkImage(imageUrl: (widget.story.mainImage.isNotEmpty && widget.story.mainImage.startsWith('http'))
                              ? widget.story.mainImage
                              : ((widget.story.imageAssets.isNotEmpty && widget.story.imageAssets.first.startsWith('http'))
                                  ? widget.story.imageAssets.first
                                  : 'https://placehold.co/400x250/png?text=No+Image'), width: double.infinity,
                          height: 250,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Shimmer.fromColors(
                              baseColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.1),
                              highlightColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.25),
                              child: Container(
                                width: double.infinity,
                                height: 250,
                                color: Colors.white,
                              ),
                            ),
                          errorWidget: (context, url, error) {
                            return Container(
                              width: double.infinity,
                              height: 250,
                              color: const Color(0xFF1E1E1E),
                              child: Center(
                                child: Icon(
                                  Icons.image_not_supported_outlined,
                                  size: 48,
                                  color: Colors.grey.withValues(alpha: 0.5),
                                ),
                              ),
                            );
                          },),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.content,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.textTheme.bodyMedium?.color
                              ?.withValues(alpha: 0.9),
                        ),
                      ),
                    ] else ...[
                      // Text-only treatment
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16.0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: LinearGradient(
                            colors: [
                              theme.colorScheme.primary.withValues(alpha: 0.15),
                              theme.colorScheme.primary.withValues(alpha: 0.05),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.2),
                          ),
                        ),
                        child: Text(
                          widget.content,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: widget.onTap,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Read more',
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),

                    // Hashtags
                    if (widget.story.hashtagsList.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 7.0,
                        runSpacing: 7.0,
                        children: widget.story.hashtagsList.map((tag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10.0,
                              vertical: 4.0,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: isDark ? 0.13 : 0.09,
                              ),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              '#$tag',
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),

              // Interaction Section (LinkedIn style)
              InteractionSection(story: widget.story, showLabels: false),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
