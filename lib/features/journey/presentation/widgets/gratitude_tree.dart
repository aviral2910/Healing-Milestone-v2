import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

/// Hydration level of the user's Gratitude Tree.
/// - [fresh]: watered today or yesterday (full lush emerald crown, golden blossoms, fireflies)
/// - [thirsty]: 2-3 days missed (grace period: canopy thins slightly, muted sage-olive, wilting buds)
/// - [dry]: 4+ days missed (most canopy sheds to expose bare curved walnut branches, just a few
///          sparse dry tufts cling on, fallen dry leaves rest on dusty soil, -5/day decay to floor 20)
enum TreeHydration {
  fresh,
  thirsty,
  dry;

  static TreeHydration fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'thirsty':
        return TreeHydration.thirsty;
      case 'dry':
        return TreeHydration.dry;
      default:
        return TreeHydration.fresh;
    }
  }

  String get label {
    switch (this) {
      case TreeHydration.fresh:
        return 'Fresh';
      case TreeHydration.thirsty:
        return 'Thirsty';
      case TreeHydration.dry:
        return 'Dry';
    }
  }

  double get drynessTarget {
    switch (this) {
      case TreeHydration.fresh:
        return 0.0;
      case TreeHydration.thirsty:
        return 0.42;
      case TreeHydration.dry:
        return 1.0;
    }
  }
}

/// Discrete visual growth milestones mapped to clean keyframes in `gratitude_tree.json`
/// (240 total frames @ 30fps: frames 0..150 = growth, frames 150..240 = seamless idle sway loop).
enum GratitudeTreeStage {
  seed(
    label: 'Seed',
    sampleScore: 10,
    stopFrame: 10,
    title: 'A seed is planted',
    subtitle: 'Your gratitude journey begins here.',
  ),
  sapling(
    label: 'Sapling',
    sampleScore: 25,
    stopFrame: 34,
    title: 'Your sapling is taking root',
    subtitle: 'Keep checking in to help it grow.',
  ),
  youngTree(
    label: 'Young',
    sampleScore: 50,
    stopFrame: 75,
    title: 'Growing stronger each day',
    subtitle: 'New branches are reaching upward.',
  ),
  lushTree(
    label: 'Lush',
    sampleScore: 70,
    stopFrame: 108,
    title: 'Your canopy is thriving',
    subtitle: 'Steady gratitude builds deep roots.',
  ),
  blossoming(
    label: 'Budding',
    sampleScore: 88,
    stopFrame: 132,
    title: 'Golden buds are opening',
    subtitle: 'Almost in full radiant bloom.',
  ),
  fullBloom(
    label: 'Bloom',
    sampleScore: 100,
    stopFrame: 150,
    title: 'Your tree is blooming',
    subtitle: 'Gratitude grows here.',
  );

  static const double totalFrames = 240.0;
  static const double growEndProgress = 150.0 / totalFrames;

  final String label;
  final int sampleScore;
  final int stopFrame;
  final String title;
  final String subtitle;

  const GratitudeTreeStage({
    required this.label,
    required this.sampleScore,
    required this.stopFrame,
    required this.title,
    required this.subtitle,
  });

  double get stopProgress => stopFrame / totalFrames;

  int get minScore {
    switch (this) {
      case GratitudeTreeStage.seed:
        return 0;
      case GratitudeTreeStage.sapling:
        return 20;
      case GratitudeTreeStage.youngTree:
        return 40;
      case GratitudeTreeStage.lushTree:
        return 60;
      case GratitudeTreeStage.blossoming:
        return 80;
      case GratitudeTreeStage.fullBloom:
        return 95;
    }
  }

  int? get nextThreshold {
    switch (this) {
      case GratitudeTreeStage.seed:
        return 20;
      case GratitudeTreeStage.sapling:
        return 40;
      case GratitudeTreeStage.youngTree:
        return 60;
      case GratitudeTreeStage.lushTree:
        return 80;
      case GratitudeTreeStage.blossoming:
        return 95;
      case GratitudeTreeStage.fullBloom:
        return null;
    }
  }

  GratitudeTreeStage? get nextStage {
    final idx = GratitudeTreeStage.values.indexOf(this);
    if (idx + 1 < GratitudeTreeStage.values.length) {
      return GratitudeTreeStage.values[idx + 1];
    }
    return null;
  }

  String titleFor(TreeHydration hydration) {
    switch (hydration) {
      case TreeHydration.fresh:
        return title;
      case TreeHydration.thirsty:
        return 'Your tree feels thirsty';
      case TreeHydration.dry:
        return 'Your tree has shed its leaves';
    }
  }

  String subtitleFor(TreeHydration hydration) {
    switch (hydration) {
      case TreeHydration.fresh:
        return subtitle;
      case TreeHydration.thirsty:
        return 'Water it today to keep its canopy lush.';
      case TreeHydration.dry:
        return 'Hold to revive and bring it back into bloom.';
    }
  }

  static GratitudeTreeStage fromScore(int score) {
    final s = score.clamp(0, 100);
    if (s < 20) return GratitudeTreeStage.seed;
    if (s < 40) return GratitudeTreeStage.sapling;
    if (s < 60) return GratitudeTreeStage.youngTree;
    if (s < 80) return GratitudeTreeStage.lushTree;
    if (s < 95) return GratitudeTreeStage.blossoming;
    return GratitudeTreeStage.fullBloom;
  }
}

/// Per-layer shedding & natural drying spec.
/// Layers with [shedCompleteAt] <= 1.0 fully shed away when dry, exposing the bare curved walnut
/// branches underneath. A few clinging layers ([minDryOpacity] > 0) shrink into small sparse
/// wilted tufts on the bare boughs.
class _FoliageDrySpec {
  final String layerName;
  final String gradName;
  final List<Color> dryStops;
  final double shedStart;
  final double shedEnd;
  final double minDryScale;
  final double minDryOpacity;

  const _FoliageDrySpec(
    this.layerName,
    this.gradName,
    this.dryStops, {
    required this.shedStart,
    required this.shedEnd,
    this.minDryScale = 0.15,
    this.minDryOpacity = 0.0,
  });
}

class GratitudeTree extends StatefulWidget {
  final int gratitudeScore;
  final TreeHydration hydration;
  final int replayTrigger;
  final int waterTrigger;
  final double size;

  /// Live 0.0..1.0 press-and-hold pour progress driving real-time rain droplets & halo ring.
  final ValueListenable<double>? pourProgress;

  /// When true (Today & needs water), holding directly on the tree also pours water.
  final bool canHoldToPour;
  final VoidCallback? onPourHoldStart;
  final VoidCallback? onPourHoldEnd;

  /// Called when the user taps or brushes the canopy so the host can surface a calm whisper.
  final VoidCallback? onCanopyInteract;

  /// Incremented when daily watering completes to release a celebratory blossom & "+5" shimmer.
  final int rewardTrigger;

  /// Incremented on gentle cues (e.g., quick tap on button or tapping "Watered today").
  final int nudgeTrigger;

  const GratitudeTree({
    super.key,
    required this.gratitudeScore,
    this.hydration = TreeHydration.fresh,
    this.replayTrigger = 0,
    this.waterTrigger = 0,
    this.size = 268.0,
    this.pourProgress,
    this.canHoldToPour = false,
    this.onPourHoldStart,
    this.onPourHoldEnd,
    this.onCanopyInteract,
    this.rewardTrigger = 0,
    this.nudgeTrigger = 0,
  });

  @override
  State<GratitudeTree> createState() => _GratitudeTreeState();
}

