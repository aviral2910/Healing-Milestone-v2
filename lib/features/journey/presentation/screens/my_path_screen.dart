import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/user_model.dart';
import '../../../../core/widgets/shared_headers.dart';
import '../../../../main.dart';
import '../../../../shared/widgets/app_gradient_fab.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../auth/data/auth_provider.dart';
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
import '../widgets/tree_history_strip.dart';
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

  String _pastStateLabel(GratitudeTreeStage stage, TreeHydration hydration) {
    if (hydration == TreeHydration.dry) return 'Dried out';
    if (hydration == TreeHydration.thirsty) return 'Felt thirsty';
    switch (stage) {
      case GratitudeTreeStage.seed:
        return 'Seed';
      case GratitudeTreeStage.sapling:
        return 'Sapling';
      case GratitudeTreeStage.youngTree:
        return 'Young Tree';
      case GratitudeTreeStage.lushTree:
        return 'Lush Tree';
      case GratitudeTreeStage.blossoming:
        return 'Budding';
      case GratitudeTreeStage.fullBloom:
        return 'Full Bloom';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final journeysAsync = ref.watch(myJourneysProvider);
    final isUatMode = ref.watch(uatModeProvider);
    final uatScore = isUatMode ? ref.watch(uatGratitudeScoreProvider) : null;
    final uatHydrationRaw =
        isUatMode ? ref.watch(uatTreeHydrationProvider) : null;
    final replayTrigger =
        isUatMode ? ref.watch(uatGratitudeReplayProvider) : 0;
    final waterTrigger = ref.watch(treeWaterTriggerProvider);

    final user = ref.watch(currentUserProvider);
    final realScore = user?.gratitudeScore ?? 20;
    final realHydration = TreeHydration.fromString(user?.hydrationStatus);
    final realWateredToday = user?.wateredToday ?? false;

    final todayScore = uatScore ?? realScore;
    final todayHydration = uatHydrationRaw != null
        ? TreeHydration.fromString(uatHydrationRaw)
        : realHydration;
    final isUatOverridden = uatScore != null || uatHydrationRaw != null;
    final todayWatered = uatHydrationRaw != null
        ? todayHydration == TreeHydration.fresh
        : realWateredToday;

    // 30-day date-wise history strip (realistic 30-day demo timeline in UAT, real backend logs in Live)
    final List<TreeDaySnapshot> historyItems = isUatMode
        ? buildUatDemoTreeHistory(
            todayScore: todayScore,
            todayHydration: todayHydration,
            todayWatered: todayWatered,
          )
        : ref
              .watch(treeHistoryProvider)
              .maybeWhen(
                data: (items) {
                  if (items.isEmpty) {
                    return buildLocalFallbackTreeHistory(
                      todayScore: todayScore,
                      todayHydration: todayHydration,
                      todayWatered: todayWatered,
                    );
                  }
                  // Keep Today tile synced immediately with live score/watering state
                  return items.map((item) {
                    if (!item.isToday) return item;
                    return TreeDaySnapshot(
                      isoDate: item.isoDate,
                      date: item.date,
                      score: todayScore,
                      hydration: todayHydration,
                      watered: todayWatered,
                      isToday: true,
                      hasData: true,
                    );
                  }).toList();
                },
                orElse: () => buildLocalFallbackTreeHistory(
                  todayScore: todayScore,
                  todayHydration: todayHydration,
                  todayWatered: todayWatered,
                ),
              );

    final selectedDateIso = ref.watch(selectedTreeDateProvider);
    final TreeDaySnapshot selectedSnapshot = selectedDateIso == null
        ? historyItems.last
        : historyItems.firstWhere(
            (d) => d.isoDate == selectedDateIso && d.hasData,
            orElse: () => historyItems.last,
          );
    final bool isViewingPast = !selectedSnapshot.isToday;
    final int displayedScore = isViewingPast
        ? (selectedSnapshot.score ?? todayScore)
        : todayScore;
    final TreeHydration displayedHydration = isViewingPast
        ? selectedSnapshot.hydration
        : todayHydration;
    final GratitudeTreeStage displayedStage = GratitudeTreeStage.fromScore(
      displayedScore,
    );
    final GratitudeTreeStage todayStage = GratitudeTreeStage.fromScore(
      todayScore,
    );

    final String heroHeadline = isViewingPast
        ? '${DateFormat('EEE, MMM d').format(selectedSnapshot.date)} • ${_pastStateLabel(displayedStage, displayedHydration)}'
        : displayedStage.titleFor(displayedHydration);
    final String heroSubtitle = isViewingPast
        ? '${selectedSnapshot.watered ? 'Watered' : 'Not watered'} • Score $displayedScore'
        : displayedStage.subtitleFor(displayedHydration);

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          const CommonSliverAppBar(),

          // Top Area: Gratitude Tree + Full-Bleed 30-Day History Strip + Hero Time Capsule + Bento
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 12.0, bottom: 4.0),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0),
                    child: Column(
                      children: [
                        GratitudeTree(
                          gratitudeScore: displayedScore,
                          hydration: displayedHydration,
                          replayTrigger: replayTrigger,
                          waterTrigger: waterTrigger,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          heroHeadline,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          heroSubtitle,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (isViewingPast)
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(selectedTreeDateProvider.notifier)
                                    .state = null;
                              },
                              borderRadius: BorderRadius.circular(100),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: primary.withValues(
                                    alpha: isDark ? 0.14 : 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(100),
                                  border: Border.all(
                                    color: primary.withValues(alpha: 0.30),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Back to Today',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 14,
                                      color: primary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        else
                          _WaterTreeButton(
                            hydration: todayHydration,
                            wateredToday: todayWatered,
                            isUatOverridden: isUatOverridden,
                            effectiveScore: todayScore,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Full-bleed 30-day scrollable date-wise Tree Memory Strip
                  TreeHistoryStrip(
                    items: historyItems,
                    selectedIsoDate: selectedSnapshot.isoDate,
                    onSelectDay: (day) {
                      ref.read(selectedTreeDateProvider.notifier).state =
                          day.isToday ? null : day.isoDate;
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0),
                    child: Column(
                      children: [
                        if (isUatMode) ...[
                          const SizedBox(height: 14),
                          _UatTreeStageControls(
                            effectiveScore: todayScore,
                            realScore: realScore,
                            isOverridden: isUatOverridden,
                            activeStage: todayStage,
                            activeHydration: todayHydration,
                          ),
                        ],
                        const SizedBox(height: 20),

                        // 1. Time Capsule (Primary-tinted Hero Feature Card)
                        Consumer(
                          builder: (context, ref, child) {
                            final capsulesAsync = ref.watch(
                              myTimeCapsulesProvider,
                            );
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
      floatingActionButton: AppGradientFab(
        onPressed: () {
          LogMilestoneOverlay.show(context);
        },
        icon: Icon(
          user?.role == UserRole.organization
              ? Icons.campaign_rounded
              : user?.role == UserRole.healthcareProfessional
              ? Icons.edit_note_rounded
              : Icons.add_rounded,
        ),
        label: Text(
          user?.role == UserRole.organization
              ? 'Post Update'
              : user?.role == UserRole.healthcareProfessional
              ? 'Share Update'
              : 'Check In',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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

/// Calm thematic daily watering pill button directly beneath the Gratitude Tree.
class _WaterTreeButton extends ConsumerStatefulWidget {
  final TreeHydration hydration;
  final bool wateredToday;
  final bool isUatOverridden;
  final int effectiveScore;

  const _WaterTreeButton({
    required this.hydration,
    required this.wateredToday,
    required this.isUatOverridden,
    required this.effectiveScore,
  });

  @override
  ConsumerState<_WaterTreeButton> createState() => _WaterTreeButtonState();
}

class _WaterTreeButtonState extends ConsumerState<_WaterTreeButton> {
  bool _isWatering = false;

  Future<void> _handleWater() async {
    if (_isWatering) return;
    HapticFeedback.mediumImpact();

    // Always trigger the sparkling water droplet & ripple animation right away
    ref.read(treeWaterTriggerProvider.notifier).trigger();

    if (widget.isUatOverridden) {
      ref.read(uatTreeHydrationProvider.notifier).state = 'fresh';
      final nextScore = (widget.effectiveScore + 5).clamp(0, 100);
      ref.read(uatGratitudeScoreProvider.notifier).state = nextScore;
      return;
    }

    setState(() => _isWatering = true);
    try {
      await ref.read(authProvider.notifier).waterGratitudeTree();
      ref.invalidate(treeHistoryProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not sync watering right now. Try again shortly.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isWatering = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final waterBlue = isDark
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0284C7);
    final freshGreen = isDark
        ? const Color(0xFF4ADE80)
        : const Color(0xFF16A34A);
    final needsWater =
        !widget.wateredToday || widget.hydration != TreeHydration.fresh;

    if (!needsWater) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: freshGreen.withValues(alpha: isDark ? 0.12 : 0.09),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: freshGreen.withValues(alpha: isDark ? 0.30 : 0.24),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.water_drop_rounded,
              size: 13,
              color: waterBlue,
            ),
            const SizedBox(width: 6),
            Text(
              'Watered today',
              style: theme.textTheme.labelMedium?.copyWith(
                color: freshGreen,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    final isDry = widget.hydration == TreeHydration.dry;
    final label = isDry ? 'Revive Tree' : 'Water Tree';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isWatering ? null : _handleWater,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isDry
                ? waterBlue
                : waterBlue.withValues(alpha: isDark ? 0.16 : 0.11),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: waterBlue.withValues(alpha: isDry ? 1.0 : 0.38),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isWatering)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: isDry ? Colors.white : waterBlue,
                  ),
                )
              else
                Icon(
                  Icons.water_drop_rounded,
                  size: 15,
                  color: isDry ? Colors.white : waterBlue,
                ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isDry ? Colors.white : waterBlue,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Inline UAT-only stage & hydration tester shown under GratitudeTree when UAT Mode is enabled.
/// Never rendered in release/production builds (`uatModeProvider` is forced false in `kReleaseMode`).
class _UatTreeStageControls extends ConsumerWidget {
  final int effectiveScore;
  final int realScore;
  final bool isOverridden;
  final GratitudeTreeStage activeStage;
  final TreeHydration activeHydration;

  const _UatTreeStageControls({
    required this.effectiveScore,
    required this.realScore,
    required this.isOverridden,
    required this.activeStage,
    required this.activeHydration,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: primary.withValues(alpha: isDark ? 0.32 : 0.25),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'UAT TREE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Score $effectiveScore • ${activeHydration.label}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InkWell(
                onTap: () {
                  ref.read(uatGratitudeReplayProvider.notifier).trigger();
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.replay_rounded, size: 14, color: primary),
                      const SizedBox(width: 3),
                      Text(
                        'Replay',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (isOverridden) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: () {
                    ref.read(uatGratitudeScoreProvider.notifier).state = null;
                    ref.read(uatTreeHydrationProvider.notifier).state = null;
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      'Live ($realScore)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // 6 Stage Pills
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: GratitudeTreeStage.values.map((stage) {
              final selected = stage == activeStage;
              return GestureDetector(
                onTap: () {
                  ref.read(selectedTreeDateProvider.notifier).state = null;
                  ref.read(uatGratitudeScoreProvider.notifier).state =
                      stage.sampleScore;
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? primary
                        : primary.withValues(alpha: isDark ? 0.10 : 0.07),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    stage.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected ? theme.colorScheme.onPrimary : primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          // Hydration Pills + Instant Test Water Trigger
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...TreeHydration.values.map((h) {
                final selected = h == activeHydration;
                return GestureDetector(
                  onTap: () {
                    ref.read(selectedTreeDateProvider.notifier).state = null;
                    ref.read(uatTreeHydrationProvider.notifier).state = h.name;
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurface.withValues(
                              alpha: isDark ? 0.08 : 0.06,
                            ),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      h.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: selected
                            ? theme.colorScheme.surface
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                );
              }),
              GestureDetector(
                onTap: () {
                  HapticFeedback.mediumImpact();
                  ref.read(selectedTreeDateProvider.notifier).state = null;
                  ref.read(treeWaterTriggerProvider.notifier).trigger();
                  ref.read(uatTreeHydrationProvider.notifier).state = 'fresh';
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.16 : 0.11),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(
                      color: primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.water_drop_rounded, size: 12, color: primary),
                      const SizedBox(width: 4),
                      Text(
                        'Test Water',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: effectiveScore.clamp(0, 100).toDouble(),
              min: 0,
              max: 100,
              divisions: 20,
              activeColor: primary,
              inactiveColor: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.12 : 0.10,
              ),
              onChanged: (val) {
                ref.read(uatGratitudeScoreProvider.notifier).state = val.round();
              },
            ),
          ),
        ],
      ),
    );
  }
}
