import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/widgets/shared_headers.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../medical_vault/data/models/medical_vault_models.dart';
import '../../../medical_vault/presentation/providers/medical_vault_providers.dart';
import '../../data/models/journey_models.dart';
import '../../data/providers/journey_providers.dart';
import '../providers/time_capsule_provider.dart';
import '../widgets/create_journey_overlay.dart';
import '../widgets/gratitude_tree.dart';
import '../widgets/log_milestone_overlay.dart';
import '../widgets/time_capsule_card.dart';
import '../widgets/timeline_node.dart';
import 'all_checkins_screen.dart';
import 'journey_detail_screen.dart';

class MyPathScreen extends ConsumerWidget {
  const MyPathScreen({super.key});

  IconData _journeyIcon(JourneyModel journey) {
    final haystack =
        '${journey.categories.join(' ')} ${journey.title}'.toLowerCase();
    if (haystack.contains('mental') ||
        haystack.contains('mind') ||
        haystack.contains('anxiety') ||
        haystack.contains('therapy') ||
        haystack.contains('stress') ||
        haystack.contains('mood')) {
      return Icons.psychology_alt_outlined;
    }
    if (haystack.contains('sleep') || haystack.contains('rest')) {
      return Icons.bedtime_outlined;
    }
    if (haystack.contains('fit') ||
        haystack.contains('run') ||
        haystack.contains('walk') ||
        haystack.contains('gym') ||
        haystack.contains('physio') ||
        haystack.contains('rehab') ||
        haystack.contains('exercise')) {
      return Icons.directions_run_rounded;
    }
    if (haystack.contains('diet') ||
        haystack.contains('nutrition') ||
        haystack.contains('food') ||
        haystack.contains('gut')) {
      return Icons.eco_outlined;
    }
    if (haystack.contains('heart') ||
        haystack.contains('recovery') ||
        haystack.contains('heal') ||
        haystack.contains('surgery') ||
        haystack.contains('medical') ||
        haystack.contains('health')) {
      return Icons.favorite_border_rounded;
    }
    if (haystack.contains('gratitude') ||
        haystack.contains('reflect') ||
        haystack.contains('spiritual')) {
      return Icons.auto_awesome_outlined;
    }
    return Icons.menu_book_rounded;
  }

  IconData _visibilityIcon(MilestoneVisibility visibility) {
    switch (visibility) {
      case MilestoneVisibility.private:
        return Icons.lock_outline_rounded;
      case MilestoneVisibility.anonymous:
        return Icons.visibility_off_outlined;
      case MilestoneVisibility.public:
        return Icons.public_rounded;
    }
  }

  String _visibilityLabel(MilestoneVisibility visibility) {
    switch (visibility) {
      case MilestoneVisibility.private:
        return 'Private';
      case MilestoneVisibility.anonymous:
        return 'Anonymous';
      case MilestoneVisibility.public:
        return 'Public';
    }
  }

