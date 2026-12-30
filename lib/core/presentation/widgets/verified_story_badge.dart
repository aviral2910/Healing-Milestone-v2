import 'package:flutter/material.dart';

class VerifiedStoryBadge extends StatelessWidget {
  final bool onDarkOverlay;

  const VerifiedStoryBadge({
    super.key,
    this.onDarkOverlay = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = onDarkOverlay || theme.brightness == Brightness.dark;
    final accent = onDarkOverlay
        ? const Color(0xFFF3D26B)
        : (isDark ? const Color(0xFFEAC54F) : const Color(0xFF9F720E));

    final bgColor = onDarkOverlay
        ? Colors.black.withValues(alpha: 0.58)
        : accent.withValues(alpha: isDark ? 0.16 : 0.13);
    final borderColor = onDarkOverlay
        ? accent.withValues(alpha: 0.55)
        : accent.withValues(alpha: isDark ? 0.42 : 0.36);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: borderColor,
          width: 0.9,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.verified_rounded,
            color: accent,
            size: 12,
          ),
          const SizedBox(width: 4.5),
          Text(
            'VERIFIED STORY',
            style: TextStyle(
              color: accent,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.55,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}
