import 'package:flutter/material.dart';
import '../../../core/models/user_model.dart';

class UserBadge extends StatelessWidget {
  final UserRole role;
  final bool isVerified;
  final double iconSize;
  final bool onDarkOverlay;

  const UserBadge({
    super.key,
    required this.role,
    this.isVerified = false,
    this.iconSize = 16.0,
    this.onDarkOverlay = false,
  });

  static UserRole parseRole(dynamic role) => parseUserRole(role);

  Color _goldColor(BuildContext context) {
    final isDark =
        onDarkOverlay || Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFEAC54F) : const Color(0xFFC8961E);
  }

  Widget _buildShinyBadge(BuildContext context, IconData innerIcon) {
    final gold = _goldColor(context);
    final innerSize = (iconSize - 4).clamp(7.0, 20.0);
    final circleSize = (iconSize - 2).clamp(8.0, 24.0);

    return Stack(
      alignment: Alignment.center,
      children: [
        // 1. Outer verified starburst shape
        Icon(
          Icons.verified,
          color: gold,
          size: iconSize + 3,
          shadows: [
            Shadow(
              color: gold.withValues(alpha: 0.35),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        // 2. Solid gold center covering the checkmark cutout
        Icon(
          Icons.circle,
          color: gold,
          size: circleSize,
        ),
        // 3. High-contrast role glyph etched into the badge
        Icon(
          innerIcon,
          color: const Color(0xFF1A1406),
          size: innerSize,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isVerified) return const SizedBox.shrink();

    final gold = _goldColor(context);
    final List<Widget> badges = [];

    // Verified tick for standard verified members; role badges inherently show verification
    final bool showVerifiedTick =
        isVerified &&
        role != UserRole.healthcareProfessional &&
        role != UserRole.organization;

    if (showVerifiedTick) {
      badges.add(
        Icon(
          Icons.verified,
          color: gold,
          size: iconSize + 1.5,
          shadows: [
            Shadow(
              color: gold.withValues(alpha: 0.35),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
      );
    }

    Widget? roleBadge;
    switch (role) {
      case UserRole.healthcareProfessional:
        roleBadge = _buildShinyBadge(context, Icons.medical_services_rounded);
        break;
      case UserRole.organization:
        roleBadge = _buildShinyBadge(context, Icons.domain_rounded);
        break;
      case UserRole.member:
        break;
    }

    if (roleBadge != null) {
      if (badges.isNotEmpty) {
        badges.add(const SizedBox(width: 6));
      }
      badges.add(roleBadge);
    }

    if (badges.isEmpty) {
      return const SizedBox.shrink();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: badges,
    );
  }
}
