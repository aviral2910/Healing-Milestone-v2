import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';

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
import '../widgets/checkin_content_view.dart';
import '../widgets/create_journey_overlay.dart';
import '../widgets/gratitude_tree.dart';
import '../widgets/log_milestone_overlay.dart';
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

  Future<void> _refreshAll(WidgetRef ref) async {
    ref.invalidate(myJourneysProvider);
    ref.invalidate(myFloatingMilestonesProvider);
    ref.invalidate(allCheckinsProvider);
    ref.invalidate(myTimeCapsulesProvider);
    ref.invalidate(mixViewsProvider);
    ref.invalidate(treeHistoryProvider);
    await ref.read(authProvider.notifier).refreshUser();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    final journeysAsync = ref.watch(myJourneysProvider);
    final floatingMilestonesAsync = ref.watch(myFloatingMilestonesProvider);
    final capsulesAsync = ref.watch(myTimeCapsulesProvider);
    final viewsAsync = ref.watch(mixViewsProvider);

    final isUatMode = ref.watch(uatModeProvider);
    final uatScore = isUatMode ? ref.watch(uatGratitudeScoreProvider) : null;
    final uatHydrationRaw =
        isUatMode ? ref.watch(uatTreeHydrationProvider) : null;
    final replayTrigger =
        isUatMode ? ref.watch(uatGratitudeReplayProvider) : 0;
    final waterTrigger = ref.watch(treeWaterTriggerProvider);

    final user = ref.watch(currentUserProvider);
    final role = user?.role ?? UserRole.member;
    final bool isOrg = role == UserRole.organization;
    final bool isPro = role == UserRole.healthcareProfessional || isOrg;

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

    final journeys = journeysAsync.value ?? const <JourneyModel>[];
    final floatingMilestones =
        floatingMilestonesAsync.value ?? const <JourneyMilestoneModel>[];
    final bool isInitialPathLoading =
        (!journeysAsync.hasValue && journeysAsync.isLoading) ||
        (!floatingMilestonesAsync.hasValue &&
            floatingMilestonesAsync.isLoading);
    final bool isLoadedBoth =
        !isInitialPathLoading &&
        !journeysAsync.hasError &&
        !floatingMilestonesAsync.hasError;
    final bool isFirstTimeUser =
        isLoadedBoth && journeys.isEmpty && floatingMilestones.isEmpty;

    final capsules = capsulesAsync.value ?? const [];
    final lockedCapsulesCount = capsules.where((c) => c.isLocked).length;
    final readyCapsule = capsules
        .where((c) => !c.isLocked && !c.isOpened)
        .firstOrNull;

    final views = viewsAsync.value ?? const <MixView>[];
    final activeSnapshotsCount = views
        .where((v) => !v.expiresAt.isBefore(DateTime.now()))
        .length;

    // 90-day date-wise history strip (realistic demo timeline in UAT, real backend logs in Live)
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
    final int waterStreak = computeTreeWaterStreak(historyItems);
    final int wateredLast90 = historyItems.where((d) => d.watered).length;
    final List<JourneyMilestoneModel> selectedDayMilestones = isViewingPast
        ? floatingMilestones.where((m) {
            final d = m.createdAt.toLocal();
            return d.year == selectedSnapshot.date.year &&
                d.month == selectedSnapshot.date.month &&
                d.day == selectedSnapshot.date.day;
          }).toList()
        : const [];

    void openTreeGuide() {
      HapticFeedback.selectionClick();
      _showTreeGrowthGuideSheet(
        context: context,
        score: todayScore,
        stage: todayStage,
        hydration: todayHydration,
        wateredToday: todayWatered,
        streak: waterStreak,
        wateredLast90: wateredLast90,
        isPro: isPro,
      );
    }

    final String heroHeadline = isViewingPast
        ? '${DateFormat('EEE, MMM d').format(selectedSnapshot.date)} • ${_pastStateLabel(displayedStage, displayedHydration)}'
        : displayedStage.titleFor(displayedHydration);

    // Day-1 self-explanatory cue so brand-new users immediately understand the tree!
    final String heroSubtitle = isViewingPast
        ? '${selectedSnapshot.watered ? 'Watered' : 'Not watered'} • Score $displayedScore'
        : (isFirstTimeUser && !todayWatered && !isUatOverridden)
        ? (isPro
              ? 'Share an update or hold Water to grow your tree.'
              : 'Log a daily check-in or hold Water to grow your tree.')
        : displayedStage.subtitleFor(displayedHydration);

    final String journeysSectionTitle = isPro
        ? 'Care Programs & Journeys'
        : 'My Journeys';
    final String checkinsSectionTitle = isPro
        ? 'Recent Updates'
        : 'Recent Check-Ins';

    return Scaffold(
      body: RefreshIndicator(
        color: primary,
        backgroundColor: theme.colorScheme.surface,
        onRefresh: () => _refreshAll(ref),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            const CommonSliverAppBar(),

            // --- 1. GRATITUDE TREE HERO + FULL-BLEED MEMORY STRIP ---
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4.0),
                child: Column(
                  children: [
                    _GratitudeTreeHero(
                      displayedScore: displayedScore,
                      displayedHydration: displayedHydration,
                      displayedStage: displayedStage,
                      todayScore: todayScore,
                      todayHydration: todayHydration,
                      todayWatered: todayWatered,
                      isUatOverridden: isUatOverridden,
                      isViewingPast: isViewingPast,
                      waterStreak: waterStreak,
                      replayTrigger: replayTrigger,
                      waterTrigger: waterTrigger,
                      heroHeadline: heroHeadline,
                      heroSubtitle: heroSubtitle,
                      onOpenGuide: openTreeGuide,
                      onBackToToday: () {
                        HapticFeedback.selectionClick();
                        ref.read(selectedTreeDateProvider.notifier).state =
                            null;
                      },
                    ),
                    const SizedBox(height: 14),

                    // Full-bleed scrollable date-wise Tree Memory Strip (or 7-day forward week on Day 1)
                    TreeHistoryStrip(
                      items: historyItems,
                      selectedIsoDate: selectedSnapshot.isoDate,
                      onSelectDay: (day) {
                        ref.read(selectedTreeDateProvider.notifier).state =
                            day.isToday ? null : day.isoDate;
                      },
                    ),

                    if (selectedDayMilestones.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                        child: _PastDayMemoryChip(
                          milestone: selectedDayMilestones.first,
                          extraCount: selectedDayMilestones.length - 1,
                          isDark: isDark,
                          onTap: () => CheckInReaderSheet.show(
                            context,
                            milestone: selectedDayMilestones.first,
                          ),
                        ),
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

                          // Slim celebratory pill ONLY when a Time Capsule is unlocked & ready right now
                          if (readyCapsule != null) ...[
                            const SizedBox(height: 14),
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  context.push('/time-capsules-vault');
                                },
                                borderRadius: BorderRadius.circular(18),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(
                                      alpha: isDark ? 0.14 : 0.10,
                                    ),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: primary.withValues(alpha: 0.42),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 17,
                                        color: primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'A Time Capsule is ready to open',
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                color: primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],

                          // --- 2. DAY-1 GUIDED STARTER ACTIONS (Clean, flat, un-nested; auto-hides once active) ---
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (isInitialPathLoading)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20.0, 22.0, 20.0, 4.0),
                  child: _MyPathContentShimmer(isDark: isDark),
                ),
              )
            else if (isFirstTimeUser)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20.0, 20.0, 20.0, 0),
                  child: _FirstTimeGuideCard(
                    isDark: isDark,
                    role: role,
                    onCheckIn: () => LogMilestoneOverlay.show(context),
                    onStartJourney: () => CreateJourneyOverlay.show(context),
                  ),
                ),
              )
            // --- 3. MY JOURNEYS (Daily habit first — right below Tree Strip!) ---
            else ...[
              SliverToBoxAdapter(
                child: _SectionHeader(
                  title: journeysSectionTitle,
                  count: journeys.isNotEmpty ? journeys.length : null,
                  completedCount: journeys
                      .where((j) => j.status == JourneyStatus.completed)
                      .length,
                  onAdd: () => CreateJourneyOverlay.show(context),
                ),
              ),
              SliverToBoxAdapter(
                child: journeysAsync.when(
                  data: (list) {
                    if (list.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: _CompactStartJourneyBanner(
                          isDark: isDark,
                          isPro: isPro,
                          onTap: () => CreateJourneyOverlay.show(context),
                        ),
                      );
                    }
                    return SizedBox(
                      height: 172,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20.0,
                          vertical: 4.0,
                        ),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, index) => _buildJourneyCard(
                          context: context,
                          ref: ref,
                          theme: theme,
                          isDark: isDark,
                          journey: list[index],
                        ),
                      ),
                    );
                  },
                  loading: () => _JourneysRowShimmer(isDark: isDark),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'Could not load journeys',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),

              // --- 4. COMPACT LATEST CHECK-IN PREVIEW CARD (Opens dedicated AllCheckinsScreen!) ---
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20.0, 24.0, 14.0, 10.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        checkinsSectionTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                      if (floatingMilestones.isNotEmpty)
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
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'View All',
                                style: TextStyle(
                                  color: primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 17,
                                color: primary,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: floatingMilestonesAsync.when(
                    data: (allMilestones) {
                      if (allMilestones.isEmpty) {
                        return _CompactEmptyCheckInBanner(
                          isDark: isDark,
                          role: role,
                          onTap: () => LogMilestoneOverlay.show(context),
                        );
                      }
                      return _LatestCheckInCard(
                        latest: allMilestones.first,
                        totalLoaded: allMilestones.length,
                        isDark: isDark,
                        isPro: isPro,
                        onOpenAll: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AllCheckinsScreen(),
                            ),
                          );
                        },
                      );
                    },
                    loading: () => _CheckInCardShimmer(isDark: isDark),
                    error: (err, _) => Text(
                      'Could not load check-ins',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],

            // --- 5. CARE TOOLS SECTION (Medical Vault hero -> Time Capsule + Connect -> Share) ---
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: isPro ? 'Practice & Care Tools' : 'Care Tools',
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20.0, 0, 20.0, 114.0),
                child: Column(
                  children: [
                    _MedicalVaultHeroCard(
                      isDark: isDark,
                      isPro: isPro,
                      onTap: () => context.push('/medical-vault'),
                    ),
                    const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _UtilityTile(
                              title: 'Time Capsule',
                              subtitle: readyCapsule != null
                                  ? 'Ready to open!'
                                  : lockedCapsulesCount > 0
                                  ? '$lockedCapsulesCount sealed ${lockedCapsulesCount == 1 ? 'capsule' : 'capsules'}'
                                  : 'Letters for future self',
                              icon: readyCapsule != null
                                  ? Icons.lock_open_rounded
                                  : Icons.hourglass_top_rounded,
                              isDark: isDark,
                              highlight: readyCapsule != null,
                              onTap: () => context.push('/time-capsules-vault'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _UtilityTile(
                              title: isPro
                                  ? 'Patient Connect'
                                  : 'Care Connect',
                              subtitle: isPro
                                  ? 'Care roster & QR'
                                  : 'Doctors & circle',
                              icon: Icons.qr_code_scanner_rounded,
                              isDark: isDark,
                              onTap: () => context.push('/connect'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _DoctorShareCard(
                      isDark: isDark,
                      isPro: isPro,
                      totalCount: views.length,
                      activeCount: activeSnapshotsCount,
                      onTap: () => _showDoctorShareSheet(
                        context: context,
                        isPro: isPro,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: AppGradientFab(
        onPressed: () {
          LogMilestoneOverlay.show(context);
        },
        icon: Icon(
          role == UserRole.organization
              ? Icons.campaign_rounded
              : role == UserRole.healthcareProfessional
              ? Icons.edit_note_rounded
              : Icons.add_rounded,
        ),
        label: Text(
          role == UserRole.organization
              ? 'Post Update'
              : role == UserRole.healthcareProfessional
              ? 'Share Update'
              : 'Check In',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
    final bool isCompleted = journey.status == JourneyStatus.completed;
    final surface = theme.colorScheme.surface;
    final topTint = Color.alphaBlend(
      primary.withValues(
        alpha: isCompleted ? (isDark ? 0.10 : 0.06) : (isDark ? 0.05 : 0.03),
      ),
      surface,
    );
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    final String? primaryCategory = journey.categories.isNotEmpty
        ? journey.categories.first.trim()
        : null;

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
        width: 158,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [topTint, surface],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: primary.withValues(
              alpha: isCompleted
                  ? (isDark ? 0.36 : 0.28)
                  : (isDark ? 0.18 : 0.14),
            ),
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: Stack(
            children: [
              // Whisper-subtle keepsake watermark in bottom-right for completed journeys
              if (isCompleted)
                Positioned(
                  right: -14,
                  bottom: -14,
                  child: IgnorePointer(
                    child: Icon(
                      Icons.verified_outlined,
                      size: 74,
                      color: primary.withValues(alpha: isDark ? 0.065 : 0.055),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 14, 12, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Clean 2-element top row: thematic icon (+ seal dot when completed) & menu
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: primary.withValues(
                                  alpha: isCompleted
                                      ? (isDark ? 0.16 : 0.12)
                                      : (isDark ? 0.12 : 0.08),
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                _journeyIcon(journey),
                                color: primary,
                                size: 18,
                              ),
                            ),
                            if (isCompleted)
                              Positioned(
                                right: -4,
                                bottom: -4,
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: topTint,
                                      width: 1.8,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 10,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Theme(
                          data: Theme.of(context).copyWith(
                            splashColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                          ),
                          child: PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            tooltip: 'Journey options',
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: 6,
                                top: 4,
                                bottom: 4,
                              ),
                              child: Icon(
                                Icons.more_vert_rounded,
                                size: 18,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.72),
                              ),
                            ),
                            onSelected: (value) async {
                              if (value == 'edit') {
                                CreateJourneyOverlay.show(
                                  context,
                                  journey: journey,
                                );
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
                                        onPressed: () =>
                                            Navigator.pop(context, true),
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
                                    ref.invalidate(
                                      myFloatingMilestonesProvider,
                                    );
                                    ref.invalidate(
                                      recommendedMilestonesProvider,
                                    );
                                    ref.invalidate(
                                      followingMilestonesProvider,
                                    );
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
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
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Editorial Title
                    Expanded(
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

                    // Clean hairline footer divider + calm status/metadata
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Divider(height: 14, thickness: 0.75, color: hairline),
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
                              if (primaryCategory != null &&
                                  primaryCategory.isNotEmpty) ...[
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
                                    primaryCategory,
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
                          Row(
                            children: [
                              Icon(
                                _visibilityIcon(journey.visibility),
                                size: 12,
                                color: primary.withValues(alpha: 0.8),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  primaryCategory != null &&
                                          primaryCategory.isNotEmpty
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDoctorShareSheet({
    required BuildContext context,
    required bool isPro,
  }) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final theme = Theme.of(ctx);
            final isDark = theme.brightness == Brightness.dark;
            final primary = theme.colorScheme.primary;
            final viewsAsync = sheetRef.watch(mixViewsProvider);
            final views = viewsAsync.value ?? const <MixView>[];

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.78,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border(
                  top: BorderSide(
                    color: theme.dividerColor.withValues(alpha: 0.22),
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag handle + Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.4,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Text(
                                isPro ? 'Share Links' : 'Doctor Share',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (views.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${views.length}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: primary,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                              const Spacer(),
                              IconButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                icon: const Icon(Icons.close_rounded, size: 22),
                              ),
                            ],
                          ),
                          Text(
                            'Temporary links combining your medical reports & healing journeys for a doctor visit.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: theme.dividerColor.withValues(alpha: 0.16),
                    ),

                    // Snapshot list or friendly empty state
                    Flexible(
                      child: viewsAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.symmetric(vertical: 36),
                          child: Center(child: AppLoader.small()),
                        ),
                        error: (_, __) => Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              'Could not load share links.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        data: (items) {
                          if (items.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                28,
                                24,
                                24,
                              ),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: primary.withValues(
                                          alpha: isDark ? 0.13 : 0.09,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.ios_share_rounded,
                                        color: primary,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'No share links yet',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Create a time-limited snapshot link before your next appointment.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }

                          return ListView.separated(
                            shrinkWrap: true,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              final view = items[index];
                              return _buildSnapshotSheetTile(
                                context: ctx,
                                theme: theme,
                                isDark: isDark,
                                view: view,
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  context.push(
                                    '/health-snapshot/view/${view.id}',
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),

                    // Pinned primary CTA to create a new share link
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            context.push('/health-snapshot/create');
                          },
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: const Text(
                            'Create New Share Link',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSnapshotSheetTile({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required MixView view,
    required VoidCallback onTap,
  }) {
    final primary = theme.colorScheme.primary;
    final bool isExpired = view.expiresAt.isBefore(DateTime.now());
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isExpired ? hairline : primary.withValues(alpha: 0.30),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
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
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      view.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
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
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sleek 1-card latest Check-In preview — keeps My Path short & scannable,
/// tapping opens the full dedicated AllCheckinsScreen timeline.
class _LatestCheckInCard extends StatelessWidget {
  final JourneyMilestoneModel latest;
  final int totalLoaded;
  final bool isDark;
  final bool isPro;
  final VoidCallback onOpenAll;

  const _LatestCheckInCard({
    required this.latest,
    required this.totalLoaded,
    required this.isDark,
    required this.isPro,
    required this.onOpenAll,
  });

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    final bool hasProTag = latest.professionalTag != null;
    final String badgeText = hasProTag
        ? latest.professionalTag!.displayName.toUpperCase()
        : (latest.emotionStatus?.displayName.toUpperCase() ?? 'CHECK-IN');
    final Color badgeColor = hasProTag
        ? primary
        : (latest.emotionStatus?.category.color ?? primary);

    final bool hasText = latest.content?.trim().isNotEmpty == true;
    final bool hasAudio = latest.audioUrl?.isNotEmpty == true;
    final sections = parseStructuredCheckIn(latest.content);
    final ClinicalSection? firstSection = sections.isNotEmpty
        ? sections.first
        : null;
    final ClinicalSection? takeawaySection = sections
        .where((s) => s.isHighlight)
        .firstOrNull;
    final String previewText = hasText
        ? latest.content!.trim()
        : (hasAudio ? 'Voice note recorded' : 'Mood check-in logged');

    final String countLabel = totalLoaded >= 10
        ? '10+ ${isPro ? 'updates' : 'check-ins'}'
        : '$totalLoaded ${totalLoaded == 1 ? (isPro ? 'update' : 'check-in') : (isPro ? 'updates' : 'check-ins')}';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onOpenAll();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: hairline, width: 1),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: latest mood/tag badge + audio indicator + date
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badgeText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: badgeColor,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                  if (hasAudio) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.graphic_eq_rounded,
                      size: 15,
                      color: primary,
                    ),
                  ],
                  const Spacer(),
                  Text(
                    _formatDate(latest.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Clean structured clinical preview OR 2-line plain preview
              if (firstSection != null) ...[
                Text(
                  firstSection.heading.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  firstSection.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface,
                    height: 1.45,
                  ),
                ),
                if (takeawaySection != null &&
                    takeawaySection != firstSection) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          takeawaySection.heading.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: primary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            fontSize: 9.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          takeawaySection.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ] else
                Text(
                  previewText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface,
                    height: 1.45,
                  ),
                ),
              const SizedBox(height: 12),
              Divider(height: 1, color: hairline),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 15,
                    color: primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$countLabel · Open full timeline',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hero card for Medical Vault at the top of Care Tools / Practice & Care Tools.
class _MedicalVaultHeroCard extends StatelessWidget {
  final bool isDark;
  final bool isPro;
  final VoidCallback onTap;

  const _MedicalVaultHeroCard({
    required this.isDark,
    required this.isPro,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;

    final Color gradientStart = Color.alphaBlend(
      primary.withValues(alpha: isDark ? 0.14 : 0.08),
      surface,
    );
    final Color gradientEnd = Color.alphaBlend(
      primary.withValues(alpha: isDark ? 0.03 : 0.015),
      surface,
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [gradientStart, gradientEnd],
        ),
        border: Border.all(
          color: primary.withValues(alpha: isDark ? 0.30 : 0.24),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? primary.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.045),
            blurRadius: 16,
            spreadRadius: -4,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            splashColor: primary.withValues(alpha: 0.10),
            highlightColor: primary.withValues(alpha: 0.05),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: primary.withValues(
                            alpha: isDark ? 0.14 : 0.10,
                          ),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          'HEALTH RECORDS',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            fontSize: 10.5,
                            color: primary,
                          ),
                        ),
                      ),
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: primary.withValues(
                            alpha: isDark ? 0.15 : 0.11,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.medical_information_outlined,
                          color: primary,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Medical Vault',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: theme.colorScheme.onSurface,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          isPro
                              ? 'Organize lab reports, records & biomarker trends.'
                              : 'Store lab reports, prescriptions & track biomarkers.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: primary.withValues(alpha: 0.85),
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

/// Spacious vertical matte bento tile — icon on top, full width for title & subtitle.
class _UtilityTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isDark;
  final bool highlight;
  final VoidCallback onTap;

  const _UtilityTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isDark,
    this.highlight = false,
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
        color: highlight
            ? Color.alphaBlend(
                primary.withValues(alpha: isDark ? 0.10 : 0.06),
                theme.colorScheme.surface,
              )
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlight
              ? primary.withValues(alpha: isDark ? 0.42 : 0.34)
              : hairline,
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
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

/// Full-width Doctor Share card directly beneath the 2-column bento row.
/// Always gives created & new snapshots one consistent home.
class _DoctorShareCard extends StatelessWidget {
  final bool isDark;
  final bool isPro;
  final int totalCount;
  final int activeCount;
  final VoidCallback onTap;

  const _DoctorShareCard({
    required this.isDark,
    required this.isPro,
    required this.totalCount,
    required this.activeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    final String subtitle = activeCount > 0
        ? '$activeCount active ${activeCount == 1 ? 'link' : 'links'} · Tap to view or create'
        : totalCount > 0
        ? '$totalCount past ${totalCount == 1 ? 'link' : 'links'} · Tap to view or create'
        : 'Send a temporary report & journey link to a doctor';

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: activeCount > 0
              ? primary.withValues(alpha: isDark ? 0.30 : 0.24)
              : hairline,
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            splashColor: primary.withValues(alpha: 0.08),
            highlightColor: primary.withValues(alpha: 0.04),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: primary.withValues(
                            alpha: isDark ? 0.12 : 0.09,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.ios_share_rounded,
                          color: primary,
                          size: 18,
                        ),
                      ),
                      if (activeCount > 0)
                        Positioned(
                          right: -1,
                          top: -1,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPro ? 'Share Links' : 'Doctor Share',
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
                            color: activeCount > 0
                                ? primary
                                : theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                            fontWeight: activeCount > 0
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (totalCount > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$totalCount',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.6,
                    ),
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

/// Day-1 FTUX guide card inside a cohesive rounded container with clear
/// title-vs-muted-subtitle contrast. Auto-hides once user has activity.
class _FirstTimeGuideCard extends StatelessWidget {
  final bool isDark;
  final UserRole role;
  final VoidCallback onCheckIn;
  final VoidCallback onStartJourney;

  const _FirstTimeGuideCard({
    required this.isDark,
    required this.role,
    required this.onCheckIn,
    required this.onStartJourney,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final bool isOrg = role == UserRole.organization;
    final bool isDoctor = role == UserRole.healthcareProfessional;

    final String eyebrow = isOrg
        ? 'START GUIDING'
        : isDoctor
        ? 'START SHARING'
        : 'START YOUR PATH';
    final String headline = isOrg
        ? 'Two simple ways to guide'
        : isDoctor
        ? 'Two simple ways to share'
        : 'Two simple ways to begin';

    final String firstTitle = isOrg
        ? 'Post a Community Update'
        : isDoctor
        ? 'Share a Clinical Update'
        : 'Log a Quick Check-In';
    final String firstSub = isOrg
        ? 'Camps, announcements & tips'
        : isDoctor
        ? 'Health tip, protocol or case study'
        : '10-sec mood log · waters tree';

    final String secondTitle = (isDoctor || isOrg)
        ? 'Create a Care Journey'
        : 'Start a Healing Journey';
    final String secondSub = (isDoctor || isOrg)
        ? 'Group updates by health topic'
        : 'Track Sleep, Rehab, or Anxiety';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: primary.withValues(alpha: isDark ? 0.24 : 0.20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            eyebrow,
            style: theme.textTheme.labelSmall?.copyWith(
              color: primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            headline,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          _GuideActionRow(
            icon: isOrg
                ? Icons.campaign_rounded
                : isDoctor
                ? Icons.edit_note_rounded
                : Icons.water_drop_rounded,
            title: firstTitle,
            subtitle: firstSub,
            emphasized: true,
            isDark: isDark,
            onTap: onCheckIn,
          ),
          const SizedBox(height: 10),
          _GuideActionRow(
            icon: Icons.folder_outlined,
            title: secondTitle,
            subtitle: secondSub,
            emphasized: false,
            isDark: isDark,
            onTap: onStartJourney,
          ),
        ],
      ),
    );
  }
}

class _GuideActionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool emphasized;
  final bool isDark;
  final VoidCallback onTap;

  const _GuideActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.emphasized,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          decoration: BoxDecoration(
            color: emphasized
                ? Color.alphaBlend(
                    primary.withValues(alpha: isDark ? 0.12 : 0.08),
                    theme.colorScheme.surface,
                  )
                : isDark
                ? theme.scaffoldBackgroundColor.withValues(alpha: 0.55)
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: emphasized
                  ? primary.withValues(alpha: isDark ? 0.36 : 0.28)
                  : hairline,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: emphasized
                      ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                      : theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: emphasized
                      ? primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: emphasized
                            ? primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: emphasized
                    ? primary
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactStartJourneyBanner extends StatelessWidget {
  final bool isDark;
  final bool isPro;
  final VoidCallback onTap;

  const _CompactStartJourneyBanner({
    required this.isDark,
    required this.isPro,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.add_rounded, color: primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPro ? 'Start a Care Journey' : 'Start a Journey',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isPro
                          ? 'Group updates around one care topic'
                          : 'Organize check-ins around a goal like Sleep or Recovery',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactEmptyCheckInBanner extends StatelessWidget {
  final bool isDark;
  final UserRole role;
  final VoidCallback onTap;

  const _CompactEmptyCheckInBanner({
    required this.isDark,
    required this.role,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final bool isPro =
        role == UserRole.healthcareProfessional ||
        role == UserRole.organization;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  isPro ? Icons.edit_note_rounded : Icons.water_drop_rounded,
                  color: primary,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPro ? 'No standalone updates yet' : 'No quick check-ins yet',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isPro
                          ? 'Tap here to share a quick update with your readers.'
                          : 'Tap here to log how you feel today.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int? count;
  final int completedCount;
  final VoidCallback? onAdd;

  const _SectionHeader({
    required this.title,
    this.count,
    this.completedCount = 0,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20.0, 24.0, 20.0, 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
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
                if (completedCount > 0) ...[
                  const SizedBox(width: 6),
                  Text(
                    '·  $completedCount completed',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: primary.withValues(alpha: isDark ? 0.92 : 0.88),
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onAdd != null) ...[
            const SizedBox(width: 8),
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
        ],
      ),
    );
  }
}

/// Interactive Gratitude Tree Hero uniting:
/// - Press-and-Hold "Pour" Ritual (works on both the pill button & holding the tree itself)
/// - Living Canopy tap/brush rustle with localized petals & calm rotating whispers
class _GratitudeTreeHero extends ConsumerStatefulWidget {
  final int displayedScore;
  final TreeHydration displayedHydration;
  final GratitudeTreeStage displayedStage;
  final int todayScore;
  final TreeHydration todayHydration;
  final bool todayWatered;
  final bool isUatOverridden;
  final bool isViewingPast;
  final int waterStreak;
  final int replayTrigger;
  final int waterTrigger;
  final String heroHeadline;
  final String heroSubtitle;
  final VoidCallback onOpenGuide;
  final VoidCallback onBackToToday;

  const _GratitudeTreeHero({
    required this.displayedScore,
    required this.displayedHydration,
    required this.displayedStage,
    required this.todayScore,
    required this.todayHydration,
    required this.todayWatered,
    required this.isUatOverridden,
    required this.isViewingPast,
    required this.waterStreak,
    required this.replayTrigger,
    required this.waterTrigger,
    required this.heroHeadline,
    required this.heroSubtitle,
    required this.onOpenGuide,
    required this.onBackToToday,
  });

  @override
  ConsumerState<_GratitudeTreeHero> createState() => _GratitudeTreeHeroState();
}

class _GratitudeTreeHeroState extends ConsumerState<_GratitudeTreeHero>
    with SingleTickerProviderStateMixin {
  static const List<double> _hapticMarks = [0.22, 0.42, 0.56, 0.70, 0.84, 0.94];

  static const List<String> _freshWhispers = [
    'Every small step is taking root.',
    'Even quiet days count as healing.',
    'Your roots run deeper than today.',
    'Slow growth is still real growth.',
    'Breathe in — you showed up today.',
    'Kindness to yourself waters everything.',
    'Notice one gentle thing from today.',
  ];

  static const List<String> _thirstyWhispers = [
    'Hold the tree or button to pour water.',
    'A quiet moment of care keeps the canopy lush.',
  ];

  static const List<String> _dryWhispers = [
    'Rested branches are always ready to bloom again.',
    'Hold to revive — watch the green return.',
  ];

  late final AnimationController _pourController;
  Timer? _whisperTimer;

  String? _activeWhisper;
  bool _whisperAccent = false;
  int _whisperIndex = math.Random().nextInt(_freshWhispers.length);
  int _nextHapticIdx = 0;
  bool _isPourHeld = false;
  bool _pourCompleted = false;
  bool _isSyncingWater = false;
  int _rewardTrigger = 0;
  int _nudgeTrigger = 0;

  bool get _needsWater =>
      !widget.isViewingPast &&
      (!widget.todayWatered || widget.todayHydration != TreeHydration.fresh);

  @override
  void initState() {
    super.initState();
    _pourController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
      reverseDuration: const Duration(milliseconds: 460),
    )
      ..addListener(_handlePourTick)
      ..addStatusListener(_handlePourStatus);
  }

  @override
  void didUpdateWidget(covariant _GratitudeTreeHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.isViewingPast && !oldWidget.isViewingPast) ||
        (!_needsWater && _isPourHeld)) {
      _cancelActivePourSilently();
    }
  }

  void _cancelActivePourSilently() {
    _isPourHeld = false;
    _pourCompleted = false;
    if (_pourController.value > 0.0) {
      _pourController.reverse();
    }
  }

  void _handlePourTick() {
    if (!_isPourHeld || _pourCompleted) return;
    final val = _pourController.value;
    while (_nextHapticIdx < _hapticMarks.length &&
        val >= _hapticMarks[_nextHapticIdx]) {
      _nextHapticIdx++;
      HapticFeedback.selectionClick();
    }
  }

  void _handlePourStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_pourCompleted) {
      _pourCompleted = true;
      _isPourHeld = false;
      HapticFeedback.heavyImpact();
      _completeWatering();
    }
  }

  void _startPourHold({bool fromTree = false}) {
    if (!_needsWater || _isSyncingWater || _pourCompleted) return;
    _whisperTimer?.cancel();
    if (_activeWhisper != null) {
      setState(() => _activeWhisper = null);
    }
    _isPourHeld = true;
    _nextHapticIdx = 0;
    if (fromTree && _pourController.value < 0.26) {
      _pourController.value = 0.26;
      // Advance haptic index past the head-start mark
      while (_nextHapticIdx < _hapticMarks.length &&
          _hapticMarks[_nextHapticIdx] <= 0.26) {
        _nextHapticIdx++;
      }
    }
    HapticFeedback.lightImpact();
    _pourController.forward();
  }

  void _endPourHold() {
    if (!_isPourHeld) return;
    _isPourHeld = false;
    if (_pourCompleted) return;

    final held = _pourController.value;
    _pourController.reverse();

    if (held > 0.0 && held < 0.98) {
      if (held < 0.25) {
        setState(() => _nudgeTrigger++);
        _showWhisper(
          'Hold a moment to gather rain clouds',
          accent: true,
          duration: const Duration(milliseconds: 2500),
        );
      } else {
        _showWhisper(
          'Keep holding to let the rain fall',
          accent: true,
          duration: const Duration(milliseconds: 2400),
        );
      }
    }
  }

  Future<void> _completeWatering() async {
    final wasDry = widget.todayHydration == TreeHydration.dry;

    if (widget.isUatOverridden) {
      setState(() => _rewardTrigger++);
      ref.read(treeWaterTriggerProvider.notifier).trigger();
      _showWhisper(
        wasDry
            ? 'Your tree is coming back to life.'
            : 'Nourished — +5 gratitude rooted today.',
        accent: true,
        duration: const Duration(milliseconds: 3600),
      );
      ref.read(uatTreeHydrationProvider.notifier).state = 'fresh';
      final nextScore = (widget.todayScore + 5).clamp(0, 100);
      ref.read(uatGratitudeScoreProvider.notifier).state = nextScore;
      await Future<void>.delayed(const Duration(milliseconds: 220));
      if (mounted) {
        _pourController.value = 0.0;
        _pourCompleted = false;
      }
      return;
    }

    setState(() => _isSyncingWater = true);
    try {
      final result = await ref.read(authProvider.notifier).waterGratitudeTree();
      if (result == null) {
        throw StateError('Empty response from water-tree');
      }
      ref.invalidate(treeHistoryProvider);
      if (mounted) {
        final awarded = (result['pointsAwarded'] as num?)?.toInt() ?? 5;
        setState(() => _rewardTrigger++);
        ref.read(treeWaterTriggerProvider.notifier).trigger();
        _showWhisper(
          wasDry
              ? 'Your tree is coming back to life.'
              : awarded > 0
              ? 'Nourished — +$awarded gratitude rooted today.'
              : 'Watered — your tree is refreshed today.',
          accent: true,
          duration: const Duration(milliseconds: 3600),
        );
      }
    } catch (_) {
      if (mounted) {
        _whisperTimer?.cancel();
        setState(() => _activeWhisper = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not sync watering right now. Try again shortly.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        _pourController.value = 0.0;
        setState(() {
          _isSyncingWater = false;
          _pourCompleted = false;
        });
      }
    }
  }

  void _showWhisper(
    String text, {
    bool accent = false,
    Duration duration = const Duration(milliseconds: 3200),
  }) {
    _whisperTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _activeWhisper = text;
      _whisperAccent = accent;
    });
    _whisperTimer = Timer(duration, () {
      if (mounted) {
        setState(() => _activeWhisper = null);
      }
    });
  }

  void _handleCanopyInteract() {
    if (widget.isViewingPast) return;
    final List<String> pool = widget.displayedHydration == TreeHydration.dry
        ? _dryWhispers
        : widget.displayedHydration == TreeHydration.thirsty
        ? _thirstyWhispers
        : _freshWhispers;
    final text = pool[_whisperIndex % pool.length];
    _whisperIndex++;
    _showWhisper(text);
  }

  void _handleWateredTodayTap() {
    HapticFeedback.selectionClick();
    setState(() => _nudgeTrigger++);
    _showWhisper(
      'Watered today — tap or brush the leaves anytime.',
      duration: const Duration(milliseconds: 2800),
    );
  }

  @override
  void dispose() {
    _whisperTimer?.cancel();
    _pourController.removeListener(_handlePourTick);
    _pourController.removeStatusListener(_handlePourStatus);
    _pourController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final waterBlue = isDark
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0284C7);

    final String subtitleText = _activeWhisper ?? widget.heroSubtitle;
    final Color subtitleColor = _activeWhisper != null
        ? (_whisperAccent
              ? waterBlue
              : theme.colorScheme.onSurface.withValues(alpha: 0.86))
        : theme.colorScheme.onSurfaceVariant;

    return Column(
      children: [
        GratitudeTree(
          gratitudeScore: widget.displayedScore,
          hydration: widget.displayedHydration,
          replayTrigger: widget.replayTrigger,
          waterTrigger: widget.waterTrigger,
          size: 256.0,
          pourProgress: _pourController,
          canHoldToPour: _needsWater && !_isSyncingWater,
          onPourHoldStart: () => _startPourHold(fromTree: true),
          onPourHoldEnd: _endPourHold,
          onCanopyInteract: _handleCanopyInteract,
          rewardTrigger: _rewardTrigger,
          nudgeTrigger: _nudgeTrigger,
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Column(
            children: [
              Text(
                widget.heroHeadline,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.14),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: Text(
                  subtitleText,
                  key: ValueKey<String>(subtitleText),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: subtitleColor,
                    fontWeight: _activeWhisper != null
                        ? FontWeight.w500
                        : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(height: 11),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _TreeStagePill(
                    stage: widget.displayedStage,
                    score: widget.displayedScore,
                    streak: widget.isViewingPast ? 0 : widget.waterStreak,
                    isDark: isDark,
                    onTap: widget.onOpenGuide,
                  ),
                  if (widget.isViewingPast)
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: widget.onBackToToday,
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
                                style: theme.textTheme.labelMedium?.copyWith(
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
                    _HoldToWaterButton(
                      hydration: widget.todayHydration,
                      needsWater: _needsWater,
                      isSyncing: _isSyncingWater,
                      pourProgress: _pourController,
                      onHoldStart: _startPourHold,
                      onHoldEnd: _endPourHold,
                      onWateredTodayTap: _handleWateredTodayTap,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tactile press-and-hold "Pour" pill button beneath the Gratitude Tree.
/// Sweeps with a luminous sky-blue liquid wave as you hold and releases a dew shimmer
/// if tapped after today's watering is complete.
class _HoldToWaterButton extends StatefulWidget {
  final TreeHydration hydration;
  final bool needsWater;
  final bool isSyncing;
  final Animation<double> pourProgress;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;
  final VoidCallback onWateredTodayTap;

  const _HoldToWaterButton({
    required this.hydration,
    required this.needsWater,
    required this.isSyncing,
    required this.pourProgress,
    required this.onHoldStart,
    required this.onHoldEnd,
    required this.onWateredTodayTap,
  });

  @override
  State<_HoldToWaterButton> createState() => _HoldToWaterButtonState();
}

class _HoldToWaterButtonState extends State<_HoldToWaterButton> {
  int? _activePointer;
  Offset? _downPosition;

  @override
  void didUpdateWidget(covariant _HoldToWaterButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.needsWater || widget.isSyncing) {
      _activePointer = null;
      _downPosition = null;
    }
  }

  void _releasePointer() {
    if (_activePointer == null) return;
    _activePointer = null;
    _downPosition = null;
    widget.onHoldEnd();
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

    if (!widget.needsWater && !widget.isSyncing) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onWateredTodayTap,
          borderRadius: BorderRadius.circular(100),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6.5),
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
                Icon(Icons.water_drop_rounded, size: 13, color: waterBlue),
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
          ),
        ),
      );
    }

    final isDry = widget.hydration == TreeHydration.dry;
    final idleLabel = isDry ? 'Hold to Revive' : 'Hold to Water';

    return AnimatedBuilder(
      animation: widget.pourProgress,
      builder: (context, _) {
        final p = widget.pourProgress.value.clamp(0.0, 1.0);
        final bool isPouring = p > 0.02;
        final bool isGathering = isPouring && p < 0.36;
        final Color fgColor = (p > 0.42 || widget.isSyncing)
            ? Colors.white
            : waterBlue;
        final String label = widget.isSyncing
            ? 'Nourishing…'
            : isGathering
            ? 'Gathering…'
            : isPouring
            ? 'Raining…'
            : idleLabel;
        final IconData activeIcon = isGathering
            ? Icons.cloud_rounded
            : Icons.water_drop_rounded;

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: widget.isSyncing
              ? null
              : (event) {
                  if (_activePointer != null) return;
                  _activePointer = event.pointer;
                  _downPosition = event.position;
                  widget.onHoldStart();
                },
          onPointerMove: (event) {
            if (event.pointer != _activePointer || _downPosition == null) {
              return;
            }
            // Allow comfortable thumb jitter while holding without cancelling;
            // only cancel if user clearly drags away (>44px) to scroll.
            if ((event.position - _downPosition!).distance > 44.0) {
              _releasePointer();
            }
          },
          onPointerUp: (event) {
            if (event.pointer == _activePointer) {
              _releasePointer();
            }
          },
          onPointerCancel: (event) {
            if (event.pointer == _activePointer) {
              _releasePointer();
            }
          },
          child: AnimatedScale(
            scale: isPouring ? 0.965 : 1.0,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(100),
                boxShadow: isPouring || isDry
                    ? [
                        BoxShadow(
                          color: waterBlue.withValues(
                            alpha: isPouring
                                ? (0.22 + p * 0.22)
                                : (isDark ? 0.16 : 0.12),
                          ),
                          blurRadius: isPouring ? 14 : 8,
                          spreadRadius: isPouring ? 1 : 0,
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Base capsule
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: waterBlue.withValues(
                            alpha: isDry
                                ? (isDark ? 0.24 : 0.16)
                                : (isDark ? 0.15 : 0.10),
                          ),
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                    ),
                    // Sweeping luminous liquid fill
                    if (p > 0.0 || widget.isSyncing)
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: widget.isSyncing ? 1.0 : p,
                            heightFactor: 1.0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isDark
                                      ? const [
                                          Color(0xFF0284C7),
                                          Color(0xFF38BDF8),
                                          Color(0xFF7DD3FC),
                                        ]
                                      : const [
                                          Color(0xFF0369A1),
                                          Color(0xFF0284C7),
                                          Color(0xFF38BDF8),
                                        ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // Border overlay so edge stays crisp above liquid fill
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(
                            color: waterBlue.withValues(
                              alpha: isDry || isPouring ? 0.85 : 0.42,
                            ),
                            width: isDry ? 1.25 : 1.0,
                          ),
                        ),
                      ),
                    ),
                    // Foreground icon & label (keeps stable pill width across state swaps)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 8,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Invisible width anchor so pill never jitters when text changes
                          Opacity(
                            opacity: 0.0,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(width: 15),
                                const SizedBox(width: 6),
                                Text(
                                  idleLabel,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.isSyncing)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              else
                                Icon(
                                  activeIcon,
                                  size: 15,
                                  color: fgColor,
                                ),
                              const SizedBox(width: 6),
                              Text(
                                label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: fgColor,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.1,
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
          ),
        );
      },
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

/// Quiet tappable pill beside Water Tree showing current stage, progress to next
/// milestone, and active watering streak. Opens the Tree Growth Guide sheet.
class _TreeStagePill extends StatelessWidget {
  final GratitudeTreeStage stage;
  final int score;
  final int streak;
  final bool isDark;
  final VoidCallback onTap;

  const _TreeStagePill({
    required this.stage,
    required this.score,
    required this.streak,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final nextCap = stage.nextThreshold;
    final progressText = nextCap != null ? '$score/$nextCap' : '$score';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.13 : 0.10,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                stage == GratitudeTreeStage.fullBloom
                    ? Icons.local_florist_rounded
                    : Icons.eco_rounded,
                size: 14,
                color: primary,
              ),
              const SizedBox(width: 6),
              Text(
                stage.label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '· $progressText',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (streak >= 2) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 13,
                  color: primary,
                ),
                const SizedBox(width: 2),
                Text(
                  '${streak}d',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Icon(
                Icons.info_outline_rounded,
                size: 13,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 1-line memory chip shown below the Tree Memory Strip when tapping a past date
/// that has a recorded check-in — connecting the Gratitude Tree to real entries.
class _PastDayMemoryChip extends StatelessWidget {
  final JourneyMilestoneModel milestone;
  final int extraCount;
  final bool isDark;
  final VoidCallback onTap;

  const _PastDayMemoryChip({
    required this.milestone,
    required this.extraCount,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final rawText = (milestone.content ?? '').trim();
    final structured = parseStructuredCheckIn(rawText);
    final snippet = structured.isNotEmpty
        ? structured.first.body
        : rawText.replaceAll('\n', ' ');

    final String badge = milestone.professionalTag != null
        ? milestone.professionalTag!.displayName
        : (milestone.emotionStatus?.displayName ?? 'Check-In');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: primary.withValues(alpha: isDark ? 0.28 : 0.22),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.5,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  snippet.isNotEmpty
                      ? snippet
                      : (milestone.audioUrl != null
                            ? 'Voice check-in'
                            : 'Saved memory'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (extraCount > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '+$extraCount',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showTreeGrowthGuideSheet({
  required BuildContext context,
  required int score,
  required GratitudeTreeStage stage,
  required TreeHydration hydration,
  required bool wateredToday,
  required int streak,
  required int wateredLast90,
  required bool isPro,
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final primary = theme.colorScheme.primary;
  final clampedScore = score.clamp(0, 100);
  final nextStage = stage.nextStage;
  final nextThreshold = stage.nextThreshold;
  final double stageProgress = nextThreshold == null
      ? 1.0
      : ((clampedScore - stage.minScore) /
                (nextThreshold - stage.minScore).clamp(1, 100))
            .clamp(0.0, 1.0);
  final int ptsRemaining = nextThreshold == null
      ? 0
      : (nextThreshold - clampedScore).clamp(0, 100);

  final Color freshGreen = isDark
      ? const Color(0xFF4ADE80)
      : const Color(0xFF16A34A);
  final Color thirstyOlive = isDark
      ? const Color(0xFFCBB26A)
      : const Color(0xFFA18038);
  final Color dryOchre = isDark
      ? const Color(0xFFD48B54)
      : const Color(0xFFB45E2A);
  final Color hydrationColor = hydration == TreeHydration.dry
      ? dryOchre
      : hydration == TreeHydration.thirsty
      ? thirstyOlive
      : freshGreen;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.12 : 0.08,
              ),
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.20,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header row
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.16 : 0.11),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.eco_rounded,
                        color: primary,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPro
                                ? 'Your Wellness & Impact Tree'
                                : 'Your Gratitude Tree',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            nextStage != null
                                ? '$ptsRemaining pts to ${nextStage.label} · Score $clampedScore/100'
                                : 'Full Bloom reached · Score $clampedScore/100',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Stage progress bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: stageProgress,
                    minHeight: 7,
                    backgroundColor: theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.10 : 0.08,
                    ),
                    valueColor: AlwaysStoppedAnimation<Color>(primary),
                  ),
                ),

                const SizedBox(height: 16),

                // 3 compact stat tiles
                Row(
                  children: [
                    Expanded(
                      child: _GuideStatBox(
                        label: 'Streak',
                        value: streak > 0 ? '${streak}d' : 'Day 1',
                        accent: primary,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _GuideStatBox(
                        label: 'Last 90d',
                        value: '$wateredLast90 ${wateredLast90 == 1 ? 'day' : 'days'}',
                        accent: primary,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _GuideStatBox(
                        label: 'Hydration',
                        value: wateredToday ? 'Fresh' : hydration.label,
                        accent: hydrationColor,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                Text(
                  'GROWTH STAGES',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 10),

                // 6-stage progression grid
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: GratitudeTreeStage.values.map((s) {
                    final currentIdx = GratitudeTreeStage.values.indexOf(stage);
                    final idx = GratitudeTreeStage.values.indexOf(s);
                    final isCurrent = idx == currentIdx;
                    final isUnlocked = idx < currentIdx;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                            : theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.05 : 0.04,
                              ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isCurrent
                              ? primary.withValues(alpha: 0.55)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isUnlocked
                                ? Icons.check_circle_rounded
                                : isCurrent
                                ? Icons.eco_rounded
                                : Icons.circle_outlined,
                            size: 14,
                            color: isCurrent || isUnlocked
                                ? primary
                                : theme.colorScheme.onSurfaceVariant.withValues(
                                    alpha: 0.45,
                                  ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            s.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: isCurrent
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isCurrent
                                  ? primary
                                  : isUnlocked
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${s.minScore}+',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 18),

                // Compact rhythm card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.04 : 0.03,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.09 : 0.07,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'HOW IT GROWS',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _GuideBullet(
                        icon: Icons.water_drop_rounded,
                        color: isDark
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF0284C7),
                        text: isPro
                            ? 'Share an update, log a check-in, or tap Water daily to grow your tree.'
                            : 'Log a daily check-in or tap Water Tree each day to keep it lush and growing.',
                      ),
                      const SizedBox(height: 6),
                      _GuideBullet(
                        icon: Icons.wb_sunny_outlined,
                        color: thirstyOlive,
                        text:
                            '2–3 missed days: your tree feels thirsty (grace period — no growth lost).',
                      ),
                      const SizedBox(height: 6),
                      _GuideBullet(
                        icon: Icons.spa_outlined,
                        color: dryOchre,
                        text:
                            '4+ missed days: leaves shed gently, and one tap on Revive brings it right back.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _GuideStatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final bool isDark;

  const _GuideStatBox({
    required this.label,
    required this.value,
    required this.accent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(
          alpha: isDark ? 0.04 : 0.03,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(
            alpha: isDark ? 0.09 : 0.07,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: accent,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideBullet extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _GuideBullet({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

/// Unified calm shimmer skeleton shown while Journeys & Check-Ins load for the
/// first time — prevents abrupt section disappearing or layout jumps.
class _MyPathContentShimmer extends StatelessWidget {
  final bool isDark;

  const _MyPathContentShimmer({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );
    final base = isDark ? Colors.white10 : Colors.black12;
    final highlight = isDark ? Colors.white24 : Colors.black26;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: hairline),
      ),
      child: Shimmer.fromColors(
        baseColor: base,
        highlightColor: highlight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 112,
              height: 11,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: 185,
              height: 18,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 18),
            _shimmerRowCard(),
            const SizedBox(height: 10),
            _shimmerRowCard(),
          ],
        ),
      ),
    );
  }

  Widget _shimmerRowCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 140,
                  height: 13,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  width: 195,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JourneysRowShimmer extends StatelessWidget {
  final bool isDark;

  const _JourneysRowShimmer({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = isDark ? Colors.white10 : Colors.black12;
    final highlight = isDark ? Colors.white24 : Colors.black26;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    return SizedBox(
      height: 168,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        itemCount: 2,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, __) => Container(
          width: 154,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: hairline),
          ),
          child: Shimmer.fromColors(
            baseColor: base,
            highlightColor: highlight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: 108,
                  height: 13,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 72,
                  height: 11,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 90,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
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

class _CheckInCardShimmer extends StatelessWidget {
  final bool isDark;

  const _CheckInCardShimmer({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = isDark ? Colors.white10 : Colors.black12;
    final highlight = isDark ? Colors.white24 : Colors.black26;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hairline),
      ),
      child: Shimmer.fromColors(
        baseColor: base,
        highlightColor: highlight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 82,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
                Container(
                  width: 48,
                  height: 11,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              height: 13,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: 210,
              height: 13,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
