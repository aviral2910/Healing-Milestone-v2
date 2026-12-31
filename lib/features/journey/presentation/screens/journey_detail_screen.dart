import 'package:go_router/go_router.dart';

import 'package:healing_milestones/core/router/app_routes.dart';
import '../../data/models/journey_models.dart';
import 'package:healing_milestones/shared/utils/share_utils.dart';
import 'package:flutter/material.dart';
import '../../../../core/presentation/widgets/healing_error_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/shared/widgets/guest_auth_wall.dart';
import '../../data/providers/journey_providers.dart';
import '../../data/providers/paginated_journey_milestones_provider.dart';
import '../widgets/timeline_node.dart';
import '../widgets/log_milestone_overlay.dart';
import '../widgets/complete_journey_overlay.dart';
import '../widgets/reopen_journey_overlay.dart';
import '../widgets/visibility_picker_sheet.dart';
import 'package:healing_milestones/shared/widgets/app_gradient_fab.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

class JourneyDetailScreen extends ConsumerStatefulWidget {
  final String journeyId;
  final String title;
  final List<String>? categories;
  final MilestoneVisibility? visibility;
  final bool isMine;

  const JourneyDetailScreen({
    Key? key,
    required this.journeyId,
    required this.title,
    this.categories,
    this.visibility,
    this.isMine = false,
  }) : super(key: key);

  @override
  ConsumerState<JourneyDetailScreen> createState() => _JourneyDetailScreenState();
}

class _JourneyDetailScreenState extends ConsumerState<JourneyDetailScreen> {
  MilestoneVisibility? _currentVisibility;
  bool _isUpdatingVisibility = false;

  @override
  void initState() {
    super.initState();
    _currentVisibility = widget.visibility;
  }

  IconData _getVisibilityIcon(MilestoneVisibility? vis) {
    return visibilityIcon(vis ?? MilestoneVisibility.public);
  }

