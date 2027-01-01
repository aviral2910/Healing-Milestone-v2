import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/awareness_providers.dart';
import '../../data/awareness_readiness.dart';
import '../../domain/emergency_guide_model.dart';
import '../widgets/badge_unlock_celebration.dart';
import 'emergency_guide_detail_screen.dart';

class EmergencyReadinessScreen extends ConsumerWidget {
  const EmergencyReadinessScreen({super.key});

  String _nextTierHint(int completed, int total, AwarenessLanguage lang) {
    final isHi = lang == AwarenessLanguage.hi;
    if (total > 0 && completed >= total) {
      return isHi
          ? 'सभी स्तर और बैज पूरे हो गए!'
          : 'All tiers & mastery badges unlocked!';
    }
    if (completed < 4) {
      final need = 4 - completed;
      return isHi
          ? 'सजग मददगार बनने के लिए $need और गाइड पूरे करें'
          : '$need more to reach Prepared Bystander';
    }
    if (completed < 9) {
      final need = 9 - completed;
      return isHi
          ? 'प्राथमिक चिकित्सा तैयार के लिए $need और गाइड'
          : '$need more to reach First-Aid Ready';
    }
    final need = math.max(1, total - completed);
    return isHi
        ? 'कम्युनिटी रिस्पॉन्डर के लिए $need और गाइड'
        : '$need more to reach Community Responder';
  }

