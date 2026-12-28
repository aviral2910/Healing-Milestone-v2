import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Extended floating action button styled with the app's signature metallic
/// primary gradient (matching `+ Add Vehicle / Sticker` and all primary CTAs).
class AppGradientFab extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;
  final double elevation;

  const AppGradientFab({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.elevation = 8,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final fg = theme.colorScheme.onPrimary;
    final enabled = onPressed != null;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: primary.withValues(alpha: 0.28),
                  blurRadius: elevation * 2.4,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: elevation * 1.5,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: enabled ? AppTheme.primaryGradient(context) : null,
            color: enabled ? null : primary.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(30),
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(30),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              child: IconTheme(
                data: IconThemeData(color: fg, size: 22),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      icon,
                      const SizedBox(width: 10),
                      label,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
