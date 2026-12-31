import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

import '../../data/models/journey_models.dart';
import '../screens/journey_detail_screen.dart';
import '../widgets/public_journey_detail_overlay.dart';

class WalkingWithScreen extends ConsumerWidget {
  final dynamic provider;
  final String title;

  const WalkingWithScreen({
    super.key,
    required this.provider,
    required this.title,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final AsyncValue<List<JourneyModel>> journeysAsync = ref.watch(provider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: journeysAsync.when(
        data: (journeys) {
          if (journeys.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  'No journeys to show right now.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }

          return RefreshIndicator(
            color: primary,
            backgroundColor: theme.colorScheme.surface,
            onRefresh: () async {
              ref.invalidate(provider);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              itemCount: journeys.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                return _WalkingWithListItem(
                  journey: journeys[index],
                  isFollowing: journeys[index].isFollowing,
                );
              },
            ),
          );
        },
        loading: () => const Center(child: AppLoader.small()),
        error: (err, stack) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Could not load journeys.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => ref.invalidate(provider),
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
      ),
    );
  }
}

class _WalkingWithListItem extends StatelessWidget {
  final bool isFollowing;
  final JourneyModel journey;

  const _WalkingWithListItem({required this.journey, this.isFollowing = true});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;
    final isCompleted = journey.status == JourneyStatus.completed;
    final topTint = Color.alphaBlend(
      primary.withValues(alpha: isDark ? 0.09 : 0.055),
      surface,
    );
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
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
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(15),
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
              color: isCompleted
                  ? primary.withValues(alpha: isDark ? 0.34 : 0.26)
                  : hairline,
            ),
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AppAvatar(
                    imageUrl: journey.authorAvatar,
                    radius: 22,
                    role: journey.authorRole,
                    isAnonymous:
                        journey.visibility == MilestoneVisibility.anonymous,
                    showRing: true,
                  ),
                  if (isCompleted)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: topTint, width: 1.8),
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 10.5,
                          color: theme.colorScheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      journey.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: theme.colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(
                          isCompleted
                              ? Icons.verified_rounded
                              : Icons.route_rounded,
                          size: 13,
                          color: primary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            journey.visibility == MilestoneVisibility.anonymous
                                ? 'Anonymous'
                                : (journey.authorName ?? 'Anonymous'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (journey.visibility !=
                                MilestoneVisibility.anonymous &&
                            journey.authorIsVerified) ...[
                          const SizedBox(width: 4),
                          UserBadge(
                            role: UserBadge.parseRole(journey.authorRole),
                            isVerified: true,
                            iconSize: 13,
                          ),
                        ],
                        if (isCompleted) ...[
                          Text(
                            ' · ',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                          Text(
                            'Completed',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (journey.categories.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: journey.categories.take(3).map((cat) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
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
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