  String _snapshotMeta(MixView view, bool isExpired) {
    final reports = view.selectedReportIds.length;
    final journeys = view.journeyIds.length;
    final dateStr = DateFormat('MMM d').format(view.createdAt);

    if (isExpired) {
      return 'Expired • $dateStr';
    }
    if (reports > 0 && journeys > 0) {
      return '$reports reports • $journeys journeys';
    }
    if (reports > 0) {
      return '$reports ${reports == 1 ? 'report' : 'reports'} • $dateStr';
    }
    if (journeys > 0) {
      return '$journeys ${journeys == 1 ? 'journey' : 'journeys'} • $dateStr';
    }
    return 'Active • $dateStr';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final journeysAsync = ref.watch(myJourneysProvider);

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          const CommonSliverAppBar(),

          // Top Area: Gratitude Tree + Hero Time Capsule + Quiet 2-Col Utility Bento
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20.0, 12.0, 20.0, 4.0),
              child: Column(
                children: [
                  const GratitudeTree(gratitudeScore: 100),
                  const SizedBox(height: 8),
                  Text(
                    'Your tree is blooming',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Gratitude grows here.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 1. Time Capsule (Primary-tinted Hero Feature Card)
                  Consumer(
                    builder: (context, ref, child) {
                      final capsulesAsync = ref.watch(myTimeCapsulesProvider);
                      final capsules = capsulesAsync.value ?? [];
                      final hasCapsules = capsules.isNotEmpty;
                      final lockedCount = capsules
                          .where((c) => c.isLocked)
                          .length;

                      final readyCapsule = hasCapsules
                          ? capsules
                                .where((c) => !c.isLocked && !c.isOpened)
                                .firstOrNull
                          : null;

                      return TimeCapsuleCard(
                        activeCapsule: readyCapsule,
                        lockedCount: lockedCount,
                        margin: EdgeInsets.zero,
                        onOpen: () {
                          context.push('/time-capsules-vault');
                        },
                      );
                    },
                  ),

                  const SizedBox(height: 12),

                  // 2. Compact 2-Column Utility Row (Matte Neutral Surface — Quiet Contrast to Hero)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _UtilityTile(
                            title: 'Medical Vault',
                            subtitle: 'Reports & labs',
                            icon: Icons.medical_information_outlined,
                            isDark: isDark,
                            onTap: () => context.push('/medical-vault'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _UtilityTile(
                            title: 'HM Connect',
                            subtitle: 'Shared roster',
                            icon: Icons.qr_code_scanner_rounded,
                            isDark: isDark,
                            onTap: () => context.push('/connect'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. My Journeys Section (Tall Editorial Journal Cards)
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: 'My Journeys',
              count: journeysAsync.hasValue && journeysAsync.value!.isNotEmpty
                  ? journeysAsync.value!.length
                  : null,
              onAdd: journeysAsync.hasValue && journeysAsync.value!.isNotEmpty
                  ? () => CreateJourneyOverlay.show(context)
                  : null,
            ),
          ),

          SliverToBoxAdapter(
            child: SizedBox(
              height: 172,
              child: journeysAsync.when(
                data: (journeys) {
                  if (journeys.isEmpty) {
                    return ListView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20.0,
                        vertical: 4.0,
                      ),
                      children: [
                        _buildEmptyJourneyCard(context, theme, isDark),
                      ],
                    );
                  }

                  return ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20.0,
                      vertical: 4.0,
                    ),
                    itemCount: journeys.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final journey = journeys[index];
                      return _buildJourneyCard(
                        context: context,
                        ref: ref,
                        theme: theme,
                        isDark: isDark,
                        journey: journey,
                      );
                    },
                  );
                },
                loading: () => const Center(child: AppLoader()),
                error: (err, stack) => Center(child: Text('Error: $err')),
              ),
            ),
          ),

          // 4. Health Snapshots Section (Sleek Horizontal Pass Strip)
          SliverToBoxAdapter(
            child: Consumer(
              builder: (context, ref, _) {
                final viewsAsync = ref.watch(mixViewsProvider);

                return viewsAsync.when(
                  data: (views) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SectionHeader(
                          title: 'Health Snapshots',
                          count: views.isNotEmpty ? views.length : null,
                          onAdd: views.isNotEmpty
                              ? () => context.push('/health-snapshot/create')
                              : null,
                        ),
                        SizedBox(
                          height: 86,
                          child: views.isEmpty
                              ? ListView(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20.0,
                                    vertical: 4.0,
                                  ),
                                  children: [
                                    _buildEmptySnapshotCard(
                                      context: context,
                                      theme: theme,
                                      isDark: isDark,
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20.0,
                                    vertical: 4.0,
                                  ),
                                  itemCount: views.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 12),
                                  itemBuilder: (context, index) {
                                    final view = views[index];
                                    return _buildSnapshotCard(
                                      context: context,
                                      theme: theme,
                                      isDark: isDark,
                                      view: view,
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                );
              },
            ),
          ),

          // 5. Recent Check-Ins Title
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20.0, 28.0, 20.0, 8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Recent Check-Ins',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AllCheckinsScreen(),
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'View All',
                      style: TextStyle(
                        color: primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Timeline Milestones (Floating only)
          Consumer(
            builder: (context, ref, child) {
              final floatingMilestonesAsync = ref.watch(
                myFloatingMilestonesProvider,
              );
              return floatingMilestonesAsync.when(
                data: (allMilestones) {
                  final milestones = allMilestones.take(5).toList();
                  if (milestones.isEmpty) {
                    return SliverToBoxAdapter(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(40.0),
                          child: Text(
                            'No check-ins yet. Tap + to log your mood.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 8,
                      top: 12,
                      bottom: 100,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final milestone = milestones[index];
                        return TimelineNode(
                          milestone: milestone,
                          isReversed: true,
                        );
                      }, childCount: milestones.length),
                    ),
                  );
                },
                loading: () => const SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(40.0),
                      child: AppLoader(),
                    ),
                  ),
                ),
                error: (err, stack) => SliverToBoxAdapter(
                  child: Center(child: Text('Error: $err')),
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          LogMilestoneOverlay.show(context);
        },
        elevation: 8,
        backgroundColor: primary,
        foregroundColor: theme.colorScheme.onPrimary,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Check In',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
    );
  }

  Widget _buildEmptyJourneyCard(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.12 : 0.09,
    );

    return GestureDetector(
      onTap: () => CreateJourneyOverlay.show(context),
      child: Container(
        width: 156,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: hairline, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.12 : 0.09),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.add_rounded, color: primary, size: 20),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Start New',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Create a journey',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJourneyCard({
    required BuildContext context,
    required WidgetRef ref,
    required ThemeData theme,
    required bool isDark,
    required JourneyModel journey,
  }) {
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;
    final topTint = Color.alphaBlend(
      primary.withValues(alpha: isDark ? 0.06 : 0.035),
      surface,
    );
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    final String? primaryCategory = journey.categories.isNotEmpty
        ? journey.categories.first.trim()
        : null;
    final bool isCompleted = journey.status == JourneyStatus.completed;

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => JourneyDetailScreen(
              journeyId: journey.id,
              title: journey.title,
              categories: journey.categories,
              visibility: journey.visibility,
              isMine: true,
            ),
          ),
        );
      },
      child: Container(
        width: 154,
        padding: const EdgeInsets.fromLTRB(15, 14, 10, 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [topTint, surface],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: primary.withValues(alpha: isDark ? 0.20 : 0.15),
            width: 1,
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row: subtle thematic icon + overflow menu
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_journeyIcon(journey), color: primary, size: 18),
                ),
                Theme(
                  data: Theme.of(context).copyWith(
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                  ),
                  child: SizedBox(
                    height: 28,
                    width: 28,
                    child: PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.7,
                        ),
                      ),
                      padding: EdgeInsets.zero,
                      onSelected: (value) async {
                        if (value == 'edit') {
                          CreateJourneyOverlay.show(context, journey: journey);
                        } else if (value == 'delete') {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Delete Journey'),
                              content: const Text(
                                'Are you sure you want to delete this journey and all its check-ins?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text(
                                    'Delete',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ),
                              ],
                            ),
                          );

                          if (confirm == true) {
                            try {
                              await ref
                                  .read(journeyRepositoryProvider)
                                  .deleteJourney(journey.id);
                              ref.invalidate(myJourneysProvider);
                              ref.invalidate(myFloatingMilestonesProvider);
                              ref.invalidate(recommendedMilestonesProvider);
                              ref.invalidate(followingMilestonesProvider);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Failed to delete journey: $e',
                                    ),
                                  ),
                                );
                              }
                            }
                          }
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Editorial Title
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 5),
                child: Text(
                  journey.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                    height: 1.25,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),

            // Subtle hairline footer divider + metadata
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(height: 14, thickness: 0.75, color: hairline),
                  Row(
                    children: [
                      Icon(
                        isCompleted
                            ? Icons.check_circle_outline_rounded
                            : _visibilityIcon(journey.visibility),
                        size: 12,
                        color: primary.withValues(alpha: 0.8),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          primaryCategory != null && primaryCategory.isNotEmpty
                              ? primaryCategory
                              : _visibilityLabel(journey.visibility),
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
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptySnapshotCard({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
  }) {
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.12 : 0.09,
    );

    return GestureDetector(
      onTap: () => context.push('/health-snapshot/create'),
      child: Container(
        width: 248,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: hairline, width: 1),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.12 : 0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.add_rounded, color: primary, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Create Snapshot',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Share timeline with a doctor',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSnapshotCard({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required MixView view,
  }) {
    final primary = theme.colorScheme.primary;
    final bool isExpired = view.expiresAt.isBefore(DateTime.now());
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return GestureDetector(
      onTap: () => context.push('/health-snapshot/view/${view.id}'),
      child: Container(
        width: 254,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: hairline, width: 1),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.035),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
          ],
        ),
        child: Row(
          children: [
            // Clean thematic monogram square
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isExpired
                    ? theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.07 : 0.05,
                      )
                    : primary.withValues(alpha: isDark ? 0.14 : 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                view.name.isNotEmpty ? view.name[0].toUpperCase() : 'S',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: isExpired
                      ? theme.colorScheme.onSurfaceVariant
                      : primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    view.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: isExpired
                              ? theme.colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.45,
                                )
                              : primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _snapshotMeta(view, isExpired),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quiet, matte Bento utility tile — intentionally calmer than the hero Time Capsule card
class _UtilityTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;

  const _UtilityTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hairline, width: 1),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            splashColor: primary.withValues(alpha: 0.08),
            highlightColor: primary.withValues(alpha: 0.04),
            child: Padding(
              padding: const EdgeInsets.all(15.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: primary.withValues(
                            alpha: isDark ? 0.12 : 0.09,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, color: primary, size: 18),
                      ),
                      Icon(
                        Icons.arrow_outward_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int? count;
  final VoidCallback? onAdd;

  const _SectionHeader({required this.title, this.count, this.onAdd});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20.0, 26.0, 20.0, 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 7),
                Text(
                  '$count',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.65,
                    ),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          if (onAdd != null)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onAdd,
                borderRadius: BorderRadius.circular(100),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.12 : 0.09),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add_rounded, size: 18, color: primary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