  Future<void> _showVisibilityBottomSheet() async {
    final vis = await showVisibilityPickerSheet(
      context,
      current: _currentVisibility ?? MilestoneVisibility.public,
      isJourney: true,
    );
    if (vis != null && _currentVisibility != vis) {
      setState(() {
        _isUpdatingVisibility = true;
      });
      try {
        await ref
            .read(journeyRepositoryProvider)
            .updateJourneyVisibility(widget.journeyId, vis);
        if (mounted) {
          setState(() {
            _currentVisibility = vis;
          });
          ref.invalidate(userJourneysProvider);
          ref.invalidate(myJourneysProvider);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to update visibility')),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _isUpdatingVisibility = false;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isPublicView = !widget.isMine;
    final milestonesHeaderAsync = ref.watch(
      paginatedJourneyMilestonesProvider(
        widget.journeyId,
        isPublic: isPublicView,
      ),
    );
    final headerMilestones = milestonesHeaderAsync.value?.items ?? const [];
    final String resolvedTitle =
        (widget.title.trim().isNotEmpty && widget.title != 'Journey')
        ? widget.title
        : (headerMilestones.isNotEmpty &&
                  (headerMilestones.first.journeyTitle?.trim().isNotEmpty ??
                      false)
              ? headerMilestones.first.journeyTitle!.trim()
              : widget.title);
    final bool effectiveIsMine =
        widget.isMine ||
        (headerMilestones.isNotEmpty && headerMilestones.first.isMine);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      },
      child: Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      body: NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification scrollInfo) {
          if (scrollInfo.metrics.pixels >= scrollInfo.metrics.maxScrollExtent - 200) {
            ref
                .read(
                  paginatedJourneyMilestonesProvider(
                    widget.journeyId,
                    isPublic: isPublicView,
                  ).notifier,
                )
                .fetchNextPage();
          }
          return false;
        },
        child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 140,
            pinned: true,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(AppRoutes.home);
                }
              },
            ),
            backgroundColor: theme.scaffoldBackgroundColor.withValues(
              alpha: 0.8,
            ),
            actions: [
              if (effectiveIsMine)
                _isUpdatingVisibility
                    ? const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16.0),
                        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : IconButton(
                        icon: Icon(_getVisibilityIcon(_currentVisibility)),
                        tooltip: 'Change Visibility',
                        onPressed: _showVisibilityBottomSheet,
                      ),
              if (!effectiveIsMine ||
                  _currentVisibility == MilestoneVisibility.public ||
                  _currentVisibility == MilestoneVisibility.anonymous)
                IconButton(
                  icon: const Icon(Icons.share_outlined),
                  tooltip: 'Share Journey',
                  onPressed: () {
                    showJourneyShareOptions(
                      context,
                      widget.journeyId,
                      resolvedTitle,
                      isMine: effectiveIsMine,
                    );
                  },
                ),
              Consumer(
                builder: (context, ref, child) {
                  final milestonesAsync = ref.watch(
                    paginatedJourneyMilestonesProvider(
                      widget.journeyId,
                      isPublic: isPublicView,
                    ),
                  );
                  final milestones = milestonesAsync.value?.items ?? [];
                  final isCompleted = milestones.isNotEmpty && milestones.first.isClosure;
                  final isDark = theme.brightness == Brightness.dark;
                  final primary = theme.colorScheme.primary;
                  if (isCompleted) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 16.0),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(
                              alpha: isDark ? 0.14 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.32),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.verified_rounded,
                                size: 14,
                                color: primary,
                              ),
                              const SizedBox(width: 4.5),
                              Text(
                                'Completed',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                  if (!effectiveIsMine) return const SizedBox.shrink();
                  return IconButton(
                    icon: Icon(Icons.check_circle_outline_rounded, color: theme.colorScheme.primary),
                    tooltip: 'Complete Journey',
                    onPressed: () {
                      if (milestones.length < 4) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text(
                                'You need at least 3 check-ins before you can complete this journey!'),
                            backgroundColor: theme.colorScheme.error,
                          ),
                        );
                        return;
                      }
                      final stepCount = milestones
                          .where((m) => !m.isClosure && !m.isReopening)
                          .length;
                      final canShare =
                          _currentVisibility == MilestoneVisibility.public ||
                          _currentVisibility == MilestoneVisibility.anonymous;
                      CompleteJourneyOverlay.show(
                        context,
                        journeyId: widget.journeyId,
                        journeyTitle: resolvedTitle,
                        checkInCount: stepCount,
                        canShare: canShare,
                      );
                    },
                  );
                },
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 16,
              ),
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    resolvedTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),

                ],
              ),
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Container(color: theme.scaffoldBackgroundColor),
                  Positioned(
                    top: -50,
                    right: -50,
                    child: Container(
                      width: 200,
                      height: 200,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            theme.colorScheme.primary.withValues(alpha: 0.15),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),


          if (widget.categories != null && widget.categories!.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(left: 24, right: 24, bottom: 16),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: widget.categories!.map((cat) => Padding(
                      padding: const EdgeInsets.only(right: 6.0),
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
              ),
            ),
          Consumer(
            builder: (context, ref, child) {
              final milestonesAsync = ref.watch(
                paginatedJourneyMilestonesProvider(
                  widget.journeyId,
                  isPublic: isPublicView,
                ),
              );
              return milestonesAsync.when(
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
                                effectiveIsMine
                                    ? 'Your journey starts here.'
                                    : 'No public check-ins yet.',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                effectiveIsMine
                                    ? 'Tap the + button to log your first step.'
                                    : 'This journey has no public milestones to display right now.',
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
                          isHistoricalClosure: milestone.isClosure && index != 0,
                        );
                      }, childCount: sortedMilestones.length),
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
                  child: HealingErrorView(
                    error: err,
                    onRetry: () => ref.invalidate(
                      paginatedJourneyMilestonesProvider(
                        widget.journeyId,
                        isPublic: isPublicView,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      ),
      floatingActionButton: !effectiveIsMine
          ? null
          : Consumer(
        builder: (context, ref, child) {
          final milestonesAsync = ref.watch(
            paginatedJourneyMilestonesProvider(
              widget.journeyId,
              isPublic: isPublicView,
            ),
          );
          final milestones = milestonesAsync.value?.items ?? [];
          final isCompleted = milestones.isNotEmpty && milestones.first.isClosure;
          
          if (isCompleted) {
            final isDark = theme.brightness == Brightness.dark;
            final primary = theme.colorScheme.primary;
            return FloatingActionButton.extended(
              onPressed: () {
                ReopenJourneyOverlay.show(context, journeyId: widget.journeyId);
              },
              elevation: 2,
              backgroundColor: theme.colorScheme.surface,
              foregroundColor: theme.colorScheme.onSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(100),
                side: BorderSide(
                  color: theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.16 : 0.12,
                  ),
                ),
              ),
              icon: Icon(
                Icons.energy_savings_leaf_rounded,
                size: 19,
                color: primary,
              ),
              label: const Text(
                'Resume Journey',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            );
          }
          
          return AppGradientFab(
            onPressed: () {
              final authState = ref.read(authProvider).value;
              if (authState?.status != AuthStatus.authenticated) {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (context) => const FractionallySizedBox(
                    heightFactor: 0.85,
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                      child: GuestAuthWallWidget(
                        title: 'Log a Step',
                        subtitle: 'Create an account to log milestones and track your journey.',
                      ),
                    ),
                  ),
                );
                return;
              }
              LogMilestoneOverlay.show(context, journeyId: widget.journeyId);
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Log Step',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          );
        },
      ),
      ),
    );
  }
}
