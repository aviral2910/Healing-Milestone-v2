import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/awareness_providers.dart';
import '../../data/awareness_readiness.dart';

/// Full-screen luxury metallic medallion ceremony shown when a user unlocks
/// an Emergency Readiness mastery badge.
class BadgeUnlockCelebration extends StatefulWidget {
  final ReadinessBadge badge;
  final AwarenessLanguage language;
  final int completedGuides;
  final int totalGuides;

  const BadgeUnlockCelebration({
    super.key,
    required this.badge,
    required this.language,
    required this.completedGuides,
    required this.totalGuides,
  });

  static Future<void> show(
    BuildContext context, {
    required ReadinessBadge badge,
    required AwarenessLanguage language,
    required int completedGuides,
    required int totalGuides,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss badge celebration',
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (dialogCtx, _, __) => BadgeUnlockCelebration(
        badge: badge,
        language: language,
        completedGuides: completedGuides,
        totalGuides: totalGuides,
      ),
      transitionBuilder: (_, animation, __, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          ),
          child: child,
        );
      },
    );
  }

  @override
  State<BadgeUnlockCelebration> createState() => _BadgeUnlockCelebrationState();
}

class _BadgeUnlockCelebrationState extends State<BadgeUnlockCelebration>
    with TickerProviderStateMixin {
  late final AnimationController _revealController;
  late final AnimationController _burstController;
  late final AnimationController _ambientController;
  late final List<_BurstParticle> _particles;
  bool _impactHapticFired = false;

  @override
  void initState() {
    super.initState();
    _particles = _generateParticles(widget.badge.id.hashCode);

    _revealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1750),
    );
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    );

    _revealController.addListener(() {
      if (!_impactHapticFired && _revealController.value >= 0.36) {
        _impactHapticFired = true;
        HapticFeedback.heavyImpact();
      }
    });

    HapticFeedback.mediumImpact();
    _revealController.forward();
    Future<void>.delayed(const Duration(milliseconds: 160), () {
      if (mounted) _burstController.forward();
    });
    _ambientController.repeat();
  }

  List<_BurstParticle> _generateParticles(int seed) {
    final rng = math.Random(seed ^ 0x5A17);
    return List.generate(30, (i) {
      final baseAngle = (i / 30) * 2 * math.pi;
      final jitter = (rng.nextDouble() - 0.5) * 0.24;
      return _BurstParticle(
        angle: baseAngle + jitter,
        distance: 88 + rng.nextDouble() * 88,
        size: 3.2 + rng.nextDouble() * 4.8,
        shape: i % 3 == 0
            ? _ParticleShape.diamond
            : (i % 3 == 1 ? _ParticleShape.star : _ParticleShape.dot),
        spin: (rng.nextDouble() - 0.5) * 5.0,
        delay: rng.nextDouble() * 0.12,
        bright: i.isEven,
      );
    });
  }

  @override
  void dispose() {
    _revealController.dispose();
    _burstController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final highlight =
        Color.lerp(primary, Colors.white, isDark ? 0.42 : 0.28) ?? primary;
    final deepGold =
        Color.lerp(primary, Colors.black, isDark ? 0.22 : 0.14) ?? primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.12 : 0.09,
    );
    final isHi = widget.language == AwarenessLanguage.hi;
    final badgeTitle = widget.badge.title(widget.language);
    final badgeCount = widget.badge.guideIds.length;
    final tier = getReadinessTier(
      widget.completedGuides,
      widget.totalGuides,
      widget.language,
    );

    final cardSlide = Tween<Offset>(
      begin: const Offset(0, 0.07),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _revealController,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
      ),
    );

    final textFade = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(0.45, 0.85, curve: Curves.easeOut),
    );
    final textSlide = Tween<Offset>(
      begin: const Offset(0, 0.18),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _revealController,
        curve: const Interval(0.45, 0.90, curve: Curves.easeOutCubic),
      ),
    );

    final ctaFade = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(0.65, 1.0, curve: Curves.easeOut),
    );

    return Material(
      color: Colors.transparent,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: SlideTransition(
                position: cardSlide,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: primary.withValues(alpha: isDark ? 0.36 : 0.30),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: primary.withValues(alpha: isDark ? 0.18 : 0.12),
                          blurRadius: 42,
                          spreadRadius: 2,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 30,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 1. Animated 3D Metallic Medallion + Shockwave + Particles
                        SizedBox(
                          width: 240,
                          height: 210,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _revealController,
                              _burstController,
                              _ambientController,
                            ]),
                            builder: (context, _) {
                              final revealT = _revealController.value;
                              final burstT = _burstController.value;
                              final ambT = _ambientController.value;

                              // Spring scale 0.25 -> 1.0
                              final scaleProgress = Curves.easeOutBack.transform(
                                (revealT / 0.62).clamp(0.0, 1.0),
                              );
                              final scale = 0.25 + 0.75 * scaleProgress;

                              // 3D Y-axis coin reveal spin settling cleanly at 0
                              final spinProgress = Curves.easeOutCubic.transform(
                                (revealT / 0.58).clamp(0.0, 1.0),
                              );
                              final rotateY = (1.0 - spinProgress) * math.pi * 2;

                              // Gentle ambient breathing & sheen sweep
                              final breath = 0.5 + 0.5 * math.sin(ambT * 2 * math.pi);
                              final shimmerPhase =
                                  ((ambT * 2.0) % 1.0) * 2.6 - 1.3;

                              return Stack(
                                alignment: Alignment.center,
                                clipBehavior: Clip.none,
                                children: [
                                  // Ambient radial glow behind medallion
                                  Container(
                                    width: 148 + 14 * breath,
                                    height: 148 + 14 * breath,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        colors: [
                                          primary.withValues(
                                            alpha: (isDark ? 0.30 : 0.22) +
                                                0.10 * breath,
                                          ),
                                          primary.withValues(alpha: 0.0),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // Shockwave rings + gold burst particles
                                  CustomPaint(
                                    size: const Size(240, 210),
                                    painter: _CelebrationBurstPainter(
                                      progress: burstT,
                                      primary: primary,
                                      highlight: highlight,
                                      particles: _particles,
                                    ),
                                  ),

                                  // Outer counter-rotating precision constellation ring
                                  Opacity(
                                    opacity: (revealT * 2.2).clamp(0.0, 1.0),
                                    child: Transform.rotate(
                                      angle: -ambT * 2 * math.pi,
                                      child: CustomPaint(
                                        size: const Size(156, 156),
                                        painter: _PrecisionOrbitPainter(
                                          color: primary.withValues(alpha: 0.42),
                                          dotCount: 24,
                                          dotted: true,
                                        ),
                                      ),
                                    ),
                                  ),

                                  // Inner rotating segmented halo
                                  Opacity(
                                    opacity: (revealT * 2.0).clamp(0.0, 1.0),
                                    child: Transform.rotate(
                                      angle: ambT * 2 * math.pi,
                                      child: CustomPaint(
                                        size: const Size(134, 134),
                                        painter: _PrecisionOrbitPainter(
                                          color: highlight.withValues(alpha: 0.72),
                                          dotCount: 12,
                                          dotted: false,
                                        ),
                                      ),
                                    ),
                                  ),

                                  // 3D Coin-Flip Embossed Metallic Medallion
                                  Transform(
                                    alignment: Alignment.center,
                                    transform: Matrix4.identity()
                                      ..setEntry(3, 2, 0.0018)
                                      ..rotateY(rotateY)
                                      ..scaleByDouble(scale, scale, 1.0, 1.0),
                                    child: Container(
                                      width: 102,
                                      height: 102,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [highlight, primary, deepGold],
                                          stops: const [0.0, 0.52, 1.0],
                                        ),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.55,
                                          ),
                                          width: 2.2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: primary.withValues(
                                              alpha: 0.42 + 0.14 * breath,
                                            ),
                                            blurRadius: 26,
                                            spreadRadius: 1,
                                          ),
                                        ],
                                      ),
                                      child: ClipOval(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            // Inset engraved rim
                                            Container(
                                              width: 86,
                                              height: 86,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: theme
                                                      .colorScheme.onPrimary
                                                      .withValues(alpha: 0.28),
                                                  width: 1.4,
                                                ),
                                              ),
                                              child: Icon(
                                                widget.badge.icon,
                                                size: 44,
                                                color:
                                                    theme.colorScheme.onPrimary,
                                              ),
                                            ),
                                            // Diagonal glossy metallic light sweep
                                            Positioned.fill(
                                              child: IgnorePointer(
                                                child: Transform.translate(
                                                  offset: Offset(
                                                    shimmerPhase * 110,
                                                    0,
                                                  ),
                                                  child: Transform.rotate(
                                                    angle: 0.45,
                                                    child: Container(
                                                      width: 34,
                                                      decoration: BoxDecoration(
                                                        gradient: LinearGradient(
                                                          colors: [
                                                            Colors.white
                                                                .withValues(
                                                                  alpha: 0.0,
                                                                ),
                                                            Colors.white
                                                                .withValues(
                                                                  alpha: 0.42,
                                                                ),
                                                            Colors.white
                                                                .withValues(
                                                                  alpha: 0.0,
                                                                ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),

                        const SizedBox(height: 6),

                        // 2. Staggered Editorial Reveal Copy
                        FadeTransition(
                          opacity: textFade,
                          child: SlideTransition(
                            position: textSlide,
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(
                                      alpha: isDark ? 0.16 : 0.11,
                                    ),
                                    borderRadius: BorderRadius.circular(100),
                                    border: Border.all(
                                      color: primary.withValues(alpha: 0.42),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 13,
                                        color: primary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        isHi
                                            ? 'दक्षता बैज अनलॉक'
                                            : 'MASTERY BADGE UNLOCKED',
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          color: primary,
                                          letterSpacing: 1.25,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  badgeTitle,
                                  textAlign: TextAlign.center,
                                  style:
                                      theme.textTheme.headlineMedium?.copyWith(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  isHi
                                      ? 'आपने इस श्रेणी के सभी $badgeCount आपातकालीन गाइड 100% अंकों के साथ पूरे कर लिए हैं।'
                                      : 'You mastered all $badgeCount emergency guides in this category with 100%.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.scaffoldBackgroundColor,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: hairline),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.shield_outlined,
                                        size: 14,
                                        color: primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '$tier · ${widget.completedGuides}/${widget.totalGuides}',
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 22),

                        // 3. Signature Gold Gradient Dismiss CTA
                        FadeTransition(
                          opacity: ctaFade,
                          child: SizedBox(
                            width: double.infinity,
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                              child: Ink(
                                height: 50,
                                decoration: BoxDecoration(
                                  gradient: AppTheme.primaryGradient(context),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    Navigator.of(context).pop();
                                  },
                                  child: Center(
                                    child: Text(
                                      isHi ? 'शानदार!' : 'Continue',
                                      style: TextStyle(
                                        color: theme.colorScheme.onPrimary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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

enum _ParticleShape { dot, diamond, star }

class _BurstParticle {
  final double angle;
  final double distance;
  final double size;
  final _ParticleShape shape;
  final double spin;
  final double delay;
  final bool bright;

  const _BurstParticle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.shape,
    required this.spin,
    required this.delay,
    required this.bright,
  });
}

class _CelebrationBurstPainter extends CustomPainter {
  final double progress;
  final Color primary;
  final Color highlight;
  final List<_BurstParticle> particles;

  _CelebrationBurstPainter({
    required this.progress,
    required this.primary,
    required this.highlight,
    required this.particles,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);

    // Double expanding shockwave rings
    for (int r = 0; r < 2; r++) {
      final ringT = ((progress - r * 0.10) / 0.48).clamp(0.0, 1.0);
      if (ringT > 0 && ringT < 1) {
        final eased = Curves.easeOutCubic.transform(ringT);
        final radius = 44 + eased * (68 + r * 18);
        final alpha = (1.0 - eased) * (r == 0 ? 0.55 : 0.32);
        final ringPaint = Paint()
          ..color = (r == 0 ? highlight : primary).withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1.0 - eased) * (r == 0 ? 3.0 : 1.8);
        canvas.drawCircle(center, radius, ringPaint);
      }
    }

    // Radial metallic sparks, diamonds & 4-point stars
    for (final p in particles) {
      final localT = ((progress - p.delay) / (1.0 - p.delay)).clamp(0.0, 1.0);
      if (localT <= 0 || localT >= 1) continue;

      final travel = Curves.easeOutQuart.transform(localT);
      final gravity = localT * localT * 18.0;
      final dx = center.dx + math.cos(p.angle) * (p.distance * travel);
      final dy =
          center.dy + math.sin(p.angle) * (p.distance * travel) + gravity;

      // Crisp pop-in then graceful fade-out
      final fadeIn = (localT / 0.12).clamp(0.0, 1.0);
      final fadeOut = localT > 0.58 ? (1.0 - (localT - 0.58) / 0.42) : 1.0;
      final alpha = (fadeIn * fadeOut).clamp(0.0, 1.0);
      if (alpha <= 0.01) continue;

      final paint = Paint()
        ..color = (p.bright ? highlight : primary).withValues(alpha: alpha)
        ..style = PaintingStyle.fill;

      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(p.spin * localT);
      final s = p.size * (0.7 + 0.3 * (1.0 - localT));

      switch (p.shape) {
        case _ParticleShape.dot:
          canvas.drawCircle(Offset.zero, s * 0.55, paint);
        case _ParticleShape.diamond:
          final path = Path()
            ..moveTo(0, -s)
            ..lineTo(s * 0.65, 0)
            ..lineTo(0, s)
            ..lineTo(-s * 0.65, 0)
            ..close();
          canvas.drawPath(path, paint);
        case _ParticleShape.star:
          final path = Path();
          for (int k = 0; k < 8; k++) {
            final a = k * math.pi / 4;
            final rad = k.isEven ? s * 1.15 : s * 0.38;
            final px = math.cos(a) * rad;
            final py = math.sin(a) * rad;
            if (k == 0) {
              path.moveTo(px, py);
            } else {
              path.lineTo(px, py);
            }
          }
          path.close();
          canvas.drawPath(path, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _PrecisionOrbitPainter extends CustomPainter {
  final Color color;
  final int dotCount;
  final bool dotted;

  _PrecisionOrbitPainter({
    required this.color,
    required this.dotCount,
    required this.dotted,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;

    if (dotted) {
      final dotPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      for (int i = 0; i < dotCount; i++) {
        final angle = (i / dotCount) * 2 * math.pi;
        final pos = Offset(
          center.dx + math.cos(angle) * radius,
          center.dy + math.sin(angle) * radius,
        );
        canvas.drawCircle(pos, i % 3 == 0 ? 1.8 : 1.1, dotPaint);
      }
    } else {
      final arcPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      final sweep = (2 * math.pi) / dotCount;
      for (int i = 0; i < dotCount; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          i * sweep,
          sweep * 0.48,
          false,
          arcPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PrecisionOrbitPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.dotCount != dotCount ||
      oldDelegate.dotted != dotted;
}
