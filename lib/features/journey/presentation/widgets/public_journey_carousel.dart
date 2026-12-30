import '../screens/journey_detail_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/providers/journey_providers.dart';
import '../../data/models/journey_models.dart';
import 'public_journey_detail_overlay.dart';
import '../screens/public_user_journeys_screen.dart';

class PublicJourneyCarousel extends ConsumerWidget {
  final String userId;
  final String userName;
  
  const PublicJourneyCarousel({super.key, required this.userId, required this.userName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final journeysAsync = ref.watch(userJourneysProvider(userId));

    return journeysAsync.when(
      data: (journeys) {
        if (journeys.isEmpty) {
          return const SizedBox.shrink(); // Hide if no journeys
        }

        final theme = Theme.of(context);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Journeys',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PublicUserJourneysScreen(
                            userId: userId,
                            userName: userName,
                          ),
                        ),
                      );
                    },
                    child: Text(
                      'View All',
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 136,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: journeys.length,
                itemBuilder: (context, index) {
                  final journey = journeys[index];
                  return PublicJourneyItem(journey: journey);
                },
              ),
            ),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (err, stack) => const SizedBox.shrink(),
    );
  }
}

class PublicJourneyItem extends StatelessWidget {
  final JourneyModel journey;

  const PublicJourneyItem({required this.journey});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = theme.colorScheme.primary;
    final isAnonymous = journey.visibility == MilestoneVisibility.anonymous;

    return GestureDetector(
      onTap: () {
        if (journey.authorUid != null && journey.authorUid == FirebaseAuth.instance.currentUser?.uid) {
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
            initialIsFollowing: journey.isFollowing,
          );
        }
      },
      child: Container(
        width: 176,
        margin: const EdgeInsets.only(right: 12, bottom: 4, top: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: primaryColor.withValues(alpha: isDark ? 0.28 : 0.20),
            width: 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- 1. Avatar & Name ---
            Row(
              children: [
                AppAvatar(
                  imageUrl: journey.authorAvatar,
                  radius: 12,
                  role: journey.authorRole,
                  isAnonymous: isAnonymous,
                  showRing: true,
                  ringColor: primaryColor.withValues(alpha: 0.7),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          isAnonymous
                              ? 'Anonymous'
                              : (journey.authorName ?? 'Anonymous'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (!isAnonymous && journey.authorIsVerified) ...[
                        const SizedBox(width: 4),
                        UserBadge(
                          role: UserBadge.parseRole(journey.authorRole),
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

            // --- 2. Journey Title ---
            Text(
              journey.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
                height: 1.2,
              ),
            ),

            const SizedBox(height: 12),

            // --- 3. Category ---
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: (journey.categories.isNotEmpty ? journey.categories : ['General']).map((cat) => Padding(
                  padding: const EdgeInsets.only(right: 6.0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: primaryColor.withValues(alpha: 0.2), width: 1),
                    ),
                    child: Text(
                      '#${cat.toUpperCase()}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: primaryColor,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        fontSize: 8,
                      ),
                    ),
                  ),
                )).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