class _GratitudeTreeState extends State<GratitudeTree>
    with TickerProviderStateMixin {
  static const int _blossomCount = 11;
  static const int _moteCount = 7;
  static const int _rimLeafCount = 7;

  /// Beat 1 duration: water droplets fall and soak into soil BEFORE regrow/bloom begins.
  static const Duration _waterSoakDelay = Duration(milliseconds: 1220);

  /// Shortened finish splash when the user just completed a live Press-and-Hold pour.
  static const Duration _postPourSoakDelay = Duration(milliseconds: 420);

  /// Clean sky corridor right below the AppBar so clouds gather & rain above even the tallest Lush/Bloom crown.
  static const double _skyHeadroom = 14.0;

  /// Staggered wave shedding (dryness 0 -> 1) and wave regrow (dryness 1 -> 0):
  /// - Outer & upper clouds shed completely so bare curved walnut branches are cleanly exposed!
  /// - Only 3 tiny sparse wilted tufts cling weakly to branch tips at full Dry.
  static const List<_FoliageDrySpec> _foliageSpecs = [
    // Back shadow clouds: shed completely to leave clean bare branch silhouettes
    _FoliageDrySpec('BackCrown', 'BackLeafGrad', [Color(0xFF6B6540), Color(0xFF43412B)], shedStart: 0.35, shedEnd: 0.72),
    _FoliageDrySpec('BackLeftMid', 'BackLeafGrad', [Color(0xFF6A623E), Color(0xFF413F29)], shedStart: 0.40, shedEnd: 0.78),
    _FoliageDrySpec('BackRightMid', 'BackLeafGrad', [Color(0xFF6E633F), Color(0xFF44402A)], shedStart: 0.42, shedEnd: 0.80),
    _FoliageDrySpec('BackLeftLow', 'BackLeafGrad', [Color(0xFF635E3C), Color(0xFF3D3B27)], shedStart: 0.38, shedEnd: 0.76),
    _FoliageDrySpec('BackRightLow', 'BackLeafGrad', [Color(0xFF66603D), Color(0xFF3F3D28)], shedStart: 0.40, shedEnd: 0.78),
    _FoliageDrySpec('BackLeftInner', 'BackLeafGrad', [Color(0xFF67613E), Color(0xFF403E29)], shedStart: 0.48, shedEnd: 0.86),
    _FoliageDrySpec('BackRightInner', 'BackLeafGrad', [Color(0xFF6A623E), Color(0xFF423F29)], shedStart: 0.50, shedEnd: 0.88),
    _FoliageDrySpec('BackCenter', 'BackLeafGrad', [Color(0xFF645F3D), Color(0xFF3D3B27)], shedStart: 0.52, shedEnd: 0.90),

    // Mature outer & upper canopy: shed cleanly in waves so bare boughs & fine twigs shine through!
    _FoliageDrySpec('MidCrownPeak', 'MidLeafGrad', [Color(0xFF9E945B), Color(0xFF6E693F)], shedStart: 0.25, shedEnd: 0.64),
    _FoliageDrySpec('MidLeftOuter', 'MidLeafGrad', [Color(0xFF8B844F), Color(0xFF5D5936)], shedStart: 0.32, shedEnd: 0.70),
    _FoliageDrySpec('MidRightOuter', 'MidLeafGrad', [Color(0xFF9A844C), Color(0xFF695B34)], shedStart: 0.35, shedEnd: 0.73),
    _FoliageDrySpec('MidLeftUpper', 'MidLeafGrad', [Color(0xFF928852), Color(0xFF635E38)], shedStart: 0.42, shedEnd: 0.80),
    _FoliageDrySpec('MidCrownCenter', 'MidLeafGrad', [Color(0xFFA09156), Color(0xFF6E643B)], shedStart: 0.48, shedEnd: 0.86),
    _FoliageDrySpec('MidLeftCore', 'MidLeafGrad', [Color(0xFF847E4D), Color(0xFF595534)], shedStart: 0.52, shedEnd: 0.90),
    _FoliageDrySpec('MidRightCore', 'MidLeafGrad', [Color(0xFF8F834F), Color(0xFF615935)], shedStart: 0.54, shedEnd: 0.92),

    // Sparse clinging dry tuft on upper-right mature bough (shrinks down to 0.36x sparse tuft!)
    _FoliageDrySpec(
      'MidRightUpper',
      'MidLeafGrad',
      [Color(0xFFA88B50), Color(0xFF755F36)],
      shedStart: 0.35,
      shedEnd: 1.0,
      minDryScale: 0.36,
      minDryOpacity: 0.82,
    ),

    // Young tree crown: YoungRight sheds, YoungLeft & YoungTop shrink into tiny sparse dry tufts
    _FoliageDrySpec('YoungRight', 'YoungLeafGrad', [Color(0xFF96854E), Color(0xFF665B35)], shedStart: 0.45, shedEnd: 0.86),
    _FoliageDrySpec(
      'YoungLeft',
      'YoungLeafGrad',
      [Color(0xFF998952), Color(0xFF6A5E37)],
      shedStart: 0.40,
      shedEnd: 1.0,
      minDryScale: 0.38,
      minDryOpacity: 0.85,
    ),
    _FoliageDrySpec(
      'YoungTop',
      'YoungLeafGrad',
      [Color(0xFFA99559), Color(0xFF74663C)],
      shedStart: 0.45,
      shedEnd: 1.0,
      minDryScale: 0.34,
      minDryOpacity: 0.78,
    ),
  ];

  /// Bright sunlit top tufts shed first (already thinning at Thirsty, completely gone by Dry).
  static const List<(String, String)> _sunTuftLayers = [
    ('YoungSun', 'YoungLeafGrad'),
    ('SunTuft1', 'SunGrad'),
    ('SunTuft2', 'SunGrad'),
    ('SunTuft3', 'SunGrad'),
    ('SunTuft4', 'SunGrad'),
    ('SunTuft5', 'SunGrad'),
    ('SunTuft6', 'SunGrad'),
  ];

  late final AnimationController _lottieController;
  late final AnimationController _breezeController;
  late final AnimationController _drynessController;
  late final AnimationController _waterController;
  late final AnimationController _perkController;
  late final AnimationController _pourLoopController;
  late final AnimationController _gustController;
  late final AnimationController _brushReturnController;
  late final AnimationController _particleController;
  late final AnimationController _rewardController;
  late final AnimationController _cloudClearController;

  final math.Random _rng = math.Random();
  final Stopwatch _particleClock = Stopwatch()..start();
  final List<_CanopyParticle> _particles = [];

  bool _isLoaded = false;
  int _transitionToken = 0;
  int _waterSequenceToken = 0;
  bool _hadLivePour = false;
  bool _holdingTreeForPour = false;

  double _gustDirection = 1.0;
  double _brushTilt = 0.0;
  double _brushReturnStart = 0.0;
  double _brushAccumDistance = 0.0;
  double _brushTotalDistance = 0.0;
  int _lastBrushHapticMs = 0;

  @override
  void initState() {
    super.initState();
    _lottieController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );
    _breezeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6400),
    )..repeat();
    _drynessController = AnimationController(
      vsync: this,
      value: widget.hydration.drynessTarget,
      duration: const Duration(milliseconds: 2600),
    );
    _waterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
    _perkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _pourLoopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
    _gustController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _brushReturnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..addListener(_pruneExpiredParticles);
    _rewardController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1550),
    );
    _cloudClearController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
    );

    widget.pourProgress?.addListener(_onPourProgressChanged);
  }

  void _onPourProgressChanged() {
    final p = widget.pourProgress?.value ?? 0.0;
    if (p > 0.005) {
      if (p >= 0.55) {
        _hadLivePour = true;
      }
      if (!_pourLoopController.isAnimating) {
        _pourLoopController.repeat();
      }
    } else if (_pourLoopController.isAnimating) {
      _pourLoopController.stop();
    }
  }

  void _pruneExpiredParticles() {
    if (_particles.isEmpty) {
      if (_particleController.isAnimating) {
        _particleController.stop();
      }
      return;
    }
    final nowMs = _particleClock.elapsedMilliseconds;
    _particles.removeWhere((p) => nowMs - p.birthMs >= p.lifeMs);
    if (_particles.isEmpty && _particleController.isAnimating) {
      _particleController.stop();
    }
  }

  void _ensureParticleTicker() {
    if (_particles.isNotEmpty && !_particleController.isAnimating) {
      _particleController.repeat();
    }
  }

  List<Color> _activeCanopyPalette() {
    final dryness = _drynessController.value;
    final stage = GratitudeTreeStage.fromScore(widget.gratitudeScore);
    if (dryness > 0.65) {
      return const [
        Color(0xFFC4A060),
        Color(0xFFA88B50),
        Color(0xFF9C7B44),
        Color(0xFFD6B26B),
      ];
    }
    if (dryness > 0.25) {
      return const [
        Color(0xFF8FB87A),
        Color(0xFFB5AA6E),
        Color(0xFFE6C56B),
        Color(0xFF72A368),
      ];
    }
    if (stage == GratitudeTreeStage.blossoming ||
        stage == GratitudeTreeStage.fullBloom) {
      return const [
        Color(0xFF4ADE80),
        Color(0xFF6BC084),
        Color(0xFFF6D365),
        Color(0xFFFCE7A2),
        Color(0xFFE8B949),
      ];
    }
    return const [
      Color(0xFF4ADE80),
      Color(0xFF6BC084),
      Color(0xFF86EFAC),
      Color(0xFFF5D06F),
    ];
  }

  void _spawnCanopyBurst(
    Offset origin, {
    int count = 9,
    bool celebratory = false,
    bool waterSparkle = false,
  }) {
    final nowMs = _particleClock.elapsedMilliseconds;
    final palette = waterSparkle
        ? const [
            Color(0xFF7DD3FC),
            Color(0xFF38BDF8),
            Color(0xFFBAE6FD),
            Color(0xFF4ADE80),
          ]
        : _activeCanopyPalette();
    final isDry = _drynessController.value > 0.65;

    // Keep particle count bounded for steady 60fps even on rapid taps
    if (_particles.length > 42) {
      _particles.removeRange(0, _particles.length - 32);
    }

    for (int i = 0; i < count; i++) {
      final isFirefly = celebratory
          ? (i % 2 == 0)
          : waterSparkle
          ? true
          : (!isDry && i % 3 == 0);
      final angle = celebratory
          ? (-math.pi * 0.85 + (i / math.max(1, count - 1)) * math.pi * 0.70) +
                (_rng.nextDouble() - 0.5) * 0.25
          : _rng.nextDouble() * math.pi * 2;
      final speed = celebratory
          ? 28.0 + _rng.nextDouble() * 34.0
          : 16.0 + _rng.nextDouble() * 32.0;

      final vx = math.cos(angle) * speed;
      final vy = isFirefly
          ? -(18.0 + _rng.nextDouble() * 28.0)
          : (math.sin(angle) * speed * 0.6 - 12.0);

      _particles.add(
        _CanopyParticle(
          origin: origin +
              Offset(
                (_rng.nextDouble() - 0.5) * 18.0,
                (_rng.nextDouble() - 0.5) * 14.0,
              ),
          vx: vx,
          vy: vy,
          gravity: isFirefly ? -8.0 : (isDry ? 32.0 : 22.0),
          swayAmp: isFirefly ? 10.0 : (12.0 + _rng.nextDouble() * 12.0),
          swayFreq: 2.2 + _rng.nextDouble() * 2.0,
          phase: _rng.nextDouble() * math.pi * 2,
          baseRotation: _rng.nextDouble() * math.pi * 2,
          rotSpeed: (_rng.nextDouble() - 0.5) * 3.2,
          size: isFirefly
              ? (2.4 + _rng.nextDouble() * 2.4)
              : (4.6 + _rng.nextDouble() * 3.0),
          color: palette[_rng.nextInt(palette.length)],
          isLeaf: !isFirefly,
          birthMs: nowMs,
          lifeMs: celebratory
              ? (1250 + _rng.nextInt(550))
              : (1000 + _rng.nextInt(550)),
        ),
      );
    }
    _ensureParticleTicker();
  }

  void _handleTreeTap(TapUpDetails details) {
    if ((widget.pourProgress?.value ?? 0.0) > 0.05) return;
    HapticFeedback.lightImpact();

    final local = details.localPosition;
    // Clamp bursts gently inside the visual crown/tree zone
    final clampedOrigin = Offset(
      local.dx.clamp(widget.size * 0.18, widget.size * 0.82),
      local.dy.clamp(widget.size * 0.16, widget.size * 0.82),
    );
    _gustDirection = clampedOrigin.dx < widget.size * 0.5 ? 1.0 : -1.0;
    _gustController.forward(from: 0.0);
    if (!_perkController.isAnimating) {
      _perkController.forward(from: 0.0);
    }

    _spawnCanopyBurst(clampedOrigin, count: 9);
    widget.onCanopyInteract?.call();
  }

  void _handleBrushStart(DragStartDetails details) {
    if ((widget.pourProgress?.value ?? 0.0) > 0.05) return;
    _brushReturnController.stop();
    _brushAccumDistance = 0.0;
    _brushTotalDistance = 0.0;
  }

  void _handleBrushUpdate(DragUpdateDetails details) {
    if ((widget.pourProgress?.value ?? 0.0) > 0.05) return;
    final dx = details.delta.dx;
    if (dx.abs() < 0.2) return;

    setState(() {
      _brushTilt = (_brushTilt + dx * 0.00145).clamp(-0.095, 0.095);
    });

    final step = dx.abs();
    _brushAccumDistance += step;
    _brushTotalDistance += step;

    if (_brushAccumDistance >= 24.0) {
      _brushAccumDistance = 0.0;
      final local = details.localPosition;
      final clamped = Offset(
        local.dx.clamp(widget.size * 0.16, widget.size * 0.84),
        local.dy.clamp(widget.size * 0.18, widget.size * 0.78),
      );
      _spawnCanopyBurst(clamped, count: 2);

      final nowMs = _particleClock.elapsedMilliseconds;
      if (nowMs - _lastBrushHapticMs >= 165) {
        _lastBrushHapticMs = nowMs;
        HapticFeedback.selectionClick();
      }
    }
  }

  void _handleBrushEnd() {
    if (_brushTilt.abs() > 0.001) {
      _brushReturnStart = _brushTilt;
      _brushTilt = 0.0;
      _brushReturnController.forward(from: 0.0);
    }
    if (_brushTotalDistance > 30.0) {
      widget.onCanopyInteract?.call();
    }
    _brushTotalDistance = 0.0;
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    if (widget.canHoldToPour && widget.onPourHoldStart != null) {
      _holdingTreeForPour = true;
      widget.onPourHoldStart!.call();
      return;
    }
    // Already watered or viewing past -> release a warm golden firefly wave!
    HapticFeedback.lightImpact();
    _perkController.forward(from: 0.0);
    _spawnCanopyBurst(
      Offset(widget.size * 0.50, widget.size * 0.42),
      count: 12,
      celebratory: true,
    );
    widget.onCanopyInteract?.call();
  }

  void _handleLongPressEnd() {
    if (_holdingTreeForPour) {
      _holdingTreeForPour = false;
      widget.onPourHoldEnd?.call();
    }
  }

  @override
  void didUpdateWidget(covariant GratitudeTree oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.pourProgress != widget.pourProgress) {
      oldWidget.pourProgress?.removeListener(_onPourProgressChanged);
      widget.pourProgress?.addListener(_onPourProgressChanged);
      _onPourProgressChanged();
    }

    if (oldWidget.rewardTrigger != widget.rewardTrigger) {
      _rewardController.forward(from: 0.0);
      _spawnCanopyBurst(
        Offset(widget.size * 0.50, widget.size * 0.38),
        count: 14,
        celebratory: true,
      );
    }

    if (oldWidget.nudgeTrigger != widget.nudgeTrigger) {
      _perkController.forward(from: 0.0);
      _spawnCanopyBurst(
        Offset(widget.size * 0.50, widget.size * 0.36),
        count: 7,
        waterSparkle: true,
      );
    }

    final bool wateredNow = oldWidget.waterTrigger != widget.waterTrigger;
    final bool hydrationChanged = oldWidget.hydration != widget.hydration;
    final oldStage = GratitudeTreeStage.fromScore(oldWidget.gratitudeScore);
    final newStage = GratitudeTreeStage.fromScore(widget.gratitudeScore);
    final bool stageChanged = oldStage != newStage;

    if (wateredNow) {
      final bool usedLivePour = _hadLivePour;
      _hadLivePour = false;
      // 2-BEAT SEQUENCE:
      // Beat 1: Water droplets fall over bare branches & soak into soil FIRST (tree waits!).
      //         When preceded by a live Press-and-Hold cloud pour, the raincloud parts into a
      //         warm golden sunbreak while the last shower soaks in and green leaves regrow!
      _runWaterThenReviveSequence(
        targetHydration: widget.hydration,
        targetStage: newStage,
        stageChanged: stageChanged,
        soakDelay: usedLivePour ? _postPourSoakDelay : _waterSoakDelay,
        triggerCloudClear: usedLivePour,
      );
      return;
    }

    if (hydrationChanged) {
      _waterSequenceToken++;
      _drynessController.animateTo(
        widget.hydration.drynessTarget,
        duration: const Duration(milliseconds: 1800),
        curve: Curves.easeInOutCubic,
      );
      if (_isLoaded && newStage == GratitudeTreeStage.fullBloom) {
        _syncFullBloomIdleLoop(widget.hydration);
      }
    }

    if (!_isLoaded) return;

    if (oldWidget.replayTrigger != widget.replayTrigger) {
      _playToStage(newStage, fromZero: true);
      return;
    }

    if (stageChanged) {
      _playToStage(newStage, fromZero: false);
    }
  }

  Future<void> _runWaterThenReviveSequence({
    required TreeHydration targetHydration,
    required GratitudeTreeStage targetStage,
    required bool stageChanged,
    Duration soakDelay = _waterSoakDelay,
    bool triggerCloudClear = false,
  }) async {
    final seqToken = ++_waterSequenceToken;

    // Beat 1: Water showers onto the branches and ripples into the roots
    _waterController.forward(from: 0.0);
    if (triggerCloudClear) {
      _cloudClearController.forward(from: 0.0);
    }

    await Future<void>.delayed(soakDelay);
    if (!mounted || seqToken != _waterSequenceToken) return;

    // If triggered externally (e.g., UAT Test Water / check-in), part the shower cloud into sunbreak
    if (!triggerCloudClear) {
      _cloudClearController.forward(from: 0.0);
    }

    // Beat 2: Water has finished soaking in -> perk up, regrow green leaves wave-by-wave -> bloom!
    _perkController.forward(from: 0.0);

    final reviveFuture = _drynessController.animateTo(
      targetHydration.drynessTarget,
      duration: const Duration(milliseconds: 2700),
      curve: Curves.easeInOutCubic,
    );

    if (_isLoaded) {
      if (stageChanged) {
        await _playToStage(targetStage, fromZero: false);
      } else if (targetStage == GratitudeTreeStage.fullBloom) {
        await reviveFuture;
        if (!mounted || seqToken != _waterSequenceToken) return;
        _syncFullBloomIdleLoop(targetHydration);
      }
    }
  }

  void _syncFullBloomIdleLoop(TreeHydration hydration) {
    if (hydration == TreeHydration.dry) {
      _lottieController.stop();
      _lottieController.value = GratitudeTreeStage.growEndProgress;
    } else {
      final periodMs = hydration == TreeHydration.thirsty ? 7600 : 5600;
      _lottieController.repeat(
        min: GratitudeTreeStage.growEndProgress,
        max: 1.0,
        period: Duration(milliseconds: periodMs),
      );
    }
  }

  Future<void> _playToStage(
    GratitudeTreeStage stage, {
    required bool fromZero,
  }) async {
    final token = ++_transitionToken;
    final target = stage.stopProgress;

    _lottieController.stop();
    if (fromZero) {
      _lottieController.value = 0.0;
    } else if (_lottieController.value > GratitudeTreeStage.growEndProgress) {
      _lottieController.value = GratitudeTreeStage.growEndProgress;
    }

    final current = _lottieController.value;
    final distance = (target - current).abs();

    if (distance > 0.002) {
      final durationMs =
          (distance / GratitudeTreeStage.growEndProgress * 6800)
              .round()
              .clamp(1150, 6800);

      try {
        await _lottieController.animateTo(
          target,
          duration: Duration(milliseconds: durationMs),
          curve: Curves.easeInOutSine,
        );
      } catch (_) {
        return;
      }
    } else {
      _lottieController.value = target;
    }

    if (!mounted || token != _transitionToken) return;

    if (stage == GratitudeTreeStage.fullBloom) {
      _syncFullBloomIdleLoop(widget.hydration);
    }
  }

  static int _lerpInt(int? a, int? b, double t) {
    final start = (a ?? 100).toDouble();
    final end = (b ?? a ?? 100).toDouble();
    return (start + (end - start) * t).round().clamp(0, 100);
  }

  static Offset _lerpOffset(Offset? a, Offset? b, double t) {
    final start = a ?? const Offset(1, 1);
    final end = b ?? start;
    return Offset(
      start.dx + (end.dx - start.dx) * t,
      start.dy + (end.dy - start.dy) * t,
    );
  }

  static double _lerpDouble(double? a, double? b, double t) {
    final start = a ?? 0.0;
    final end = b ?? start;
    return start + (end - start) * t;
  }

  static List<Color> _blendGradientStops(
    List<Color>? originals,
    List<Color> dryTargets,
    double t,
  ) {
    if (originals == null || originals.isEmpty) return dryTargets;
    final count = originals.length;
    return List<Color>.generate(count, (i) {
      final targetIdx = dryTargets.length == 1
          ? 0
          : ((i * (dryTargets.length - 1)) / math.max(1, count - 1)).round();
      return Color.lerp(originals[i], dryTargets[targetIdx], t) ?? originals[i];
    });
  }

  /// Authentic leaf-shedding & natural regrow via Lottie ValueDelegates:
  /// - Trunk & branches stay 100% pure untouched natural walnut bark.
  /// - Outer & upper foliage sheds completely when Dry -> exposing real bare curved branches!
  /// - Only 3 tiny sparse dry tufts cling weakly to branch tips at Dry.
  /// - On Revival (dryness 1.0 -> 0.0): green canopy regrows wave-by-wave FIRST,
  ///   then blossoms unfurl & golden glow/fireflies ignite LAST!
  LottieDelegates? _buildHydrationDelegates(double dryness) {
    if (dryness <= 0.005) return null;

    // Color dry progress is gentle at Thirsty (pale muted sage) and warm dry olive-straw at Dry
    final double colorDryT = Curves.easeIn.transform(dryness).clamp(0.0, 1.0);
    // Sunlit tufts & rim leaves shed early (gone by dryness 0.68)
    final double sunTuftAlive = (1.0 - dryness / 0.68).clamp(0.0, 1.0);
    // Blossoms stay completely gone until canopy is mostly regrown (appear only when dryness < 0.34!)
    final double blossomAlive = (1.0 - dryness / 0.34).clamp(0.0, 1.0);
    final double blossomScale = (0.20 + 0.80 * Curves.easeOutBack.transform(blossomAlive).clamp(0.0, 1.1)).clamp(0.20, 1.05);
    // Golden crown halo & fireflies relight right at the finale (dryness < 0.28)
    final double glowAlive = (1.0 - dryness / 0.28).clamp(0.0, 1.0);

    final delegates = <ValueDelegate<dynamic>>[];

    // 1. Staggered foliage shedding (reveals bare curved walnut branches when Dry!)
    for (final spec in _foliageSpecs) {
      final double span = math.max(0.05, spec.shedEnd - spec.shedStart);
      final double shedT = ((dryness - spec.shedStart) / span).clamp(0.0, 1.0);
      final double easedShed = Curves.easeInOut.transform(shedT);

      final double opacityMult =
          1.0 - (1.0 - spec.minDryOpacity) * easedShed;
      final double scaleMult =
          1.0 - (1.0 - spec.minDryScale) * easedShed;

      delegates.add(
        ValueDelegate.gradientColor(
          [spec.layerName, '**', spec.gradName],
          callback: (info) =>
              _blendGradientStops(info.startValue, spec.dryStops, colorDryT),
        ),
      );
      delegates.add(
        ValueDelegate.transformOpacity(
          [spec.layerName],
          callback: (info) {
            final base = _lerpInt(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return (base * opacityMult).round().clamp(0, 100);
          },
        ),
      );
      delegates.add(
        ValueDelegate.transformScale(
          [spec.layerName],
          callback: (info) {
            final base = _lerpOffset(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return Offset(base.dx * scaleMult, base.dy * scaleMult);
          },
        ),
      );
    }

    // 2. Sunlit top puffs shed early so canopy looks visibly thinner even when Thirsty
    for (final (layerName, gradName) in _sunTuftLayers) {
      delegates.add(
        ValueDelegate.gradientColor(
          [layerName, '**', gradName],
          callback: (info) => _blendGradientStops(
            info.startValue,
            const [Color(0xFFB5AA6E), Color(0xFF837B4A)],
            colorDryT,
          ),
        ),
      );
      delegates.add(
        ValueDelegate.transformOpacity(
          [layerName],
          callback: (info) {
            final base = _lerpInt(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return (base * sunTuftAlive).round().clamp(0, 100);
          },
        ),
      );
      delegates.add(
        ValueDelegate.transformScale(
          [layerName],
          callback: (info) {
            final base = _lerpOffset(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            final s = 0.25 + 0.75 * sunTuftAlive;
            return Offset(base.dx * s, base.dy * s);
          },
        ),
      );
    }

    // 3. Outer rim leaves shed early
    for (int i = 0; i < _rimLeafCount; i++) {
      final layer = 'RimLeaf_$i';
      delegates.add(
        ValueDelegate.color(
          [layer, '**', 'LeafFill'],
          callback: (info) {
            final orig = info.startValue ?? const Color(0xFF6BC084);
            return Color.lerp(orig, const Color(0xFFA29258), colorDryT) ?? orig;
          },
        ),
      );
      delegates.add(
        ValueDelegate.transformOpacity(
          [layer],
          callback: (info) {
            final base = _lerpInt(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return (base * sunTuftAlive).round().clamp(0, 100);
          },
        ),
      );
    }

    // 4. Sapling twin leaves droop dramatically downward & curl/pale when dry
    for (final (layer, droopDeg) in const [
      ('SaplingLeafLeft', -34.0),
      ('SaplingLeafRight', 34.0),
    ]) {
      delegates.add(
        ValueDelegate.gradientColor(
          [layer, '**', 'SaplingLeafGrad'],
          callback: (info) => _blendGradientStops(
            info.startValue,
            const [Color(0xFFAEA164), Color(0xFF726B3E)],
            colorDryT,
          ),
        ),
      );
      delegates.add(
        ValueDelegate.transformRotation(
          [layer],
          callback: (info) {
            final base = _lerpDouble(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return base + droopDeg * dryness;
          },
        ),
      );
      delegates.add(
        ValueDelegate.transformScale(
          [layer],
          callback: (info) {
            final base = _lerpOffset(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            final sx = 1.0 - 0.24 * dryness;
            final sy = 1.0 - 0.16 * dryness;
            return Offset(base.dx * sx, base.dy * sy);
          },
        ),
      );
    }
    delegates.add(
      ValueDelegate.strokeColor(
        const ['SaplingStemLayer', 'SaplingStem', 'StemStroke'],
        callback: (info) {
          final orig = info.startValue ?? const Color(0xFF64A86B);
          return Color.lerp(orig, const Color(0xFF7A754B), colorDryT) ?? orig;
        },
      ),
    );

    // 5. Mossy mound & grass dry gently into dusty dry soil & pale straw
    delegates.add(
      ValueDelegate.gradientColor(
        const ['GroundBase', 'EarthMound', 'MoundGrad'],
        callback: (info) => _blendGradientStops(
          info.startValue,
          const [Color(0xFF6B644A), Color(0xFF4B4532), Color(0xFF312D20)],
          colorDryT,
        ),
      ),
    );
    delegates.add(
      ValueDelegate.strokeColor(
        const ['ForegroundGrass', '*', 'GrassStroke'],
        callback: (info) {
          final orig = info.startValue ?? const Color(0xFF5E9355);
          return Color.lerp(orig, const Color(0xFF8E8254), colorDryT) ?? orig;
        },
      ),
    );

    // 6. Blossoms wither completely away & ONLY bloom back open LAST after leaves regrow!
    for (int i = 0; i < _blossomCount; i++) {
      final layer = 'Blossom_$i';
      delegates.add(
        ValueDelegate.transformOpacity(
          [layer],
          callback: (info) {
            final base = _lerpInt(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return (base * blossomAlive).round().clamp(0, 100);
          },
        ),
      );
      delegates.add(
        ValueDelegate.transformScale(
          [layer],
          callback: (info) {
            final base = _lerpOffset(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return Offset(base.dx * blossomScale, base.dy * blossomScale);
          },
        ),
      );
    }

    // 7. Crown glow & floating fireflies turn off when dry & relight at finale of revival
    delegates.add(
      ValueDelegate.transformOpacity(
        const ['AmbientCrownAura'],
        callback: (info) {
          final base = _lerpInt(
            info.startValue,
            info.endValue,
            info.interpolatedKeyframeProgress,
          );
          return (base * glowAlive).round().clamp(0, 100);
        },
      ),
    );
    for (int i = 0; i < _moteCount; i++) {
      delegates.add(
        ValueDelegate.transformOpacity(
          ['LightMote_$i'],
          callback: (info) {
            final base = _lerpInt(
              info.startValue,
              info.endValue,
              info.interpolatedKeyframeProgress,
            );
            return (base * glowAlive).round().clamp(0, 100);
          },
        ),
      );
    }

    return LottieDelegates(values: delegates);
  }

  @override
  void dispose() {
    widget.pourProgress?.removeListener(_onPourProgressChanged);
    _particleController.removeListener(_pruneExpiredParticles);
    _lottieController.dispose();
    _breezeController.dispose();
    _drynessController.dispose();
    _waterController.dispose();
    _perkController.dispose();
    _pourLoopController.dispose();
    _gustController.dispose();
    _brushReturnController.dispose();
    _particleController.dispose();
    _rewardController.dispose();
    _cloudClearController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final stage = GratitudeTreeStage.fromScore(widget.gratitudeScore);
    final bool isFullBloom = stage == GratitudeTreeStage.fullBloom;
    final int hour = DateTime.now().hour;
    final _TreeTimeOfDay timeOfDay = (hour >= 5 && hour < 12)
        ? _TreeTimeOfDay.morning
        : (hour >= 12 && hour < 18)
        ? _TreeTimeOfDay.day
        : _TreeTimeOfDay.evening;

    final Color baseGlow = widget.hydration == TreeHydration.dry
        ? const Color(0xFFD48B54)
        : widget.hydration == TreeHydration.thirsty
        ? const Color(0xFFCBB26A)
        : (stage == GratitudeTreeStage.blossoming || isFullBloom)
        ? theme.colorScheme.primary
        : timeOfDay == _TreeTimeOfDay.morning
        ? const Color(0xFFE9C46A)
        : timeOfDay == _TreeTimeOfDay.evening
        ? const Color(0xFFD4AF37)
        : const Color(0xFF4ADE80);

    final listenables = <Listenable>[
      _breezeController,
      _waterController,
      _perkController,
      _pourLoopController,
      _gustController,
      _brushReturnController,
      _particleController,
      _rewardController,
      _cloudClearController,
      if (widget.pourProgress != null) widget.pourProgress!,
    ];

    return SizedBox(
      width: double.infinity,
      height: widget.size + _skyHeadroom,
      child: AnimatedBuilder(
        animation: _drynessController,
        builder: (context, _) {
          final dryness = _drynessController.value;
          final lottieTree = Lottie.asset(
            'assets/animations/gratitude_tree.json',
            controller: _lottieController,
            fit: BoxFit.contain,
            delegates: _buildHydrationDelegates(dryness),
            onLoaded: (composition) {
              if (!mounted || _isLoaded) return;
              _isLoaded = true;
              _lottieController.duration = composition.duration;
              _playToStage(
                GratitudeTreeStage.fromScore(widget.gratitudeScore),
                fromZero: true,
              );
            },
          );

          return AnimatedBuilder(
            animation: Listenable.merge(listenables),
            builder: (context, child) {
              final waterProgress = _waterController.value;
              final perkProgress = _perkController.value;
              final pourVal = (widget.pourProgress?.value ?? 0.0).clamp(
                0.0,
                1.0,
              );
              final gustT = _gustController.value;
              final returnT = _brushReturnController.value;

              final Color ambientGlow =
                  Color.lerp(baseGlow, const Color(0xFF38BDF8), pourVal) ??
                  baseGlow;
              final double glowAlpha =
                  (isDark ? 0.12 : 0.09) + pourVal * (isDark ? 0.13 : 0.10);

              final double droopAngle =
                  dryness * 0.018 * (1.0 - pourVal * 0.45);
              final double breezeAmp = isFullBloom
                  ? (dryness > 0.7 ? 0.004 : 0.0)
                  : (0.013 * (1.0 - dryness * 0.65));
              final double breezeAngle =
                  math.sin(_breezeController.value * math.pi * 2) * breezeAmp;

              final double gustAngle = gustT > 0.0 && gustT < 1.0
                  ? _gustDirection *
                        math.sin(gustT * math.pi * 2.5) *
                        math.pow(1.0 - gustT, 1.8) *
                        0.055
                  : 0.0;

              final double springReturnAngle = returnT > 0.0 && returnT < 1.0
                  ? _brushReturnStart *
                        math.cos(returnT * math.pi * 1.5) *
                        math.pow(1.0 - returnT, 1.7)
                  : 0.0;

              final double perkBounce = perkProgress > 0 && perkProgress < 1
                  ? math.sin(perkProgress * math.pi) * 0.036
                  : 0.0;
              final double pourLift = pourVal * 0.022;
              final double scale =
                  (1.0 - dryness * 0.02) + perkBounce + pourLift;

              return Stack(
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                children: [
                  // Layer 1: Centered Tree Stage (shifted cleanly below the high sky corridor)
                  Positioned(
                    top: _skyHeadroom,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapUp: _handleTreeTap,
                      onHorizontalDragStart: _handleBrushStart,
                      onHorizontalDragUpdate: _handleBrushUpdate,
                      onHorizontalDragEnd: (_) => _handleBrushEnd(),
                      onHorizontalDragCancel: _handleBrushEnd,
                      onLongPressStart: _handleLongPressStart,
                      onLongPressEnd: (_) => _handleLongPressEnd(),
                      onLongPressCancel: _handleLongPressEnd,
                      child: SizedBox(
                        width: widget.size,
                        height: widget.size,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Soft time-of-day & hydration radial glow grounding the tree stage
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: RadialGradient(
                                      center: const Alignment(0, 0.08),
                                      radius: 0.54 + pourVal * 0.06,
                                      colors: [
                                        ambientGlow.withValues(
                                          alpha: glowAlpha,
                                        ),
                                        ambientGlow.withValues(
                                          alpha: glowAlpha * 0.28,
                                        ),
                                        Colors.transparent,
                                      ],
                                      stops: const [0.0, 0.55, 1.0],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Subtle time-of-day floating fireflies / morning light motes
                            if (dryness < 0.65 &&
                                stage != GratitudeTreeStage.seed)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: _AtmosphereOverlayPainter(
                                      progress: _breezeController.value,
                                      timeOfDay: timeOfDay,
                                      stage: stage,
                                      intensity: (1.0 - dryness / 0.65).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                      isDark: isDark,
                                    ),
                                  ),
                                ),
                              ),

                            // Animated living Lottie tree
                            Transform.scale(
                              scale: scale,
                              alignment: const Alignment(0, 0.84),
                              child: Transform.rotate(
                                angle:
                                    droopAngle +
                                    breezeAngle +
                                    gustAngle +
                                    _brushTilt +
                                    springReturnAngle,
                                alignment: const Alignment(0, 0.84),
                                child: child,
                              ),
                            ),

                            // Fallen dry leaves resting on the dry soil + last leaves fluttering down
                            if (dryness > 0.50 &&
                                stage != GratitudeTreeStage.seed)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: _DryLeavesPainter(
                                      progress: _breezeController.value,
                                      intensity: ((dryness - 0.50) / 0.50)
                                          .clamp(0.0, 1.0),
                                      stage: stage,
                                    ),
                                  ),
                                ),
                              ),

                            // Localized interactive leaf / petal / firefly bursts from taps & brushes
                            if (_particles.isNotEmpty)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: _CanopyBurstPainter(
                                      particles: _particles,
                                      nowMs:
                                          _particleClock.elapsedMilliseconds,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Layer 2: Full-bleed Sky & Weather Overlay (spans edge-to-edge right below the AppBar)
                  // Real-time Press-and-Hold Cloud Gathering from both screen edges -> Rain Shower
                  if (pourVal > 0.005 && !_cloudClearController.isAnimating)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _LivePourPainter(
                            pourProgress: pourVal,
                            loopProgress: _pourLoopController.value,
                            treeSize: widget.size,
                            skyHeadroom: _skyHeadroom,
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),

                  // Beat 1: Sparkling water droplet shower & root soak ripples
                  if (_waterController.isAnimating)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _WaterShowerPainter(
                            progress: waterProgress,
                            showOverheadCloud:
                                !_cloudClearController.isAnimating &&
                                pourVal <= 0.005,
                            treeSize: widget.size,
                            skyHeadroom: _skyHeadroom,
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),

                  // Finale: Raincloud parts outward toward both screen edges into a golden sunbreak
                  if (_cloudClearController.isAnimating)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _CloudClearSunbreakPainter(
                            progress: _cloudClearController.value,
                            treeSize: widget.size,
                            skyHeadroom: _skyHeadroom,
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),

                  // Celebratory floating "+5" gratitude shimmer on watering completion
                  if (_rewardController.isAnimating)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _RewardFloatPainter(
                            progress: _rewardController.value,
                            skyHeadroom: _skyHeadroom,
                            accentColor: theme.colorScheme.primary,
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
            child: lottieTree,
          );
        },
      ),
    );
  }
}

/// Paints fallen dry leaves scattered on the soil mound + sparse last leaves fluttering down.
class _DryLeavesPainter extends CustomPainter {
  final double progress;
  final double intensity;
  final GratitudeTreeStage stage;

  const _DryLeavesPainter({
    required this.progress,
    required this.intensity,
    required this.stage,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bool isSmall = stage == GratitudeTreeStage.sapling;
    final bool isYoung = stage == GratitudeTreeStage.youngTree;
    final bool hadBlossoms =
        stage == GratitudeTreeStage.blossoming ||
        stage == GratitudeTreeStage.fullBloom;

    // 1. Fallen dry leaves resting on the dry dusty earth mound at the base
    final groundLeaves = isSmall
        ? const [
            (0.43, 0.915, -0.4, 0.65, Color(0xFF9E8D54)),
            (0.56, 0.920, 0.5, 0.60, Color(0xFF837846)),
          ]
        : const [
            (0.34, 0.925, -0.35, 0.80, Color(0xFF9C7B44)),
            (0.39, 0.912, 0.45, 0.72, Color(0xFFB59656)),
            (0.45, 0.928, -0.80, 0.75, Color(0xFF847A48)),
            (0.54, 0.926, 0.62, 0.78, Color(0xFFA8874B)),
            (0.60, 0.914, -0.25, 0.70, Color(0xFF93824C)),
            (0.66, 0.925, 0.50, 0.76, Color(0xFF7C6639)),
            (0.49, 0.918, 0.15, 0.68, Color(0xFFC4A060)),
          ];

    for (final (xf, yf, rot, sc, color) in groundLeaves) {
      canvas.save();
      canvas.translate(size.width * xf, size.height * yf);
      canvas.rotate(rot);
      canvas.scale(sc, sc * 0.55); // foreshortened lying flat on the mound
      final path = Path()
        ..moveTo(0, -6.5)
        ..quadraticBezierTo(5.2, -1.5, 0, 6.5)
        ..quadraticBezierTo(-5.2, -1.5, 0, -6.5)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: intensity * 0.90),
      );
      canvas.restore();
    }

    // 2. A few last dry leaves (& wilted petals) still slowly fluttering down from bare twigs
    final fallingLeaves = isSmall
        ? const [
            (0.47, 0.74, 0.05, -12.0, 0.72, Color(0xFFAEA164)),
          ]
        : isYoung
        ? const [
            (0.42, 0.48, 0.00, -16.0, 0.80, Color(0xFF998952)),
            (0.57, 0.46, 0.50, 15.0, 0.76, Color(0xFFA99559)),
          ]
        : hadBlossoms
        ? const [
            (0.32, 0.44, 0.00, -20.0, 0.86, Color(0xFF9C7B44)),
            (0.46, 0.36, 0.28, 16.0, 0.72, Color(0xFFCFA764)),
            (0.64, 0.42, 0.60, -16.0, 0.84, Color(0xFFA88B50)),
            (0.54, 0.48, 0.84, 14.0, 0.70, Color(0xFFC29A58)),
          ]
        : const [
            (0.32, 0.44, 0.00, -20.0, 0.86, Color(0xFF9C7B44)),
            (0.50, 0.38, 0.35, 16.0, 0.82, Color(0xFFA88B50)),
            (0.66, 0.44, 0.70, -16.0, 0.80, Color(0xFF8B844F)),
          ];

    for (final (xf, syf, phase, driftX, sc, color) in fallingLeaves) {
      final t = (progress + phase) % 1.0;
      final double alpha =
          (t < 0.14
              ? t / 0.14
              : (t > 0.78 ? (1.0 - t) / 0.22 : 1.0)) *
          intensity *
          0.85;
      if (alpha <= 0.01) continue;

      final startY = size.height * syf;
      final endY = size.height * 0.90;
      final y = startY + (endY - startY) * Curves.easeIn.transform(t);
      final sway = math.sin(t * math.pi * 3.0 + phase * 6.0) * driftX;
      final x = size.width * xf + sway;
      final rot = math.sin(t * math.pi * 3.0 + phase * 5.0) * 0.7 + t * 1.4;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rot);
      canvas.scale(sc);

      final path = Path()
        ..moveTo(0, -6.5)
        ..quadraticBezierTo(5.2, -1.5, 0, 6.5)
        ..quadraticBezierTo(-5.2, -1.5, 0, -6.5)
        ..close();

      canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _DryLeavesPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.intensity != intensity ||
        oldDelegate.stage != stage;
  }
}

/// Beat 1 painter: sparkling water droplets falling from the high sky cloud & soaking ripples at roots.
class _WaterShowerPainter extends CustomPainter {
  final double progress;
  final bool showOverheadCloud;
  final double treeSize;
  final double skyHeadroom;
  final bool isDark;

  const _WaterShowerPainter({
    required this.progress,
    this.showOverheadCloud = false,
    required this.treeSize,
    required this.skyHeadroom,
    this.isDark = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final waterBright = isDark
        ? const Color(0xFF7DD3FC)
        : const Color(0xFF0284C7);
    final cx = size.width * 0.50;
    const cloudY = 29.0;
    final cloudW = treeSize * 0.48;
    const cloudH = 45.0;
    const dropStartY = cloudY + cloudH * 0.34;
    final groundY = skyHeadroom + treeSize * 0.91;

    // When watering is triggered externally (e.g., check-in or UAT Test Water), gather a brief cloud from both sides
    if (showOverheadCloud) {
      final gatherT = (progress / 0.22).clamp(0.0, 1.0);
      final gatherEased = Curves.easeOutCubic.transform(gatherT);
      final fadeOut = progress > 0.76 ? (1.0 - progress) / 0.24 : 1.0;
      final cloudAlpha = gatherEased * fadeOut;

      if (gatherT < 0.95) {
        final bankX = (size.width * 0.48) * (1.0 - gatherEased);
        final wispAlpha = (1.0 - gatherT) * gatherEased * 0.85;
        _drawStylizedCloud(
          canvas,
          center: Offset(cx - bankX, cloudY + 2.0),
          width: cloudW * 0.74,
          height: cloudH * 0.74,
          rainCharge: 0.45,
          opacity: wispAlpha,
          isDark: isDark,
        );
        _drawStylizedCloud(
          canvas,
          center: Offset(cx + bankX, cloudY + 1.0),
          width: cloudW * 0.72,
          height: cloudH * 0.72,
          rainCharge: 0.45,
          opacity: wispAlpha,
          isDark: isDark,
        );
      }

      if (cloudAlpha > 0.01) {
        _drawStylizedCloud(
          canvas,
          center: Offset(cx, cloudY),
          width: cloudW * (0.78 + 0.22 * gatherEased),
          height: cloudH * (0.78 + 0.22 * gatherEased),
          rainCharge: progress < 0.68 ? 0.88 : 0.40,
          opacity: cloudAlpha * 0.95,
          isDark: isDark,
        );
      }
    }

    const drops = [
      (-0.16, 0.56, 0.00, 0.96),
      (-0.08, 0.50, 0.05, 1.08),
      (0.00, 0.55, 0.10, 1.04),
      (0.09, 0.52, 0.04, 1.10),
      (0.16, 0.58, 0.13, 0.94),
      (-0.12, 0.74, 0.17, 0.92),
      (0.03, 0.82, 0.21, 1.00),
      (0.13, 0.76, 0.15, 0.94),
      (-0.04, 0.86, 0.25, 0.90),
    ];

    for (final (xRel, endFrac, delay, sc) in drops) {
      final localT = ((progress - delay) / 0.52).clamp(0.0, 1.0);
      if (localT <= 0.0 || localT >= 1.0) continue;

      final alpha = localT < 0.18
          ? localT / 0.18
          : (localT > 0.78 ? (1.0 - localT) / 0.22 : 1.0);

      final x = cx + treeSize * xRel;
      final endY = skyHeadroom + treeSize * endFrac;
      final y =
          dropStartY + (endY - dropStartY) * Curves.easeInQuad.transform(localT);

      _drawRaindrop(
        canvas,
        pos: Offset(x, y),
        scale: sc,
        color: waterBright,
        alpha: alpha * 0.90,
      );
    }

    for (int i = 0; i < 2; i++) {
      final rippleT = ((progress - (0.35 + i * 0.15)) / 0.50).clamp(0.0, 1.0);
      if (rippleT <= 0.0 || rippleT >= 1.0) continue;

      final eased = Curves.easeOutCubic.transform(rippleT);
      final alpha = (1.0 - rippleT) * 0.62;
      final rx = treeSize * (0.11 + eased * 0.25);
      final ry = treeSize * (0.018 + eased * 0.032);
      final rect = Rect.fromCenter(
        center: Offset(cx, groundY),
        width: rx * 2,
        height: ry * 2,
      );

      canvas.drawOval(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.1 * (1.0 - rippleT * 0.45)
          ..color = waterBright.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaterShowerPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.showOverheadCloud != showOverheadCloud ||
        oldDelegate.treeSize != treeSize ||
        oldDelegate.skyHeadroom != skyHeadroom ||
        oldDelegate.isDark != isDark;
  }
}

enum _TreeTimeOfDay { morning, day, evening }

/// Subtle time-of-day drifting fireflies (evening/night) or warm morning sunlight motes.
class _AtmosphereOverlayPainter extends CustomPainter {
  final double progress;
  final _TreeTimeOfDay timeOfDay;
  final GratitudeTreeStage stage;
  final double intensity;
  final bool isDark;

  const _AtmosphereOverlayPainter({
    required this.progress,
    required this.timeOfDay,
    required this.stage,
    required this.intensity,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bool isSmall = stage == GratitudeTreeStage.sapling;
    final bool isYoung = stage == GratitudeTreeStage.youngTree;
    final double yShift = isSmall ? 0.24 : (isYoung ? 0.12 : 0.0);
    final double xSpread = isSmall ? 0.62 : (isYoung ? 0.80 : 1.0);

    final motes = timeOfDay == _TreeTimeOfDay.evening
        ? const [
            (0.24, 0.36, 0.00, 10.0, 2.3),
            (0.76, 0.34, 0.22, -11.0, 2.6),
            (0.32, 0.54, 0.45, 9.0, 2.0),
            (0.70, 0.50, 0.68, -9.0, 2.2),
            (0.48, 0.22, 0.31, 8.0, 2.4),
            (0.58, 0.62, 0.82, -7.0, 1.9),
          ]
        : timeOfDay == _TreeTimeOfDay.morning
        ? const [
            (0.28, 0.52, 0.05, 8.0, 2.0),
            (0.44, 0.38, 0.30, -7.0, 2.2),
            (0.64, 0.46, 0.58, 9.0, 1.9),
            (0.74, 0.32, 0.78, -6.0, 2.1),
          ]
        : const [
            (0.30, 0.42, 0.12, 7.0, 1.8),
            (0.68, 0.38, 0.54, -7.0, 1.9),
            (0.50, 0.26, 0.80, 6.0, 1.7),
          ];

    final Color moteColor = timeOfDay == _TreeTimeOfDay.evening
        ? const Color(0xFFFDE68A)
        : timeOfDay == _TreeTimeOfDay.morning
        ? const Color(0xFFF6D365)
        : const Color(0xFFBBF7D0);

    final double baseAlpha = timeOfDay == _TreeTimeOfDay.evening
        ? (isDark ? 0.82 : 0.55)
        : (isDark ? 0.52 : 0.36);

    for (final (xf, yf, phase, driftX, radius) in motes) {
      final t = (progress + phase) % 1.0;
      final pulse = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * math.pi * 2));
      final alpha = pulse * baseAlpha * intensity;
      if (alpha <= 0.01) continue;

      final adjustedXf = 0.5 + (xf - 0.5) * xSpread;
      final adjustedYf = (yf + yShift).clamp(0.18, 0.84);
      final x = size.width * adjustedXf + math.sin(t * math.pi * 2) * driftX;
      final y =
          size.height * adjustedYf +
          (timeOfDay == _TreeTimeOfDay.morning
              ? (0.5 - t) * 18.0
              : math.cos(t * math.pi * 2) * 8.0);

      // Soft outer halo
      canvas.drawCircle(
        Offset(x, y),
        radius * 2.5,
        Paint()..color = moteColor.withValues(alpha: alpha * 0.24),
      );
      // Warm core
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()..color = moteColor.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AtmosphereOverlayPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.timeOfDay != timeOfDay ||
        oldDelegate.stage != stage ||
        oldDelegate.intensity != intensity ||
        oldDelegate.isDark != isDark;
  }
}

/// Builds a sculpted, smooth 4-lobe organic cloud silhouette centered at [center].
Path _buildCloudPath(Offset center, double w, double h) {
  final cx = center.dx;
  final cy = center.dy;
  final bottomY = cy + h * 0.36;

  return Path()
    ..moveTo(cx - w * 0.34, bottomY)
    // Left rounded puff
    ..cubicTo(
      cx - w * 0.51,
      bottomY,
      cx - w * 0.51,
      cy - h * 0.08,
      cx - w * 0.33,
      cy - h * 0.09,
    )
    // Left-center upper dome
    ..cubicTo(
      cx - w * 0.34,
      cy - h * 0.36,
      cx - w * 0.14,
      cy - h * 0.46,
      cx - w * 0.03,
      cy - h * 0.30,
    )
    // Center-right main crown dome
    ..cubicTo(
      cx + w * 0.05,
      cy - h * 0.54,
      cx + w * 0.31,
      cy - h * 0.45,
      cx + w * 0.31,
      cy - h * 0.10,
    )
    // Right rounded puff
    ..cubicTo(
      cx + w * 0.50,
      cy - h * 0.10,
      cx + w * 0.51,
      bottomY,
      cx + w * 0.34,
      bottomY,
    )
    // Smooth softly curved rain belly
    ..quadraticBezierTo(cx, bottomY + h * 0.05, cx - w * 0.34, bottomY)
    ..close();
}

/// Paints a volumetric layered raincloud that shifts smoothly from soft silver mist
/// (`rainCharge = 0`) to luminous rain-heavy slate-sky blue (`rainCharge = 1`).
void _drawStylizedCloud(
  Canvas canvas, {
  required Offset center,
  required double width,
  required double height,
  required double rainCharge,
  required double opacity,
  required bool isDark,
}) {
  if (opacity <= 0.01 || width <= 2.0 || height <= 2.0) return;

  final charge = rainCharge.clamp(0.0, 1.0);
  final cloudPath = _buildCloudPath(center, width, height);
  final bounds = Rect.fromCenter(
    center: center,
    width: width * 1.12,
    height: height * 1.16,
  );

  // 1. Diffused atmospheric glow / soft depth halo behind the cloud
  final Color haloColor = isDark
      ? Color.lerp(
          const Color(0xFF94A3B8),
          const Color(0xFF38BDF8),
          charge,
        )!
      : Color.lerp(
          const Color(0xFF94A3B8),
          const Color(0xFF0284C7),
          charge,
        )!;
  canvas.drawPath(
    cloudPath.shift(const Offset(0, 3.0)),
    Paint()
      ..color = haloColor.withValues(alpha: opacity * (isDark ? 0.24 : 0.20))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9.0),
  );

  // 2. Main volumetric top-to-bottom gradient body
  final Color topColor = isDark
      ? Color.lerp(
          const Color(0xFFE2E8F0),
          const Color(0xFFC8E9FA),
          charge,
        )!
      : Color.lerp(
          const Color(0xFFFFFFFF),
          const Color(0xFFE0F2FE),
          charge,
        )!;
  final Color midColor = isDark
      ? Color.lerp(
          const Color(0xFF94A3B8),
          const Color(0xFF4F8DB5),
          charge,
        )!
      : Color.lerp(
          const Color(0xFFE2E8F0),
          const Color(0xFF7DD3FC),
          charge,
        )!;
  final Color bellyColor = isDark
      ? Color.lerp(
          const Color(0xFF5B6B80),
          const Color(0xFF1D4E78),
          charge,
        )!
      : Color.lerp(
          const Color(0xFFCBD5E1),
          const Color(0xFF0369A1),
          charge,
        )!;

  final bodyPaint = Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        topColor.withValues(alpha: opacity * 0.96),
        midColor.withValues(alpha: opacity * 0.94),
        bellyColor.withValues(alpha: opacity * 0.94),
      ],
      stops: const [0.0, 0.56, 1.0],
    ).createShader(bounds);
  canvas.drawPath(cloudPath, bodyPaint);

  // 3. Clipped volumetric inner puff highlight + luminous rain-ready belly shimmer
  canvas.save();
  canvas.clipPath(cloudPath);

  // Soft sunlit upper-dome highlight for 3D puff depth
  canvas.drawOval(
    Rect.fromCenter(
      center: Offset(center.dx + width * 0.08, center.dy - height * 0.24),
      width: width * 0.52,
      height: height * 0.44,
    ),
    Paint()
      ..color = Colors.white.withValues(
        alpha: opacity * (isDark ? 0.22 : 0.45) * (1.0 - charge * 0.35),
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
  );

  // Subtle glowing aqua rain-mist band along the bottom belly when ready to pour
  if (charge > 0.05) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + height * 0.36),
        width: width * 0.78,
        height: height * 0.26,
      ),
      Paint()
        ..color = const Color(0xFF7DD3FC).withValues(
          alpha: opacity * charge * (isDark ? 0.36 : 0.28),
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
    );
  }
  canvas.restore();

  // 4. Delicate luminous top rim contour for crispness on both dark & light themes
  canvas.drawPath(
    cloudPath,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = (isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0284C7))
          .withValues(alpha: opacity * (isDark ? 0.28 : 0.18)),
  );
}

/// Paints a crisp sparkling teardrop with a subtle vertical motion trail.
void _drawRaindrop(
  Canvas canvas, {
  required Offset pos,
  required double scale,
  required Color color,
  required double alpha,
}) {
  if (alpha <= 0.01) return;

  // Delicate falling streak above the teardrop
  canvas.drawLine(
    Offset(pos.dx, pos.dy - 14.0 * scale),
    Offset(pos.dx, pos.dy - 5.0 * scale),
    Paint()
      ..strokeWidth = 1.2 * scale
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.0),
          color.withValues(alpha: alpha * 0.48),
        ],
      ).createShader(
        Rect.fromLTRB(
          pos.dx - 2,
          pos.dy - 14.0 * scale,
          pos.dx + 2,
          pos.dy - 5.0 * scale,
        ),
      ),
  );

  canvas.save();
  canvas.translate(pos.dx, pos.dy);
  canvas.scale(scale);

  final dropPath = Path()
    ..moveTo(0, -7.8)
    ..cubicTo(3.6, -1.8, 4.1, 2.4, 0, 5.1)
    ..cubicTo(-4.1, 2.4, -3.6, -1.8, 0, -7.8)
    ..close();

  canvas.drawPath(dropPath, Paint()..color = color.withValues(alpha: alpha));
  canvas.drawCircle(
    const Offset(-1.0, 0.7),
    1.05,
    Paint()..color = Colors.white.withValues(alpha: alpha * 0.82),
  );
  canvas.restore();
}

/// Real-time Press-and-Hold Cloud-Forming & Rain Ritual painter:
/// - Phase 1 (0% -> 40%): Soft mist wisps drift inward above the crown and coalesce into a raincloud
/// - Phase 2 (34% -> 100%): Rain pours directly from the underside of the cloud with root ripples below
class _LivePourPainter extends CustomPainter {
  final double pourProgress;
  final double loopProgress;
  final double treeSize;
  final double skyHeadroom;
  final bool isDark;

  const _LivePourPainter({
    required this.pourProgress,
    required this.loopProgress,
    required this.treeSize,
    required this.skyHeadroom,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final waterBright = isDark
        ? const Color(0xFF7DD3FC)
        : const Color(0xFF0284C7);

    // Phase 1: Cloud banks sweep in from both edges of the screen right below the AppBar (0.0 -> 0.44)
    final double gatherT = (pourProgress / 0.44).clamp(0.0, 1.0);
    final double gatherEased = Curves.easeOutCubic.transform(gatherT);
    // Phase 2: Rain builds steadily from the underside of the high cloud (0.34 -> 1.0)
    final double rainT = ((pourProgress - 0.34) / 0.66).clamp(0.0, 1.0);

    final double bobY =
        math.sin(loopProgress * math.pi * 2) * (1.6 + rainT * 1.1);
    final double cx = size.width * 0.50;
    final double cloudY = 29.0 + bobY;
    final double baseW = treeSize * 0.48;
    const double baseH = 45.0;
    final double groundY = skyHeadroom + treeSize * 0.905;

    // 1. Edge-to-edge rolling cloud banks sweeping inward from left & right edges below the AppBar
    if (gatherT < 0.98) {
      final double edgeHalfSpan = size.width * 0.50 + baseW * 0.16;
      final double leadingDist = edgeHalfSpan * (1.0 - gatherEased);
      final double trailingDist =
          (edgeHalfSpan + baseW * 0.45) * (1.0 - gatherEased * 0.92);

      final double leadAlpha =
          (gatherT < 0.18
                  ? gatherT / 0.18
                  : (gatherT > 0.72 ? (1.0 - gatherT) / 0.28 : 1.0))
              .clamp(0.0, 1.0) *
          0.90;
      final double trailAlpha =
          (gatherT < 0.22
                  ? gatherT / 0.22
                  : (gatherT > 0.62 ? (1.0 - gatherT) / 0.38 : 1.0))
              .clamp(0.0, 1.0) *
          0.52;

      final double bankScale = 0.72 + 0.14 * gatherEased;
      final double bankCharge = gatherT * 0.45;

      _drawStylizedCloud(
        canvas,
        center: Offset(cx - trailingDist, cloudY + 4.0),
        width: baseW * 0.62,
        height: baseH * 0.60,
        rainCharge: bankCharge * 0.6,
        opacity: trailAlpha,
        isDark: isDark,
      );
      _drawStylizedCloud(
        canvas,
        center: Offset(cx + trailingDist, cloudY + 2.0),
        width: baseW * 0.58,
        height: baseH * 0.58,
        rainCharge: bankCharge * 0.6,
        opacity: trailAlpha,
        isDark: isDark,
      );

      _drawStylizedCloud(
        canvas,
        center: Offset(cx - leadingDist, cloudY + 1.5 * (1.0 - gatherEased)),
        width: baseW * bankScale,
        height: baseH * bankScale,
        rainCharge: bankCharge,
        opacity: leadAlpha,
        isDark: isDark,
      );
      _drawStylizedCloud(
        canvas,
        center: Offset(cx + leadingDist, cloudY - 1.5 * (1.0 - gatherEased)),
        width: baseW * (bankScale * 0.96),
        height: baseH * (bankScale * 0.96),
        rainCharge: bankCharge,
        opacity: leadAlpha,
        isDark: isDark,
      );
    }

    // 2. Raindrops pouring directly from the underside of the high cloud
    if (rainT > 0.01) {
      final double dropStartY = cloudY + baseH * 0.34;

      const streams = [
        (-0.14, 0.58, 0.00, 0.92, 0.00),
        (-0.05, 0.54, 0.28, 1.02, 0.00),
        (0.05, 0.56, 0.56, 0.98, 0.00),
        (0.14, 0.60, 0.80, 0.90, 0.05),
        (-0.10, 0.74, 0.14, 0.88, 0.16),
        (0.00, 0.84, 0.42, 1.06, 0.16),
        (0.10, 0.78, 0.68, 0.92, 0.24),
        (-0.18, 0.68, 0.88, 0.82, 0.36),
        (0.18, 0.70, 0.34, 0.84, 0.36),
        (-0.03, 0.87, 0.60, 0.96, 0.48),
        (0.04, 0.86, 0.08, 0.96, 0.48),
        (-0.07, 0.66, 0.74, 1.00, 0.62),
      ];

      for (final (xRel, endFrac, phase, sc, minRain) in streams) {
        if (rainT < minRain) continue;
        final appear = ((rainT - minRain) / 0.20).clamp(0.0, 1.0);
        final t = (loopProgress + phase) % 1.0;
        final alpha =
            (t < 0.14 ? t / 0.14 : (t > 0.78 ? (1.0 - t) / 0.22 : 1.0)) *
            appear *
            0.92;
        if (alpha <= 0.01) continue;

        final x = cx + treeSize * xRel;
        final endY = skyHeadroom + treeSize * endFrac;
        final y =
            dropStartY + (endY - dropStartY) * Curves.easeInQuad.transform(t);

        _drawRaindrop(
          canvas,
          pos: Offset(x, y),
          scale: sc,
          color: waterBright,
          alpha: alpha,
        );
      }

      // 3. Expanding soak ripples at the earth mound once rain reaches the roots
      if (rainT > 0.12) {
        final double rippleStrength = ((rainT - 0.12) / 0.35).clamp(0.0, 1.0);
        for (int i = 0; i < 2; i++) {
          final rT = (loopProgress + i * 0.5) % 1.0;
          final eased = Curves.easeOutCubic.transform(rT);
          final alpha = (1.0 - rT) * 0.56 * rippleStrength;
          final rx = treeSize * (0.09 + eased * (0.20 + rainT * 0.08));
          final ry = treeSize * (0.014 + eased * 0.028);
          final oval = Rect.fromCenter(
            center: Offset(cx, groundY),
            width: rx * 2,
            height: ry * 2,
          );
          canvas.drawOval(
            oval,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8 * (1.0 - rT * 0.4)
              ..color = waterBright.withValues(alpha: alpha),
          );
        }
      }
    }

    // 4. United central raincloud coalescing high above the crown as the side banks meet
    final double centerFormT = ((gatherT - 0.38) / 0.62).clamp(0.0, 1.0);
    if (centerFormT > 0.01) {
      final double formEased = Curves.easeOutBack
          .transform(centerFormT)
          .clamp(0.0, 1.06);
      final double cloudScale = 0.64 + 0.36 * formEased + rainT * 0.06;
      final double cloudOpacity =
          Curves.easeOut.transform(centerFormT).clamp(0.0, 1.0) * 0.96;
      final double rainCharge = (centerFormT * 0.30 + rainT * 0.70).clamp(
        0.0,
        1.0,
      );

      _drawStylizedCloud(
        canvas,
        center: Offset(cx, cloudY),
        width: baseW * cloudScale,
        height: baseH * cloudScale,
        rainCharge: rainCharge,
        opacity: cloudOpacity,
        isDark: isDark,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LivePourPainter oldDelegate) {
    return oldDelegate.pourProgress != pourProgress ||
        oldDelegate.loopProgress != loopProgress ||
        oldDelegate.treeSize != treeSize ||
        oldDelegate.skyHeadroom != skyHeadroom ||
        oldDelegate.isDark != isDark;
  }
}

/// Finale painter after watering completes:
/// - Raincloud gently parts into two drifting wisps and dissolves
/// - A warm golden sunbreak with translucent fanned sunbeams shines onto the reviving tree
class _CloudClearSunbreakPainter extends CustomPainter {
  final double progress;
  final double treeSize;
  final double skyHeadroom;
  final bool isDark;

  const _CloudClearSunbreakPainter({
    required this.progress,
    required this.treeSize,
    required this.skyHeadroom,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0) return;

    final cx = size.width * 0.50;
    const cy = 29.0;
    final baseW = treeSize * 0.50;
    const baseH = 46.0;

    // 1. Warm golden sunbreak blooming high between the parting clouds (0.12 -> 1.0)
    final double sunT = ((progress - 0.12) / 0.88).clamp(0.0, 1.0);
    if (sunT > 0.0) {
      final double sunAlpha = sunT < 0.26
          ? Curves.easeOut.transform(sunT / 0.26)
          : Curves.easeInOut.transform((1.0 - sunT) / 0.74);

      if (sunAlpha > 0.01) {
        final sunCenter = Offset(cx, cy + 2.0);
        final glowRadius = treeSize * (0.20 + sunT * 0.12);

        canvas.drawCircle(
          sunCenter,
          glowRadius,
          Paint()
            ..shader = RadialGradient(
              colors: [
                const Color(0xFFFEF08A).withValues(
                  alpha: sunAlpha * (isDark ? 0.52 : 0.46),
                ),
                const Color(0xFFF59E0B).withValues(
                  alpha: sunAlpha * (isDark ? 0.22 : 0.18),
                ),
                Colors.transparent,
              ],
              stops: const [0.0, 0.45, 1.0],
            ).createShader(
              Rect.fromCircle(center: sunCenter, radius: glowRadius),
            ),
        );

        const rayAngles = [-0.46, -0.22, 0.0, 0.22, 0.46];
        final rayLength = skyHeadroom + treeSize * (0.48 + sunT * 0.12);
        for (int i = 0; i < rayAngles.length; i++) {
          final angle = rayAngles[i];
          final rayWeight = i == 2 ? 1.0 : (i == 1 || i == 3 ? 0.80 : 0.58);
          canvas.save();
          canvas.translate(sunCenter.dx, sunCenter.dy);
          canvas.rotate(angle);

          final beamPath = Path()
            ..moveTo(-5.0, 0)
            ..lineTo(5.0, 0)
            ..lineTo(24.0, rayLength)
            ..lineTo(-24.0, rayLength)
            ..close();

          canvas.drawPath(
            beamPath,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFFFDE68A).withValues(
                    alpha: sunAlpha * rayWeight * (isDark ? 0.24 : 0.22),
                  ),
                  const Color(0xFFF59E0B).withValues(
                    alpha: sunAlpha * rayWeight * (isDark ? 0.08 : 0.07),
                  ),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.55, 1.0],
              ).createShader(Rect.fromLTRB(-24, 0, 24, rayLength)),
          );
          canvas.restore();
        }
      }
    }

    // 2. Raincloud parting outward toward both screen edges right below the AppBar (0.0 -> 0.72)
    final double partT = (progress / 0.72).clamp(0.0, 1.0);
    if (partT < 1.0) {
      final eased = Curves.easeOutCubic.transform(partT);
      final double fade = (1.0 - Curves.easeIn.transform(partT)).clamp(
        0.0,
        1.0,
      );
      final double splitDx = eased * (size.width * 0.46);
      final double liftDy = eased * 8.0;
      final double cloudScale = 1.0 - eased * 0.20;
      final double remainingCharge = (1.0 - eased * 0.85).clamp(0.0, 1.0);

      _drawStylizedCloud(
        canvas,
        center: Offset(cx - splitDx, cy - liftDy),
        width: baseW * 0.76 * cloudScale,
        height: baseH * 0.78 * cloudScale,
        rainCharge: remainingCharge,
        opacity: fade * 0.88,
        isDark: isDark,
      );
      _drawStylizedCloud(
        canvas,
        center: Offset(cx + splitDx, cy - liftDy - 1.5),
        width: baseW * 0.72 * cloudScale,
        height: baseH * 0.74 * cloudScale,
        rainCharge: remainingCharge,
        opacity: fade * 0.86,
        isDark: isDark,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CloudClearSunbreakPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.treeSize != treeSize ||
        oldDelegate.skyHeadroom != skyHeadroom ||
        oldDelegate.isDark != isDark;
  }
}

class _CanopyParticle {
  final Offset origin;
  final double vx;
  final double vy;
  final double gravity;
  final double swayAmp;
  final double swayFreq;
  final double phase;
  final double baseRotation;
  final double rotSpeed;
  final double size;
  final Color color;
  final bool isLeaf;
  final int birthMs;
  final int lifeMs;

  const _CanopyParticle({
    required this.origin,
    required this.vx,
    required this.vy,
    required this.gravity,
    required this.swayAmp,
    required this.swayFreq,
    required this.phase,
    required this.baseRotation,
    required this.rotSpeed,
    required this.size,
    required this.color,
    required this.isLeaf,
    required this.birthMs,
    required this.lifeMs,
  });
}

/// Paints interactive leaf, blossom petal, and glowing firefly bursts from taps & brushes.
class _CanopyBurstPainter extends CustomPainter {
  final List<_CanopyParticle> particles;
  final int nowMs;

  const _CanopyBurstPainter({required this.particles, required this.nowMs});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final elapsedMs = nowMs - p.birthMs;
      if (elapsedMs < 0 || elapsedMs >= p.lifeMs) continue;

      final t = elapsedMs / p.lifeMs;
      final secs = elapsedMs / 1000.0;
      final alpha = t < 0.14
          ? t / 0.14
          : (t > 0.68 ? (1.0 - t) / 0.32 : 1.0);
      if (alpha <= 0.01) continue;

      // Damped horizontal velocity + gentle sinusoidal flutter
      final drag = 1.0 - (t * 0.42);
      final x =
          p.origin.dx +
          p.vx * secs * drag +
          math.sin(secs * p.swayFreq + p.phase) * p.swayAmp * t;
      final y = p.origin.dy + p.vy * secs + 0.5 * p.gravity * secs * secs;

      if (p.isLeaf) {
        final rot = p.baseRotation + p.rotSpeed * secs;
        final sc = (0.75 + 0.25 * math.sin(t * math.pi)) * (p.size / 6.0);
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(rot);
        canvas.scale(sc);
        final path = Path()
          ..moveTo(0, -6.2)
          ..quadraticBezierTo(4.6, -1.2, 0, 6.2)
          ..quadraticBezierTo(-4.6, -1.2, 0, -6.2)
          ..close();
        canvas.drawPath(
          path,
          Paint()..color = p.color.withValues(alpha: alpha * 0.92),
        );
        canvas.restore();
      } else {
        // Luminous glowing bokeh firefly / sparkle orb
        final twinkle = 0.72 + 0.28 * math.sin(secs * 8.0 + p.phase);
        final a = (alpha * twinkle).clamp(0.0, 1.0);
        canvas.drawCircle(
          Offset(x, y),
          p.size * 2.4,
          Paint()..color = p.color.withValues(alpha: a * 0.26),
        );
        canvas.drawCircle(
          Offset(x, y),
          p.size,
          Paint()..color = p.color.withValues(alpha: a * 0.95),
        );
        canvas.drawCircle(
          Offset(x, y),
          p.size * 0.45,
          Paint()..color = Colors.white.withValues(alpha: a * 0.85),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanopyBurstPainter oldDelegate) => true;
}

/// Delicate floating "+5" gratitude celebration badge gliding upward above the crown on watering.
class _RewardFloatPainter extends CustomPainter {
  final double progress;
  final double skyHeadroom;
  final Color accentColor;
  final bool isDark;

  const _RewardFloatPainter({
    required this.progress,
    required this.skyHeadroom,
    required this.accentColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0) return;

    final alpha = progress < 0.16
        ? progress / 0.16
        : (progress > 0.68 ? (1.0 - progress) / 0.32 : 1.0);
    final easedY = Curves.easeOutCubic.transform(progress);
    final y = (skyHeadroom + 58.0) - easedY * 44.0;
    final x = size.width * 0.50;

    // Soft celebratory aura behind the badge
    canvas.drawCircle(
      Offset(x, y),
      22.0 + easedY * 8.0,
      Paint()..color = accentColor.withValues(alpha: alpha * (isDark ? 0.18 : 0.13)),
    );

    final textPainter = TextPainter(
      text: TextSpan(
        text: '+5',
        style: TextStyle(
          color: accentColor.withValues(alpha: alpha),
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          shadows: [
            Shadow(
              color: (isDark ? Colors.black : Colors.white).withValues(
                alpha: alpha * 0.55,
              ),
              blurRadius: 8,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    textPainter.paint(
      canvas,
      Offset(x - textPainter.width / 2, y - textPainter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _RewardFloatPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.skyHeadroom != skyHeadroom ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDark != isDark;
  }
}
