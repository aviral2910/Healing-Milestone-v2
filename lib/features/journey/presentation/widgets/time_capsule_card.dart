import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:healing_milestones/core/models/time_capsule_model.dart';

class TimeCapsuleCard extends ConsumerWidget {
  final TimeCapsuleModel? activeCapsule;
  final VoidCallback onOpen;
  final VoidCallback? onLongPress;
  final int lockedCount;
  final EdgeInsetsGeometry? margin;

  const TimeCapsuleCard({
    super.key,
    this.activeCapsule,
    required this.onOpen,
    this.onLongPress,
    this.lockedCount = 0,
    this.margin,
  });

  String _formatDateShort(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;
    final hasCapsule = activeCapsule != null;

    return StreamBuilder(
      stream: Stream.periodic(const Duration(seconds: 1)),
      builder: (context, snapshot) {
        final now = DateTime.now();
        final isLocked =
            hasCapsule &&
            activeCapsule!.unlockDate.isAfter(now) &&
            !activeCapsule!.isOpened;
        final isReadyToOpen =
            hasCapsule &&
            !activeCapsule!.unlockDate.isAfter(now) &&
            !activeCapsule!.isOpened;
        final isOpened = hasCapsule && activeCapsule!.isOpened;

        final diff = hasCapsule
            ? activeCapsule!.unlockDate.difference(now)
            : Duration.zero;
        final clampedDiff = diff.isNegative ? Duration.zero : diff;
        final isImminent = isLocked && clampedDiff.inMinutes < 5;

        // Strictly thematic hero surface: subtle primary wash over surface
        final Color gradientStart = Color.alphaBlend(
          primary.withValues(
            alpha: isReadyToOpen
                ? (isDark ? 0.22 : 0.14)
                : (isOpened
                    ? (isDark ? 0.05 : 0.03)
                    : (isDark ? 0.14 : 0.08)),
          ),
          surface,
        );
        final Color gradientEnd = Color.alphaBlend(
          primary.withValues(alpha: isDark ? 0.03 : 0.015),
          surface,
        );

        final Color borderColor = isOpened
            ? theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.10 : 0.08,
              )
            : primary.withValues(
                alpha: isReadyToOpen
                    ? (isDark ? 0.55 : 0.45)
                    : (isDark ? 0.30 : 0.24),
              );

        return Padding(
          padding:
              margin ??
              const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [gradientStart, gradientEnd],
              ),
              border: Border.all(
                color: borderColor,
                width: isReadyToOpen ? 1.4 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? primary.withValues(alpha: isReadyToOpen ? 0.16 : 0.07)
                      : Colors.black.withValues(alpha: 0.045),
                  blurRadius: isReadyToOpen ? 24 : 16,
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
                  onTap: onOpen,
                  onLongPress: onLongPress,
                  splashColor: primary.withValues(alpha: 0.10),
                  highlightColor: primary.withValues(alpha: 0.05),
                  child: isImminent
                      ? _buildImminentUI(theme, primary, clampedDiff, hasCapsule)
                      : _buildNormalUI(
                          theme,
                          isDark,
                          primary,
                          isLocked,
                          isReadyToOpen,
                          isOpened,
                          hasCapsule,
                          clampedDiff,
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildImminentUI(
    ThemeData theme,
    Color primary,
    Duration diff,
    bool hasCapsule,
  ) {
    final minutes = diff.inMinutes.remainder(60);
    final seconds = diff.inSeconds.remainder(60);
    final timeStr =
        '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.all(22.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            _getTitle(true, false, false, hasCapsule),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: theme.colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: primary.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: Text(
              timeStr,
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: primary,
                letterSpacing: 2,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.hourglass_bottom_rounded, size: 15, color: primary),
              const SizedBox(width: 6),
              Text(
                'Unlocking soon...',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: primary,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNormalUI(
    ThemeData theme,
    bool isDark,
    Color primary,
    bool isLocked,
    bool isReadyToOpen,
    bool isOpened,
    bool hasCapsule,
    Duration diff,
  ) {
    final Color muted = theme.colorScheme.onSurfaceVariant;
    final Color iconFg = isOpened ? muted : primary;
    final Color iconBg = isOpened
        ? theme.colorScheme.onSurface.withValues(alpha: isDark ? 0.08 : 0.06)
        : primary.withValues(alpha: isDark ? 0.15 : 0.11);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // TOP ROW: Quiet pill label + circular icon
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildBadge(
                theme,
                isDark,
                primary,
                isLocked,
                isReadyToOpen,
                isOpened,
                hasCapsule,
              ),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _getIcon(isLocked, isReadyToOpen, isOpened, hasCapsule),
                  color: iconFg,
                  size: 19,
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // MIDDLE: Title
          Text(
            _getTitle(isLocked, isReadyToOpen, isOpened, hasCapsule),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: theme.colorScheme.onSurface,
              height: 1.2,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),

          const SizedBox(height: 8),

          // BOTTOM: State details
          _buildBottomSection(
            theme,
            isDark,
            primary,
            isLocked,
            isReadyToOpen,
            isOpened,
            hasCapsule,
            diff,
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(
    ThemeData theme,
    bool isDark,
    Color primary,
    bool isLocked,
    bool isReadyToOpen,
    bool isOpened,
    bool hasCapsule,
  ) {
    String text = 'TIME VAULT';
    IconData? icon;

    if (hasCapsule) {
      if (isReadyToOpen) {
        text = 'READY TO OPEN';
        icon = Icons.key_rounded;
      } else if (isOpened) {
        text = 'OPENED';
      } else if (isLocked) {
        text = 'SEALED';
        icon = Icons.lock_outline_rounded;
      }
    }

    final Color bgColor = isReadyToOpen
        ? primary
        : (isOpened
            ? theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.09 : 0.06,
              )
            : primary.withValues(alpha: isDark ? 0.14 : 0.10));

    final Color fgColor = isReadyToOpen
        ? theme.colorScheme.onPrimary
        : (isOpened ? theme.colorScheme.onSurfaceVariant : primary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fgColor),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              fontSize: 10.5,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSection(
    ThemeData theme,
    bool isDark,
    Color primary,
    bool isLocked,
    bool isReadyToOpen,
    bool isOpened,
    bool hasCapsule,
    Duration diff,
  ) {
    if (!hasCapsule) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              lockedCount > 0
                  ? '$lockedCount sealed ${lockedCount == 1 ? 'capsule' : 'capsules'} inside.'
                  : 'Seal a letter or memory for your future self.',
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
      );
    }

    final startStr = _formatDateShort(activeCapsule!.createdAt.toLocal());
    final endStr = _formatDateShort(activeCapsule!.unlockDate.toLocal());

    if (isReadyToOpen) {
      return Row(
        children: [
          Icon(Icons.auto_awesome_rounded, size: 17, color: primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Your message is waiting for you.',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          Icon(Icons.arrow_forward_rounded, size: 18, color: primary),
        ],
      );
    }

    if (isOpened) {
      return Row(
        children: [
          Expanded(
            child: Text(
              'Unlocked on $endStr',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.8,
                ),
              ),
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          ),
        ],
      );
    }

    if (isLocked) {
      final now = DateTime.now();
      final start = activeCapsule!.createdAt;
      final end = activeCapsule!.unlockDate;

      final totalDuration = end.difference(start).inSeconds;
      final elapsed = now.difference(start).inSeconds;
      double progress = totalDuration > 0 ? (elapsed / totalDuration) : 1.0;
      progress = progress.clamp(0.0, 1.0);

      final days = diff.inDays;
      final hours = diff.inHours.remainder(24);
      final minutes = diff.inMinutes.remainder(60);
      final seconds = diff.inSeconds.remainder(60);

      final timeStr =
          '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
      final unlockStr = days > 0 ? '${days}d, $timeStr' : timeStr;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Time Remaining',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                unlockStr,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.10 : 0.08,
              ),
              valueColor: AlwaysStoppedAnimation<Color>(primary),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                startStr,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.6,
                  ),
                ),
              ),
              Text(
                endStr,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.6,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  IconData _getIcon(
    bool isLocked,
    bool isReadyToOpen,
    bool isOpened,
    bool hasCapsule,
  ) {
    if (!hasCapsule) return Icons.hourglass_top_rounded;
    if (isOpened) return Icons.mark_email_read_rounded;
    if (isReadyToOpen) return Icons.lock_open_rounded;
    return Icons.lock_clock_rounded;
  }

  String _getTitle(
    bool isLocked,
    bool isReadyToOpen,
    bool isOpened,
    bool hasCapsule,
  ) {
    if (!hasCapsule) return 'Time Capsule Vault';
    final title = activeCapsule!.title.trim();
    if (title.isEmpty || title == 'Untitled Capsule') {
      return 'A memory from ${_formatDateShort(activeCapsule!.createdAt.toLocal())}';
    }
    return title;
  }
}
