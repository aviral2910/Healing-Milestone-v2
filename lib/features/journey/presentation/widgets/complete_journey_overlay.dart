import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:healing_milestones/shared/utils/share_utils.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

import '../../data/providers/journey_providers.dart';
import '../../data/providers/paginated_journey_milestones_provider.dart';

class CompleteJourneyOverlay extends ConsumerStatefulWidget {
  final String journeyId;
  final String? journeyTitle;
  final int? checkInCount;
  final bool canShare;

  const CompleteJourneyOverlay({
    super.key,
    required this.journeyId,
    this.journeyTitle,
    this.checkInCount,
    this.canShare = false,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String journeyId,
    String? journeyTitle,
    int? checkInCount,
    bool canShare = false,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CompleteJourneyOverlay(
        journeyId: journeyId,
        journeyTitle: journeyTitle,
        checkInCount: checkInCount,
        canShare: canShare,
      ),
    );
  }

  @override
  ConsumerState<CompleteJourneyOverlay> createState() =>
      _CompleteJourneyOverlayState();
}

class _CompleteJourneyOverlayState extends ConsumerState<CompleteJourneyOverlay>
    with SingleTickerProviderStateMixin {
  static const List<String> _promptStarters = [
    "I'm proud that I ",
    'What helped me most was ',
    'To anyone starting this path: ',
  ];

  final _contentController = TextEditingController();
  late final AnimationController _celebrateController;
  bool _isSubmitting = false;
  bool _isCompleted = false;
  String _savedReflection = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _celebrateController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
  }

  @override
  void dispose() {
    _celebrateController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _applyPromptStarter(String starter) {
    HapticFeedback.selectionClick();
    final current = _contentController.text.trim();
    final next = current.isEmpty ? starter : '$current\n$starter';
    _contentController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    if (_error != null) {
      setState(() => _error = null);
    } else {
      setState(() {});
    }
  }

  Future<void> _submit() async {
    final text = _contentController.text.trim();
    if (text.isEmpty) {
      HapticFeedback.lightImpact();
      setState(() {
        _error = 'Write a short closing reflection to seal this chapter.';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final repo = ref.read(journeyRepositoryProvider);
      await repo.completeJourney(widget.journeyId, text);

      ref.invalidate(paginatedJourneyMilestonesProvider(widget.journeyId));
      ref.invalidate(myJourneysProvider);
      ref.invalidate(userJourneysProvider);
      ref.invalidate(recommendedMilestonesProvider);
      ref.invalidate(followingMilestonesProvider);

      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _isSubmitting = false;
        _isCompleted = true;
        _savedReflection = text;
      });
      _celebrateController.repeat();
    } catch (e) {
      if (mounted) {
        HapticFeedback.lightImpact();
        setState(() {
          _isSubmitting = false;
          _error = 'Could not complete journey right now. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final highlight =
        Color.lerp(primary, Colors.white, isDark ? 0.36 : 0.22) ?? primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.12 : 0.09,
    );
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: hairline)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 360),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _isCompleted
                  ? _buildCelebrationView(
                      theme: theme,
                      isDark: isDark,
                      primary: primary,
                      highlight: highlight,
                      hairline: hairline,
                    )
                  : _buildReflectionForm(
                      theme: theme,
                      isDark: isDark,
                      primary: primary,
                      highlight: highlight,
                      hairline: hairline,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReflectionForm({
    required ThemeData theme,
    required bool isDark,
    required Color primary,
    required Color highlight,
    required Color hairline,
  }) {
    final title = widget.journeyTitle?.trim();
    final charCount = _contentController.text.length;

    return Column(
      key: const ValueKey('reflection_form'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(100),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Header row — clean editorial typography, no nested context boxes
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CLOSING CHAPTER',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Complete This Journey',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                    ),
                  ),
                  if (title != null && title.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.checkInCount != null && widget.checkInCount! > 0
                          ? '$title  ·  ${widget.checkInCount} ${widget.checkInCount == 1 ? 'step' : 'steps'}'
                          : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
              icon: Icon(
                Icons.close_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),

        const SizedBox(height: 14),
        Text(
          'Take a quiet moment to honor how far you’ve come. Your reflection seals this journey on your timeline.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.48,
          ),
        ),

        // Calm horizontal starter chips (no wrapping clutter)
        const SizedBox(height: 14),
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: _promptStarters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final starter = _promptStarters[idx];
              return InkWell(
                onTap: _isSubmitting ? null : () => _applyPromptStarter(starter),
                borderRadius: BorderRadius.circular(100),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.055 : 0.04,
                    ),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: hairline),
                  ),
                  child: Center(
                    child: Text(
                      starter.trimRight(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.78,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // Styled multiline reflection container (immune to global InputDecorationTheme)
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(15, 13, 15, 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.05 : 0.035,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _error != null
                  ? theme.colorScheme.error.withValues(alpha: 0.7)
                  : hairline,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TextField(
                controller: _contentController,
                enabled: !_isSubmitting,
                maxLines: 5,
                minLines: 4,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) {
                  if (_error != null) {
                    setState(() => _error = null);
                  } else {
                    setState(() {});
                  }
                },
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                decoration: InputDecoration.collapsed(
                  hintText: 'Write your closing reflection...',
                  hintStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.55,
                    ),
                  ),
                ),
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 6),
              Text(
                '$charCount / 1000',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.65,
                  ),
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),

        if (_error != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 16,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _isSubmitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: theme.colorScheme.onPrimary,
              disabledBackgroundColor: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.12 : 0.10,
              ),
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: AppLoader.small(),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.verified_rounded, size: 18),
                      SizedBox(width: 8),
                      Text(
                        'Seal & Complete Journey',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildCelebrationView({
    required ThemeData theme,
    required bool isDark,
    required Color primary,
    required Color highlight,
    required Color hairline,
  }) {
    final title = widget.journeyTitle?.trim();

    return Column(
      key: const ValueKey('celebration_view'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(100),
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Animated themed seal emblem with soft floating sparkles
        SizedBox(
          width: 148,
          height: 112,
          child: AnimatedBuilder(
            animation: _celebrateController,
            builder: (context, child) {
              final t = _celebrateController.value;
              final pulse = 1.0 + math.sin(t * math.pi * 2) * 0.045;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CelebrationSparklesPainter(
                        progress: t,
                        primary: primary,
                        highlight: highlight,
                      ),
                    ),
                  ),
                  Transform.scale(
                    scale: pulse,
                    child: child,
                  ),
                ],
              );
            },
            child: Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    highlight.withValues(alpha: isDark ? 0.28 : 0.20),
                    primary.withValues(alpha: isDark ? 0.16 : 0.11),
                  ],
                ),
                border: Border.all(
                  color: primary.withValues(alpha: 0.55),
                  width: 1.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: isDark ? 0.28 : 0.20),
                    blurRadius: 24,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Icon(Icons.verified_rounded, size: 40, color: primary),
            ),
          ),
        ),

        const SizedBox(height: 6),
        Text(
          'CHAPTER COMPLETE',
          style: theme.textTheme.labelSmall?.copyWith(
            color: primary,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            fontSize: 10.5,
          ),
        ),
        const SizedBox(height: 8),

        Text(
          title != null && title.isNotEmpty ? title : 'Journey Completed',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.35,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'You saw this chapter through. It stays honored on your path, and you can resume it anytime.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),

        if (_savedReflection.isNotEmpty) ...[
          const SizedBox(height: 18),
          Container(
            height: 0.75,
            width: 56,
            color: primary.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '“$_savedReflection”',
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.86),
                height: 1.55,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            height: 0.75,
            width: 56,
            color: primary.withValues(alpha: 0.35),
          ),
        ],

        const SizedBox(height: 20),
        Row(
          children: [
            if (widget.canShare && title != null && title.isNotEmpty) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop(true);
                    showJourneyShareOptions(
                      context,
                      widget.journeyId,
                      title,
                      isMine: true,
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurface,
                    side: BorderSide(color: hairline),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  icon: const Icon(Icons.share_outlined, size: 17),
                  label: const Text(
                    'Share',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Done',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CelebrationSparklesPainter extends CustomPainter {
  final double progress;
  final Color primary;
  final Color highlight;

  const _CelebrationSparklesPainter({
    required this.progress,
    required this.primary,
    required this.highlight,
  });

  static const List<(double, double, double, double, bool)> _sparks = [
    (0.18, 0.28, 4.2, 0.00, true),
    (0.84, 0.24, 3.6, 0.22, false),
    (0.12, 0.66, 3.0, 0.45, false),
    (0.88, 0.68, 4.4, 0.65, true),
    (0.30, 0.14, 2.8, 0.80, false),
    (0.72, 0.84, 3.2, 0.35, true),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (nx, ny, radius, phase, useHighlight) in _sparks) {
      final wave = (progress + phase) % 1.0;
      final twinkle = math.sin(wave * math.pi).clamp(0.0, 1.0);
      final dy = -math.sin(wave * math.pi) * 6.0;
      final center = Offset(size.width * nx, size.height * ny + dy);
      final color = (useHighlight ? highlight : primary).withValues(
        alpha: 0.25 + twinkle * 0.65,
      );
      final paint = Paint()..color = color;

      // Subtle 4-point star
      final r = radius * (0.7 + twinkle * 0.45);
      final path = Path()
        ..moveTo(center.dx, center.dy - r)
        ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
        ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
        ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
        ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationSparklesPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primary != primary ||
      oldDelegate.highlight != highlight;
}