  int _tierIndex(int completed, int total) {
    if (total > 0 && completed >= total) return 3;
    if (completed >= 9) return 2;
    if (completed >= 4) return 1;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final state = ref.watch(awarenessProvider);
    final contentState = ref.watch(awarenessContentProvider);
    final lang = state.language;
    final isHi = lang == AwarenessLanguage.hi;

    final guides = contentState.guidesFor(lang);
    final total = guides.length;
    final completed = state.completedGuideIds.length;
    final progress = total > 0 ? (completed / total).clamp(0.0, 1.0) : 0.0;
    final tier = getReadinessTier(completed, total, lang);
    final currentTierIdx = _tierIndex(completed, total);
    final unlockedBadgeCount =
        readinessBadges.where((b) => b.isUnlocked(state.completedGuideIds)).length;

    final nextGuide = guides.cast<EmergencyGuide?>().firstWhere(
          (g) => !state.completedGuideIds.contains(g!.id),
          orElse: () => null,
        );

    // Pair badges into 2-column rows (overflow-safe at any font scale / Hindi)
    final badgeRows = <List<ReadinessBadge>>[];
    for (int i = 0; i < readinessBadges.length; i += 2) {
      badgeRows.add(
        readinessBadges.sublist(
          i,
          math.min(i + 2, readinessBadges.length),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isHi ? 'आपातकालीन तैयारी' : 'Emergency Readiness'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        children: [
          // 1. Readiness Progress Ring + Tier Roadmap Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 82,
                      height: 82,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(82, 82),
                            painter: _ReadinessRingPainter(
                              progress: progress,
                              activeColor: primary,
                              trackColor: hairline,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$completed/$total',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                isHi ? 'गाइड' : 'guides',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 9.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isHi ? 'वर्तमान स्तर' : 'CURRENT TIER',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: primary,
                              letterSpacing: 1.2,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            tier,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _nextTierHint(completed, total, lang),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // 4-step tier progress segments
                Row(
                  children: List.generate(4, (idx) {
                    final reached = idx <= currentTierIdx;
                    return Expanded(
                      child: Container(
                        height: 4.5,
                        margin: EdgeInsets.only(right: idx < 3 ? 6 : 0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          gradient: reached
                              ? AppTheme.primaryGradient(context)
                              : null,
                          color: reached ? null : hairline,
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Text(
                  isHi
                      ? 'बैज अनलॉक करने के लिए प्रत्येक गाइड की परीक्षा 100% अंकों से पास करें।'
                      : 'Pass each guide\'s quiz with 100% to unlock mastery badges.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // 2. Mastery Badges Section Header + Count Pill
          Row(
            children: [
              Text(
                isHi ? 'दक्षता बैज' : 'Mastery Badges',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  '$unlockedBadgeCount/${readinessBadges.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2x2 Overflow-Safe Badge Grid
          ...badgeRows.asMap().entries.map((entry) {
            final rowIndex = entry.key;
            final pair = entry.value;
            return Padding(
              padding: EdgeInsets.only(
                bottom: rowIndex < badgeRows.length - 1 ? 12 : 0,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < pair.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(
                        child: _BadgeGridCard(
                          badge: pair[i],
                          completedIds: state.completedGuideIds,
                          lang: lang,
                          hairline: hairline,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _showBadgeDetailsSheet(
                              context,
                              badge: pair[i],
                              guides: guides,
                              completedIds: state.completedGuideIds,
                              lang: lang,
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 24),

          // 3. Recommended Next Guide (or 100% Mastered Celebration Card)
          if (nextGuide != null) ...[
            Text(
              isHi ? 'अगला सुझाव' : 'Recommended Next',
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          EmergencyGuideDetailScreen(guide: nextGuide),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: hairline),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: (nextGuide.isCritical
                                  ? nextGuide.category.accentColor
                                  : primary)
                              .withValues(alpha: isDark ? 0.15 : 0.10),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: (nextGuide.isCritical
                                    ? nextGuide.category.accentColor
                                    : primary)
                                .withValues(alpha: 0.25),
                          ),
                        ),
                        child: Icon(
                          nextGuide.category.icon,
                          color: nextGuide.isCritical
                              ? nextGuide.category.accentColor
                              : primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nextGuide.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              nextGuide.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.7),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            // All 13 Guides Completed Banner
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.12 : 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: primary.withValues(alpha: 0.42)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppTheme.primaryGradient(context),
                    ),
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      color: theme.colorScheme.onPrimary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isHi
                              ? 'कम्युनिटी रिस्पॉन्डर पूर्ण!'
                              : 'Community Responder Complete!',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: primary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isHi
                              ? 'आपने सभी $total आपातकालीन गाइड 100% अंकों से पूरे कर लिए हैं। किसी भी बैज पर टैप करके दोहराएँ।'
                              : 'You mastered all $total emergency guides with 100%. Tap any badge above to review or replay.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showBadgeDetailsSheet(
    BuildContext context, {
    required ReadinessBadge badge,
    required List<EmergencyGuide> guides,
    required Set<String> completedIds,
    required AwarenessLanguage lang,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );
    final isHi = lang == AwarenessLanguage.hi;

    final badgeGuides = guides
        .where((g) => badge.guideIds.contains(g.id))
        .toList()
      ..sort((a, b) {
        final aDone = completedIds.contains(a.id) ? 1 : 0;
        final bDone = completedIds.contains(b.id) ? 1 : 0;
        return aDone.compareTo(bDone); // Incomplete first
      });

    final done = badge.completedCount(completedIds);
    final total = badge.guideIds.length;
    final unlocked = done == total;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: hairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (unlocked)
                _UnlockedBadgeShowcase(
                  badge: badge,
                  lang: lang,
                  done: done,
                  total: total,
                  onReplayCelebration: () {
                    HapticFeedback.selectionClick();
                    BadgeUnlockCelebration.show(
                      context,
                      badge: badge,
                      language: lang,
                      completedGuides: completedIds.length,
                      totalGuides: guides.length,
                    );
                  },
                )
              else
                _LockedBadgeShowcase(
                  badge: badge,
                  lang: lang,
                  done: done,
                  total: total,
                  hairline: hairline,
                ),
              const SizedBox(height: 16),
              ...badgeGuides.map((guide) {
                final isDone = completedIds.contains(guide.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                EmergencyGuideDetailScreen(guide: guide),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isDone
                              ? primary.withValues(alpha: isDark ? 0.10 : 0.08)
                              : theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDone
                                ? primary.withValues(alpha: 0.35)
                                : hairline,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isDone
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 20,
                              color: isDone
                                  ? primary
                                  : theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.65),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    guide.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isDone
                                        ? (isHi ? '100% उत्तीर्ण' : '100% Passed')
                                        : (isHi
                                            ? 'शुरू करने के लिए टैप करें'
                                            : 'Tap to start'),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: isDone
                                          ? primary
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeGridCard extends StatelessWidget {
  final ReadinessBadge badge;
  final Set<String> completedIds;
  final AwarenessLanguage lang;
  final Color hairline;
  final VoidCallback onTap;

  const _BadgeGridCard({
    required this.badge,
    required this.completedIds,
    required this.lang,
    required this.hairline,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final isHi = lang == AwarenessLanguage.hi;

    final done = badge.completedCount(completedIds);
    final totalInBadge = badge.guideIds.length;
    final unlocked = badge.isUnlocked(completedIds);
    final remaining = totalInBadge - done;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: unlocked
                ? primary.withValues(alpha: isDark ? 0.12 : 0.08)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unlocked ? primary.withValues(alpha: 0.45) : hairline,
              width: unlocked ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: unlocked
                              ? AppTheme.primaryGradient(context)
                              : null,
                          color: unlocked
                              ? null
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: isDark ? 0.10 : 0.07,
                                ),
                          border: Border.all(
                            color: unlocked
                                ? Colors.white.withValues(alpha: 0.45)
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: isDark ? 0.24 : 0.18,
                                  ),
                            width: 1.4,
                          ),
                        ),
                        child: Icon(
                          badge.icon,
                          size: 22,
                          color: unlocked
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: isDark ? 0.72 : 0.62,
                                ),
                        ),
                      ),
                      if (!unlocked)
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: isDark ? 0.26 : 0.20,
                                ),
                              ),
                            ),
                            child: Icon(
                              Icons.lock_outline_rounded,
                              size: 10,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.75 : 0.65,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (unlocked)
                    Icon(Icons.verified_rounded, color: primary, size: 19)
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.scaffoldBackgroundColor,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: hairline),
                      ),
                      child: Text(
                        '$done/$totalInBadge',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge.title(lang),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: unlocked ? primary : null,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    unlocked
                        ? (isHi ? 'अनलॉक' : 'Unlocked')
                        : (isHi ? '$remaining शेष' : '$remaining left'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: unlocked
                          ? primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: LinearProgressIndicator(
                      value: totalInBadge > 0 ? done / totalInBadge : 0,
                      minHeight: 4,
                      backgroundColor: hairline,
                      valueColor: AlwaysStoppedAnimation<Color>(primary),
                    ),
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

class _ReadinessRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;

  _ReadinessRingPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final arcPaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ReadinessRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}

class _LockedBadgeShowcase extends StatelessWidget {
  final ReadinessBadge badge;
  final AwarenessLanguage lang;
  final int done;
  final int total;
  final Color hairline;

  const _LockedBadgeShowcase({
    required this.badge,
    required this.lang,
    required this.done,
    required this.total,
    required this.hairline,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final isHi = lang == AwarenessLanguage.hi;

    return Center(
      child: Column(
        children: [
          SizedBox(
            width: 108,
            height: 108,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(104, 104),
                  painter: _HaloRingPainter(
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.30 : 0.22,
                    ),
                  ),
                ),
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.10 : 0.07,
                    ),
                    border: Border.all(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.26 : 0.20,
                      ),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    badge.icon,
                    size: 36,
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.72 : 0.62,
                    ),
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: isDark ? 0.28 : 0.22,
                        ),
                      ),
                    ),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 14,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.78 : 0.70,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: hairline),
            ),
            child: Text(
              isHi
                  ? 'प्रगति में · $done/$total'
                  : 'IN PROGRESS · $done OF $total',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            badge.title(lang),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: total > 0 ? done / total : 0,
              minHeight: 5,
              backgroundColor: hairline,
              valueColor: AlwaysStoppedAnimation<Color>(primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnlockedBadgeShowcase extends StatefulWidget {
  final ReadinessBadge badge;
  final AwarenessLanguage lang;
  final int done;
  final int total;
  final VoidCallback? onReplayCelebration;

  const _UnlockedBadgeShowcase({
    required this.badge,
    required this.lang,
    required this.done,
    required this.total,
    this.onReplayCelebration,
  });

  @override
  State<_UnlockedBadgeShowcase> createState() => _UnlockedBadgeShowcaseState();
}

class _UnlockedBadgeShowcaseState extends State<_UnlockedBadgeShowcase>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _ambientController;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    _scale = Tween<double>(begin: 0.45, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.elasticOut),
    );
    _fade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final highlight = Color.lerp(primary, Colors.white, 0.35) ?? primary;
    final isHi = widget.lang == AwarenessLanguage.hi;

    return Center(
      child: FadeTransition(
        opacity: _fade,
        child: Column(
          children: [
            GestureDetector(
              onTap: widget.onReplayCelebration,
              child: AnimatedBuilder(
                animation: Listenable.merge([
                  _entranceController,
                  _ambientController,
                ]),
                builder: (context, _) {
                  final breath = 0.5 +
                      0.5 * math.sin(_ambientController.value * 2 * math.pi);
                  return Transform.scale(
                    scale: _scale.value,
                    child: SizedBox(
                      width: 132,
                      height: 132,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 112 + (8 * breath),
                            height: 112 + (8 * breath),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: primary.withValues(
                                    alpha: 0.22 + (0.14 * breath),
                                  ),
                                  blurRadius: 28 + (10 * breath),
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                          Transform.rotate(
                            angle: _ambientController.value * 2 * math.pi,
                            child: CustomPaint(
                              size: const Size(118, 118),
                              painter: _HaloRingPainter(color: primary),
                            ),
                          ),
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppTheme.primaryGradient(context),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45),
                                width: 2,
                              ),
                            ),
                            child: Center(
                              child: Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: theme.colorScheme.onPrimary
                                        .withValues(alpha: 0.25),
                                    width: 1.2,
                                  ),
                                ),
                                child: Icon(
                                  widget.badge.icon,
                                  size: 38,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 16,
                            child: Opacity(
                              opacity: 0.5 + 0.5 * breath,
                              child: Icon(
                                Icons.auto_awesome,
                                size: 16,
                                color: highlight,
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 14,
                            left: 14,
                            child: Opacity(
                              opacity: 1.0 - 0.5 * breath,
                              child: Icon(
                                Icons.auto_awesome,
                                size: 13,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: primary.withValues(alpha: 0.35)),
              ),
              child: Text(
                isHi ? 'बैज अनलॉक' : 'BADGE UNLOCKED',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: primary,
                  letterSpacing: 1.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.badge.title(widget.lang),
              style: theme.textTheme.headlineLarge?.copyWith(
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              isHi
                  ? '${widget.done} / ${widget.total} गाइड पूर्ण · एनिमेशन के लिए बैज टैप करें'
                  : '${widget.done} of ${widget.total} guides mastered · Tap badge to replay',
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
}

class _HaloRingPainter extends CustomPainter {
  final Color color;

  _HaloRingPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const dashCount = 12;
    const sweep = (2 * math.pi) / dashCount;
    for (int i = 0; i < dashCount; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * sweep,
        sweep * 0.52,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HaloRingPainter oldDelegate) =>
      oldDelegate.color != color;
}
