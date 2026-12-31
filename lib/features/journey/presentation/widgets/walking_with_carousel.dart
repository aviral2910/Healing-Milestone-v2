import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';

import '../../data/models/journey_models.dart';
import '../screens/journey_detail_screen.dart';
import '../screens/walking_with_screen.dart';
import 'public_journey_detail_overlay.dart';

class WalkingWithCarousel extends ConsumerWidget {
  final dynamic provider;
  final String title;

  const WalkingWithCarousel({
    super.key,
    required this.provider,
    this.title = 'Following',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<JourneyModel>> followingAsync = ref.watch(provider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return followingAsync.when(
      loading: () => _CarouselShimmer(isDark: isDark),
      error: (err, stack) => const SizedBox.shrink(),
      data: (journeys) {
        if (journeys.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 16, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => WalkingWithScreen(
                            provider: provider,
                            title: title,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4.0,
                        horizontal: 4.0,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View all',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 128,
              child: ListView.separated(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: journeys.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final journey = journeys[index];
                  return _WalkingWithItem(
                    journey: journey,
                    isFollowing: journey.isFollowing,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CarouselShimmer extends StatelessWidget {
  final bool isDark;

  const _CarouselShimmer({required this.isDark});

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Container(
              height: 14,
              width: 140,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          SizedBox(
            height: 124,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 3,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, __) => Container(
                width: 176,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          height: 10,
                          width: 76,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Container(
                      height: 13,
                      width: 120,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 18,
                      width: 68,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalkingWithItem extends StatelessWidget {
  final bool isFollowing;
  final JourneyModel journey;

  const _WalkingWithItem({required this.journey, this.isFollowing = true});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;
    final isCompleted = journey.status == JourneyStatus.completed;
    final topTint = Color.alphaBlend(
      primary.withValues(
        alpha: isCompleted ? (isDark ? 0.10 : 0.06) : (isDark ? 0.04 : 0.025),
      ),
      surface,
    );
    final categories = journey.categories.isNotEmpty
        ? journey.categories
        : const ['General'];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          if (journey.authorUid != null &&
              journey.authorUid == FirebaseAuth.instance.currentUser?.uid) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => JourneyDetailScreen(
                  journeyId: journey.id,
                  title: journey.title,
                  categories: journey.categories,
                  visibility: journey.visibility,
                ),
              ),
            );
          } else {
            PublicJourneyDetailOverlay.show(
              context,
              journeyId: journey.id,
              title: journey.title,
              categories: journey.categories,
              authorName: journey.authorName,
              authorAvatar: journey.authorAvatar,
              authorId: journey.authorUid,
              authorRole: journey.authorRole,
              authorIsVerified: journey.authorIsVerified,
              isMine: false,
              visibility: journey.visibility,
              initialIsFollowing: isFollowing,
            );
          }
        },
        child: Container(
          width: 178,
          decoration: BoxDecoration(
            gradient: isCompleted
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [topTint, surface],
                  )
                : null,
            color: isCompleted ? null : surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: primary.withValues(
                alpha: isCompleted
                    ? (isDark ? 0.36 : 0.28)
                    : (isDark ? 0.22 : 0.16),
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: Stack(
              children: [
                if (isCompleted)
                  Positioned(
                    right: -14,
                    bottom: -14,
                    child: IgnorePointer(
                      child: Icon(
                        Icons.verified_outlined,
                        size: 70,
                        color: primary.withValues(
                          alpha: isDark ? 0.06 : 0.05,
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Author Avatar & Name
                      Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AppAvatar(
                                imageUrl: journey.authorAvatar,
                                radius: 12,
                                role: journey.authorRole,
                                isAnonymous:
                                    journey.visibility ==
                                    MilestoneVisibility.anonymous,
                                showRing: true,
                              ),
                              if (isCompleted)
                                Positioned(
                                  right: -3,
                                  bottom: -3,
                                  child: Container(
                                    width: 13,
                                    height: 13,
                                    decoration: BoxDecoration(
                                      color: primary,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: topTint,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.check_rounded,
                                      size: 8.5,
                                      color: theme.colorScheme.onPrimary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    journey.visibility ==
                                            MilestoneVisibility.anonymous
                                        ? 'Anonymous'
                                        : (journey.authorName ?? 'Anonymous'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ),
                                if (journey.visibility !=
                                        MilestoneVisibility.anonymous &&
                                    journey.authorIsVerified) ...[
                                  const SizedBox(width: 4),
                                  UserBadge(
                                    role: UserBadge.parseRole(
                                      journey.authorRole,
                                    ),
                                    isVerified: true,
                                    iconSize: 12,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),

                      const Spacer(),

                      // 2. Journey Title
                      Text(
                        journey.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: theme.colorScheme.onSurface,
                          height: 1.25,
                        ),
                      ),

                      const SizedBox(height: 8),

                      // 3. Completed status or Category Pills
                      if (isCompleted)
                        Row(
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 12.5,
                              color: primary,
                            ),
                            const SizedBox(width: 4.5),
                            Text(
                              'Completed',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                            if (categories.isNotEmpty) ...[
                              Text(
                                ' · ',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.6),
                                  fontSize: 11,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  categories.first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        )
                      else
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: categories.take(2).map((cat) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6.0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(
                                      alpha: isDark ? 0.13 : 0.09,
                                    ),
                                    borderRadius: BorderRadius.circular(100),
                                  ),
                                  child: Text(
                                    '#$cat',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
