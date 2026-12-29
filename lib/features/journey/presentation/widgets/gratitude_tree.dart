import 'dart:math' as math;
import 'package:flutter/material.dart';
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
        return 'Tap revive to water it back into bloom.';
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

  const GratitudeTree({
    super.key,
    required this.gratitudeScore,
    this.hydration = TreeHydration.fresh,
    this.replayTrigger = 0,
    this.waterTrigger = 0,
    this.size = 268.0,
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

  bool _isLoaded = false;
  int _transitionToken = 0;
  int _waterSequenceToken = 0;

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
  }

  @override
  void didUpdateWidget(covariant GratitudeTree oldWidget) {
    super.didUpdateWidget(oldWidget);

    final bool wateredNow = oldWidget.waterTrigger != widget.waterTrigger;
    final bool hydrationChanged = oldWidget.hydration != widget.hydration;
    final oldStage = GratitudeTreeStage.fromScore(oldWidget.gratitudeScore);
    final newStage = GratitudeTreeStage.fromScore(widget.gratitudeScore);
    final bool stageChanged = oldStage != newStage;

    if (wateredNow) {
      // 2-BEAT SEQUENCE:
      // Beat 1: Water droplets fall over bare branches & soak into soil FIRST (tree waits!).
      // Beat 2: After water finishes soaking in, green foliage visibly regrows wave-by-wave
      //         over the branches, then golden blossoms bloom open & any stage growth runs!
      _runWaterThenReviveSequence(
        targetHydration: widget.hydration,
        targetStage: newStage,
        stageChanged: stageChanged,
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
  }) async {
    final seqToken = ++_waterSequenceToken;

    // Beat 1: Water showers onto the dry branches and ripples into the roots
    _waterController.forward(from: 0.0);

    await Future<void>.delayed(_waterSoakDelay);
    if (!mounted || seqToken != _waterSequenceToken) return;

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
    _lottieController.dispose();
    _breezeController.dispose();
    _drynessController.dispose();
    _waterController.dispose();
    _perkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final stage = GratitudeTreeStage.fromScore(widget.gratitudeScore);
    final bool isFullBloom = stage == GratitudeTreeStage.fullBloom;

    final Color ambientGlow = widget.hydration == TreeHydration.dry
        ? const Color(0xFFD48B54)
        : widget.hydration == TreeHydration.thirsty
        ? const Color(0xFFCBB26A)
        : (stage == GratitudeTreeStage.blossoming || isFullBloom)
        ? theme.colorScheme.primary
        : const Color(0xFF4ADE80);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft atmospheric radial glow grounding the tree stage
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(0, 0.08),
                    radius: 0.54,
                    colors: [
                      ambientGlow.withValues(alpha: isDark ? 0.12 : 0.09),
                      ambientGlow.withValues(alpha: isDark ? 0.03 : 0.02),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
          ),
          AnimatedBuilder(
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
            animation: Listenable.merge([
              _breezeController,
              _waterController,
              _perkController,
            ]),
            builder: (context, child) {
              final waterProgress = _waterController.value;
              final perkProgress = _perkController.value;

              final double droopAngle = dryness * 0.018;
              final double breezeAmp = isFullBloom
                  ? (dryness > 0.7 ? 0.004 : 0.0)
                  : (0.013 * (1.0 - dryness * 0.65));
              final double breezeAngle =
                  math.sin(_breezeController.value * math.pi * 2) * breezeAmp;

              final double perkBounce = perkProgress > 0 && perkProgress < 1
                  ? math.sin(perkProgress * math.pi) * 0.036
                  : 0.0;
              final double scale = (1.0 - dryness * 0.02) + perkBounce;

              return Stack(
                alignment: Alignment.center,
                children: [
                  Transform.scale(
                    scale: scale,
                    alignment: const Alignment(0, 0.84),
                    child: Transform.rotate(
                      angle: droopAngle + breezeAngle,
                      alignment: const Alignment(0, 0.84),
                      child: child,
                    ),
                  ),

                  // Fallen dry leaves resting on the dry soil + last leaves fluttering down
                  if (dryness > 0.50 && stage != GratitudeTreeStage.seed)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _DryLeavesPainter(
                            progress: _breezeController.value,
                            intensity: ((dryness - 0.50) / 0.50).clamp(
                              0.0,
                              1.0,
                            ),
                            stage: stage,
                          ),
                        ),
                      ),
                    ),

                  // Beat 1: Sparkling water droplet shower & root soak ripples
                  if (_waterController.isAnimating)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _WaterShowerPainter(progress: waterProgress),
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
        ],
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

/// Beat 1 painter: sparkling water droplets falling onto the tree & soaking ripples at the roots.
class _WaterShowerPainter extends CustomPainter {
  final double progress;

  const _WaterShowerPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    const drops = [
      (0.30, 0.06, 0.56, 0.00, 1.0),
      (0.41, 0.03, 0.48, 0.05, 1.1),
      (0.50, 0.05, 0.54, 0.10, 1.05),
      (0.60, 0.04, 0.50, 0.04, 1.12),
      (0.70, 0.08, 0.58, 0.13, 0.95),
      (0.35, 0.12, 0.74, 0.17, 0.92),
      (0.53, 0.10, 0.80, 0.21, 1.0),
      (0.65, 0.12, 0.76, 0.15, 0.94),
      (0.46, 0.16, 0.86, 0.25, 0.88),
    ];

    for (final (xf, startYf, endYf, delay, sc) in drops) {
      final localT = ((progress - delay) / 0.52).clamp(0.0, 1.0);
      if (localT <= 0.0 || localT >= 1.0) continue;

      final alpha = localT < 0.18
          ? localT / 0.18
          : (localT > 0.78 ? (1.0 - localT) / 0.22 : 1.0);

      final x = size.width * xf;
      final y = size.height *
          (startYf + (endYf - startYf) * Curves.easeInQuad.transform(localT));

      canvas.save();
      canvas.translate(x, y);
      canvas.scale(sc);

      final dropPath = Path()
        ..moveTo(0, -8.5)
        ..cubicTo(4.2, -2.0, 4.8, 2.6, 0, 5.5)
        ..cubicTo(-4.8, 2.6, -4.2, -2.0, 0, -8.5)
        ..close();

      canvas.drawPath(
        dropPath,
        Paint()..color = const Color(0xFF7DD3FC).withValues(alpha: alpha * 0.90),
      );
      canvas.drawCircle(
        const Offset(-1.2, 0.8),
        1.2,
        Paint()..color = Colors.white.withValues(alpha: alpha * 0.78),
      );
      canvas.restore();
    }

    for (int i = 0; i < 2; i++) {
      final rippleT = ((progress - (0.35 + i * 0.15)) / 0.50).clamp(0.0, 1.0);
      if (rippleT <= 0.0 || rippleT >= 1.0) continue;

      final eased = Curves.easeOutCubic.transform(rippleT);
      final alpha = (1.0 - rippleT) * 0.62;
      final rx = size.width * (0.11 + eased * 0.25);
      final ry = size.height * (0.018 + eased * 0.032);
      final rect = Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.91),
        width: rx * 2,
        height: ry * 2,
      );

      canvas.drawOval(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.1 * (1.0 - rippleT * 0.45)
          ..color = const Color(0xFF7DD3FC).withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaterShowerPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
