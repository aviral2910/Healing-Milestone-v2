import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:healing_milestones/shared/widgets/app_gradient_fab.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

import '../../../../core/models/user_model.dart';
import '../../../../core/presentation/widgets/healing_error_view.dart';
import '../../../auth/data/auth_provider.dart';
import '../../data/providers/journey_providers.dart';
import '../widgets/log_milestone_overlay.dart';
import '../widgets/timeline_node.dart';

class AllCheckinsScreen extends ConsumerStatefulWidget {
  const AllCheckinsScreen({super.key});

  @override
  ConsumerState<AllCheckinsScreen> createState() => _AllCheckinsScreenState();
}

class _AllCheckinsScreenState extends ConsumerState<AllCheckinsScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final checkinsAsync = ref.watch(allCheckinsProvider);
    final user = ref.watch(currentUserProvider);
    final role = user?.role ?? UserRole.member;
    final bool isPro =
        role == UserRole.healthcareProfessional ||
        role == UserRole.organization;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: theme.colorScheme.onSurface,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          isPro ? 'All Updates' : 'All Check-Ins',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurface,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(
            color: theme.dividerColor.withValues(alpha: 0.14),
            height: 1.0,
          ),
        ),
      ),
      backgroundColor: theme.scaffoldBackgroundColor,
      body: NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification scrollInfo) {
          if (scrollInfo.metrics.pixels >=
              scrollInfo.metrics.maxScrollExtent - 200) {
            ref.read(allCheckinsProvider.notifier).fetchNextPage();
          }
          return false;
        },
        child: checkinsAsync.when(
          data: (state) {
            final checkins = state.items;
            if (checkins.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Icon(
                          isPro
                              ? Icons.edit_note_rounded
                              : Icons.water_drop_rounded,
                          size: 26,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        isPro ? 'No updates yet' : 'No check-ins yet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isPro
                            ? 'Share your first update using the button below.'
                            : 'Log how you feel today to start your timeline.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return RefreshIndicator(
              color: primary,
              backgroundColor: theme.colorScheme.surface,
              onRefresh: () async {
                ref.invalidate(allCheckinsProvider);
                ref.invalidate(myFloatingMilestonesProvider);
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 20, 8, 108),
                itemCount: checkins.length + (state.isEnd ? 0 : 1),
                itemBuilder: (context, index) {
                  if (index == checkins.length) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32.0),
                      child: Center(child: AppLoader.small()),
                    );
                  }

                  return TimelineNode(
                    milestone: checkins[index],
                    isReversed: true,
                  );
                },
              ),
            );
          },
          loading: () => const Center(child: AppLoader()),
          error: (err, stack) => HealingErrorView(
            error: err,
            onRetry: () => ref.invalidate(allCheckinsProvider),
          ),
        ),
      ),
      floatingActionButton: AppGradientFab(
        onPressed: () => LogMilestoneOverlay.show(context),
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
}
