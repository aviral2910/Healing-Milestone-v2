import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/features/journey/data/providers/paginated_journey_milestones_provider.dart';
import 'package:healing_milestones/shared/utils/share_utils.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/universal_comments_thread.dart';

import '../../data/models/journey_models.dart';
import '../../data/providers/journey_providers.dart';
import '../screens/journey_detail_screen.dart';
import 'audio_player_widget.dart';
import 'checkin_content_view.dart';
import 'public_journey_detail_overlay.dart';

class TogetherFeedCard extends ConsumerStatefulWidget {
  final JourneyMilestoneModel milestone;
  final int index;

  const TogetherFeedCard({super.key, required this.milestone, this.index = 0});

  @override
  ConsumerState<TogetherFeedCard> createState() => _TogetherFeedCardState();
}

class _TogetherFeedCardState extends ConsumerState<TogetherFeedCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 130),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.985).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _updateMilestoneAcrossProviders(
    ProviderContainer container,
    JourneyMilestoneModel updated,
  ) {
    container
        .read(recommendedMilestonesProvider.notifier)
        .updateMilestoneLocally(updated);
    container
        .read(followingMilestonesProvider.notifier)
        .updateMilestoneLocally(updated);
    container
        .read(myFloatingMilestonesProvider.notifier)
        .updateMilestoneLocally(updated);
    container
        .read(allCheckinsProvider.notifier)
        .updateMilestoneLocally(updated);
    if (widget.milestone.journeyId != null) {
      container
          .read(
            paginatedJourneyMilestonesProvider(
              widget.milestone.journeyId!,
            ).notifier,
          )
          .updateMilestoneLocally(updated);
      container
          .read(
            paginatedJourneyMilestonesProvider(
              widget.milestone.journeyId!,
              isPublic: true,
            ).notifier,
          )
          .updateMilestoneLocally(updated);
    }
  }

  Future<void> _toggleReaction(BuildContext context, String label) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context);
    final bool removing = widget.milestone.userReaction == label;
    final newMilestone = widget.milestone.toggleReactionOptimistically(label);

    _updateMilestoneAcrossProviders(container, newMilestone);

    try {
      if (removing) {
        await container
            .read(journeyRepositoryProvider)
            .removeReaction(widget.milestone.id);
      } else {
        await container
            .read(journeyRepositoryProvider)
            .reactToMilestone(widget.milestone.id, label);
      }
    } catch (_) {
      _updateMilestoneAcrossProviders(container, widget.milestone);
      scaffoldMessenger.showSnackBar(
        const SnackBar(content: Text('Failed to update reaction')),
      );
    }
  }

  void _showReactionOverlay(BuildContext context, Offset position) {
    HapticFeedback.selectionClick();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.14 : 0.10,
    );
    const reactions = [
      ('❤️', 'love'),
      ('🙏', 'support'),
      ('💪', 'strength'),
      ('✨', 'spark'),
    ];
    final parentContext = context;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.transparent,
      pageBuilder: (dialogCtx, animation, secondaryAnimation) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.of(dialogCtx).pop(),
                behavior: HitTestBehavior.opaque,
                child: Container(color: Colors.transparent),
              ),
            ),
            Positioned(
              left: (position.dx - 110).clamp(
                16.0,
                MediaQuery.sizeOf(dialogCtx).width - 252.0,
              ),
              top: (position.dy - 78).clamp(
                kToolbarHeight,
                MediaQuery.sizeOf(dialogCtx).height - 100.0,
              ),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: hairline),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.45 : 0.12,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: reactions.map((r) {
                      final active = widget.milestone.userReaction == r.$2;
                      return GestureDetector(
                        onTap: () {
                          Navigator.of(dialogCtx).pop();
                          HapticFeedback.mediumImpact();
                          _toggleReaction(parentContext, r.$2);
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: active
                                ? theme.colorScheme.primary.withValues(
                                    alpha: isDark ? 0.22 : 0.14,
                                  )
                                : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            r.$1,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
            ),
            child: child,
          ),
        );
      },
    );
  }

  void _openMilestoneOrJourney() {
    if (widget.milestone.journeyId != null &&
        widget.milestone.journeyTitle != null) {
      if (widget.milestone.authorUid != null &&
          widget.milestone.authorUid ==
              FirebaseAuth.instance.currentUser?.uid) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => JourneyDetailScreen(
              journeyId: widget.milestone.journeyId!,
              title: widget.milestone.journeyTitle ?? 'Journey',
              categories: widget.milestone.journeyCategories,
              visibility: widget.milestone.visibility,
              isMine: widget.milestone.isMine,
            ),
          ),
        );
      } else {
        PublicJourneyDetailOverlay.show(
          context,
          journeyId: widget.milestone.journeyId!,
          title: widget.milestone.journeyTitle ?? 'Journey',
          categories: widget.milestone.journeyCategories,
          authorName: widget.milestone.authorName,
          authorAvatar: widget.milestone.authorAvatar,
          authorId: widget.milestone.authorUid ?? widget.milestone.userId,
          authorRole: widget.milestone.authorRole,
          authorIsVerified: widget.milestone.authorIsVerified,
          isMine: widget.milestone.isMine,
          visibility: widget.milestone.visibility,
          initialIsFollowing: widget.milestone.isFollowing,
        );
      }
    } else if ((widget.milestone.content?.trim().isNotEmpty ?? false) ||
        (widget.milestone.audioUrl?.isNotEmpty ?? false)) {
      CheckInReaderSheet.show(context, milestone: widget.milestone);
    }
  }

  String _emojiForKey(String key) {
    switch (key) {
      case 'spark':
        return '✨';
      case 'strength':
        return '💪';
      case 'love':
        return '❤️';
      case 'support':
        return '🙏';
      default:
        return '❤️';
    }
  }

  String _getTimeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'Just now';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final isDoctor =
        widget.milestone.authorRole == 'healthcareProfessional' ||
        (widget.milestone.authorRole?.toLowerCase().contains('organi') ??
            false);
    final hasProfessionalTag =
        isDoctor && widget.milestone.professionalTag != null;

    final Color badgeColor = hasProfessionalTag
        ? primary
        : (widget.milestone.emotionStatus?.category.color ??
              theme.colorScheme.onSurfaceVariant);

    final bool isClosure = widget.milestone.isClosure;
    final bool isReopening = widget.milestone.isReopening;
    final bool isJourney =
        widget.milestone.journeyId != null &&
        widget.milestone.journeyTitle != null;

    final bool isMyAnonymousJourney =
        widget.milestone.visibility == MilestoneVisibility.anonymous &&
        widget.milestone.isMine;

    final String displayAuthor =
        widget.milestone.visibility == MilestoneVisibility.anonymous
        ? (isMyAnonymousJourney ? 'Anonymous (You)' : 'Anonymous')
        : (widget.milestone.authorName ?? 'Anonymous');

    final activeReactionEntries = widget.milestone.reactionCounts.entries
        .where((e) => e.value > 0)
        .toList();
    final bool hasLegacyReactionCount =
        activeReactionEntries.isEmpty && widget.milestone.reactionCount > 0;
    final bool isReacted = widget.milestone.userReaction != null;

    return GestureDetector(
      onTapDown: (_) => _animController.forward(),
      onTapUp: (_) => _animController.reverse(),
      onTapCancel: () => _animController.reverse(),
      onTap: () {
        _animController.reverse();
        HapticFeedback.selectionClick();
        _openMilestoneOrJourney();
      },
      onLongPressStart: (details) {
        _animController.reverse();
        _showReactionOverlay(context, details.globalPosition);
      },
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) =>
            Transform.scale(scale: _scaleAnimation.value, child: child),
        child: Builder(
          builder: (context) {
            final surface = theme.colorScheme.surface;
            final closureTopTint = Color.alphaBlend(
              primary.withValues(alpha: isDark ? 0.10 : 0.055),
              surface,
            );
            final mainCard = Container(
              decoration: BoxDecoration(
                gradient: isClosure
                    ? LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [closureTopTint, surface],
                      )
                    : null,
                color: isClosure ? null : surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isClosure
                      ? primary.withValues(alpha: isDark ? 0.34 : 0.26)
                      : isJourney
                      ? primary.withValues(alpha: isDark ? 0.22 : 0.16)
                      : hairline,
                  width: 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: Stack(
                  children: [
                    if (isClosure) ...[
                      // Subtle editorial radial light behind top seal
                      Positioned(
                        top: 28,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 190,
                              height: 110,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    primary.withValues(
                                      alpha: isDark ? 0.12 : 0.08,
                                    ),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Whisper-subtle keepsake watermark
                      Positioned(
                        right: -18,
                        bottom: -18,
                        child: IgnorePointer(
                          child: Icon(
                            Icons.verified_outlined,
                            size: 92,
                            color: primary.withValues(
                              alpha: isDark ? 0.05 : 0.045,
                            ),
                          ),
                        ),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                      child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── 1. Journey Context Pill (cleanly connects check-in to its Journey) ───
              if (isJourney && !isClosure) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.11 : 0.08),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.route_rounded, size: 13, color: primary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.milestone.journeyTitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 14,
                        color: primary.withValues(alpha: 0.75),
                      ),
                    ],
                  ),
                ),
              ],

              // ─── 2. Author Header Row + Emotion/Tag Pill ───
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (widget.milestone.visibility ==
                            MilestoneVisibility.anonymous) {
                          return;
                        }
                        final authorId =
                            (widget.milestone.authorUid?.isNotEmpty == true)
                            ? widget.milestone.authorUid!
                            : widget.milestone.userId;
                        if (authorId.isNotEmpty) {
                          context.push(AppRoutes.publicProfile(authorId));
                        }
                      },
                      child: Row(
                        children: [
                          AppAvatar(
                            imageUrl: widget.milestone.authorAvatar,
                            radius: 19,
                            role: widget.milestone.authorRole,
                            isAnonymous:
                                widget.milestone.visibility ==
                                MilestoneVisibility.anonymous,
                            showRing: true,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        displayAuthor,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14.5,
                                              color:
                                                  theme.colorScheme.onSurface,
                                            ),
                                      ),
                                    ),
                                    if (widget.milestone.visibility !=
                                            MilestoneVisibility.anonymous &&
                                        widget.milestone.authorIsVerified) ...[
                                      const SizedBox(width: 4),
                                      UserBadge(
                                        role: UserBadge.parseRole(
                                          widget.milestone.authorRole,
                                        ),
                                        isVerified: true,
                                        iconSize: 14,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  widget.milestone.authorTitle != null &&
                                          widget.milestone.authorTitle!
                                              .trim()
                                              .isNotEmpty
                                      ? '${widget.milestone.authorTitle!.trim()} · ${_getTimeAgo(widget.milestone.createdAt)}'
                                      : _getTimeAgo(widget.milestone.createdAt),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 11.5,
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
                  const SizedBox(width: 8),
                  if (isClosure)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 12,
                            color: primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Completed',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: hasProfessionalTag
                            ? primary.withValues(alpha: isDark ? 0.18 : 0.14)
                            : badgeColor.withValues(
                                alpha: isDark ? 0.13 : 0.10,
                              ),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: badgeColor.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Text(
                        hasProfessionalTag
                            ? widget.milestone.professionalTag!.displayName
                            : (widget.milestone.emotionStatus?.displayName ??
                                  'Update'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: badgeColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 14),

              // ─── 3. Milestone Body ───
              if (isClosure) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                  child: Column(
                    children: [
                      // Minimal hairline ornament framing the seal (matches Journey Detail)
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 0.75,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.transparent,
                                    primary.withValues(alpha: 0.28),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: primary.withValues(
                                  alpha: isDark ? 0.14 : 0.10,
                                ),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.34),
                                ),
                              ),
                              child: Icon(
                                Icons.verified_rounded,
                                color: primary,
                                size: 18,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              height: 0.75,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    primary.withValues(alpha: 0.28),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'CHAPTER COMPLETE',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary.withValues(
                            alpha: isDark ? 0.90 : 0.86,
                          ),
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.3,
                          fontSize: 10,
                        ),
                      ),
                      if (widget.milestone.journeyTitle != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          widget.milestone.journeyTitle!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ] else if (isReopening) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.12 : 0.08),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.eco_outlined, color: primary, size: 14),
                      const SizedBox(width: 6),
                      Text(
                        'Journey Resumed',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (widget.milestone.content != null &&
                  widget.milestone.content!.trim().isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: 6,
                    left: isClosure ? 4 : 0,
                    right: isClosure ? 4 : 0,
                  ),
                  child: isClosure
                      ? Center(
                          child: Text(
                            '“${widget.milestone.content!.trim()}”',
                            textAlign: TextAlign.center,
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontStyle: FontStyle.italic,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.84,
                              ),
                              height: 1.55,
                              fontSize: 14,
                            ),
                          ),
                        )
                      : ExpandableCheckInContent(
                          milestone: widget.milestone,
                          textStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            height: 1.5,
                            fontSize: 14.5,
                          ),
                        ),
                ),

              if (widget.milestone.audioUrl != null &&
                  widget.milestone.audioUrl!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: AudioPlayerWidget(
                    audioUrl: widget.milestone.audioUrl!,
                  ),
                ),

              // ─── 4. Reactions Strip (only rendered when reactions exist; wraps cleanly) ───
              if (activeReactionEntries.isNotEmpty ||
                  hasLegacyReactionCount) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...activeReactionEntries.map((entry) {
                      final isMyPick =
                          widget.milestone.userReaction == entry.key;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _toggleReaction(context, entry.key);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isMyPick
                                ? primary.withValues(
                                    alpha: isDark ? 0.16 : 0.11,
                                  )
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: isDark ? 0.05 : 0.04,
                                  ),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: isMyPick
                                  ? primary.withValues(alpha: 0.40)
                                  : hairline,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _emojiForKey(entry.key),
                                style: const TextStyle(fontSize: 12),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${entry.value}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isMyPick
                                      ? primary
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    if (hasLegacyReactionCount)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: isDark ? 0.05 : 0.04,
                          ),
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(color: hairline),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.favorite_rounded,
                              size: 12,
                              color: primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${widget.milestone.reactionCount}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],

              // ─── 5. Action Footer Row ───
              const SizedBox(height: 12),
              Divider(height: 1, thickness: 1, color: hairline),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // React pill (tap for ❤️, hold for all 4)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _toggleReaction(
                        context,
                        isReacted ? widget.milestone.userReaction! : 'love',
                      );
                    },
                    onLongPressStart: (details) =>
                        _showReactionOverlay(context, details.globalPosition),
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isReacted
                            ? primary.withValues(alpha: isDark ? 0.14 : 0.10)
                            : theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.05 : 0.04,
                              ),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: isReacted
                              ? primary.withValues(alpha: 0.38)
                              : hairline,
                        ),
                      ),
                      child: isReacted
                          ? Text(
                              _emojiForKey(widget.milestone.userReaction!),
                              style: const TextStyle(fontSize: 13),
                            )
                          : Icon(
                              Icons.favorite_border_rounded,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                    ),
                  ),

                  if (widget.milestone.areCommentsEnabled) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        showUniversalCommentsBottomSheet(
                          context,
                          targetId: widget.milestone.id,
                          ownerId: widget.milestone.userId,
                          threadType: CommentThreadType.journey,
                          journeyId: widget.milestone.journeyId,
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: isDark ? 0.05 : 0.04,
                          ),
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(color: hairline),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 15,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            if (widget.milestone.commentCount > 0) ...[
                              const SizedBox(width: 5),
                              Text(
                                '${widget.milestone.commentCount}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      showCheckInShareOptions(context, widget.milestone);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: isDark ? 0.05 : 0.04,
                        ),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: hairline),
                      ),
                      child: Icon(
                        Icons.share_outlined,
                        size: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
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
            );

            if (!isJourney) return mainCard;

            return Padding(
              padding: const EdgeInsets.only(right: 10, bottom: 10),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Bottom-most stacked page
                  Positioned(
                    top: 10,
                    bottom: -10,
                    left: 10,
                    right: -10,
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(
                          alpha: isDark ? 0.45 : 0.55,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: primary.withValues(
                            alpha: isClosure
                                ? (isDark ? 0.16 : 0.13)
                                : (isDark ? 0.11 : 0.10),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Middle stacked page
                  Positioned(
                    top: 5,
                    bottom: -5,
                    left: 5,
                    right: -5,
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(
                          alpha: isDark ? 0.72 : 0.78,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: primary.withValues(
                            alpha: isClosure
                                ? (isDark ? 0.24 : 0.18)
                                : (isDark ? 0.16 : 0.13),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Top active card
                  mainCard,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
