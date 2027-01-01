import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/awareness_providers.dart';
import '../../data/awareness_strings.dart';

class CprMetronomeScreen extends ConsumerStatefulWidget {
  const CprMetronomeScreen({super.key});

  @override
  ConsumerState<CprMetronomeScreen> createState() => _CprMetronomeScreenState();
}

class _CprMetronomeScreenState extends ConsumerState<CprMetronomeScreen>
    with TickerProviderStateMixin {
  static const int _bpm = 110;
  static const int _beatIntervalMs = 545; // 60000 / 110 ≈ 545ms
  static const int _breathPauseSeconds = 5;
  static const MethodChannel _screenChannel = MethodChannel(
    'com.genesisapps.healingmilestones/screen',
  );

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _tickPlayerA = AudioPlayer();
  final AudioPlayer _tickPlayerB = AudioPlayer();
  final AudioPlayer _accentPlayer = AudioPlayer();
  bool _usePlayerA = true;
  bool _audioReady = false;

  Timer? _compressionTimer;
  Timer? _breathTimer;
  Timer? _elapsedTimer;
  Timer? _swapBannerTimer;

  late final AnimationController _pulseController;
  late final AnimationController _breathAnimController;

  bool _isRunning = false;
  bool _isBreathPhase = false;
  bool _showSwapAlert = false;
  int _breathSecondsLeft = _breathPauseSeconds;
  int _elapsedSeconds = 0;

  bool _beatSoundEnabled = true;
  bool _voiceEnabled = true;
  bool _hapticsEnabled = true;
  bool _handsOnlyMode = true;

  int _compressionCount = 0;
  int _cycleCount = 1;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _breathAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _initAudioAndTts();
  }

  Future<void> _setKeepScreenOn(bool enabled) async {
    try {
      await _screenChannel.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } catch (_) {
      // Safe no-op in widget tests or platforms without the channel
    }
  }

  Future<void> _initAudioAndTts() async {
    final lang = ref.read(awarenessProvider).language;
    final targetLocale = lang.ttsLocale;
    try {
      final available = await _tts.isLanguageAvailable(targetLocale);
      await _tts.setLanguage(available == true ? targetLocale : 'en-US');
    } catch (_) {
      try {
        await _tts.setLanguage('en-US');
      } catch (_) {}
    }
    try {
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.0);
    } catch (_) {}

    try {
      final dir = await getTemporaryDirectory();
      final tickFile = File('${dir.path}/cpr_metronome_tick_v2.wav');
      final accentFile = File('${dir.path}/cpr_metronome_accent_v2.wav');
      if (!await tickFile.exists()) {
        await tickFile.writeAsBytes(
          _buildMetronomeClickWav(frequencyHz: 880.0, durationMs: 38),
        );
      }
      if (!await accentFile.exists()) {
        await accentFile.writeAsBytes(
          _buildMetronomeClickWav(
            frequencyHz: 1320.0,
            durationMs: 48,
            harmonic: true,
          ),
        );
      }
      await _tickPlayerA.setFilePath(tickFile.path);
      await _tickPlayerB.setFilePath(tickFile.path);
      await _accentPlayer.setFilePath(accentFile.path);
      await _tickPlayerA.setVolume(1.0);
      await _tickPlayerB.setVolume(1.0);
      await _accentPlayer.setVolume(1.0);
      if (mounted) {
        setState(() => _audioReady = true);
      }
    } catch (_) {
      // Fallback gracefully if audio setup fails in test/unsupported env
    }
  }

  /// Generates a crisp 16-bit PCM WAV percussive click for offline metronome ticks.
  Uint8List _buildMetronomeClickWav({
    required double frequencyHz,
    required int durationMs,
    bool harmonic = false,
  }) {
    const sampleRate = 22050;
    final numSamples = (sampleRate * durationMs) ~/ 1000;
    final dataSize = numSamples * 2;
    final buffer = ByteData(44 + dataSize);

    buffer.setUint32(0, 0x52494646, Endian.big); // "RIFF"
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    buffer.setUint32(8, 0x57415645, Endian.big); // "WAVE"
    buffer.setUint32(12, 0x666D7420, Endian.big); // "fmt "
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little);
    buffer.setUint16(22, 1, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    buffer.setUint32(36, 0x64617461, Endian.big); // "data"
    buffer.setUint32(40, dataSize, Endian.little);

    for (int i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      final envelope = math.exp(-t * (harmonic ? 72.0 : 95.0));
      var wave = math.sin(2 * math.pi * frequencyHz * t);
      if (harmonic) {
        wave = 0.72 * wave + 0.28 * math.sin(2 * math.pi * frequencyHz * 1.5 * t);
      }
      final sample = (wave * envelope * 28000).round().clamp(-32768, 32767);
      buffer.setInt16(44 + i * 2, sample, Endian.little);
    }

    return buffer.buffer.asUint8List();
  }

  void _playBeatSound({required bool isAccent}) {
    if (!_beatSoundEnabled || !_audioReady) return;
    if (isAccent) {
      _accentPlayer.seek(Duration.zero).then((_) => _accentPlayer.play());
      return;
    }
    final player = _usePlayerA ? _tickPlayerA : _tickPlayerB;
    _usePlayerA = !_usePlayerA;
    player.seek(Duration.zero).then((_) => player.play());
  }

  @override
  void dispose() {
    _setKeepScreenOn(false);
    _compressionTimer?.cancel();
    _breathTimer?.cancel();
    _elapsedTimer?.cancel();
    _swapBannerTimer?.cancel();
    _tts.stop();
    _tickPlayerA.dispose();
    _tickPlayerB.dispose();
    _accentPlayer.dispose();
    _pulseController.dispose();
    _breathAnimController.dispose();
    super.dispose();
  }

  void _toggleMetronome() {
    if (_isRunning) {
      _stopMetronome();
    } else {
      _startMetronome();
    }
  }

  void _startMetronome() {
    _setKeepScreenOn(true);
    setState(() {
      _isRunning = true;
      _isBreathPhase = false;
    });
    _breathAnimController.stop();

    final isHi = ref.read(awarenessProvider).language == AwarenessLanguage.hi;
    if (_voiceEnabled && _elapsedSeconds == 0) {
      _tts.speak(
        isHi
            ? (_handsOnlyMode
                ? 'केवल हाथ से सी पी आर। लगातार जोर से और तेज दबाएं।'
                : '30 और 2 सी पी आर। 30 बार दबाएं, फिर 2 बचाव श्वास दें।')
            : (_handsOnlyMode
                ? 'Hands-only C P R. Push hard and fast continuously.'
                : '30 to 2 C P R. Give 30 compressions, then 2 rescue breaths.'),
      );
    }
    _startElapsedTimer();
    _startCompressionLoop();
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_isRunning) return;
      setState(() => _elapsedSeconds++);
      // AHA 2-minute rescuer swap reminder (visual banner + voice)
      if (_elapsedSeconds > 0 && _elapsedSeconds % 120 == 0) {
        _triggerRescuerSwapReminder();
      }
    });
  }

  void _triggerRescuerSwapReminder() {
    if (!mounted) return;
    setState(() => _showSwapAlert = true);
    _swapBannerTimer?.cancel();
    _swapBannerTimer = Timer(const Duration(seconds: 7), () {
      if (mounted) setState(() => _showSwapAlert = false);
    });
    if (_hapticsEnabled) {
      HapticFeedback.vibrate();
    }
    if (_voiceEnabled) {
      final isHi = ref.read(awarenessProvider).language == AwarenessLanguage.hi;
      _tts.speak(
        isHi
            ? 'दो मिनट हो गए। यदि कोई साथ है तो मदद करने वाले बदलें।'
            : 'Two minutes elapsed. Switch rescuers if someone is with you.',
      );
    }
  }

  void _startCompressionLoop() {
    _compressionTimer?.cancel();
    _onBeat();
    _compressionTimer = Timer.periodic(
      const Duration(milliseconds: _beatIntervalMs),
      (_) => _onBeat(),
    );
  }

  void _stopMetronome() {
    _setKeepScreenOn(false);
    _compressionTimer?.cancel();
    _breathTimer?.cancel();
    _elapsedTimer?.cancel();
    _breathAnimController.stop();
    _tts.stop();
    setState(() {
      _isRunning = false;
      _isBreathPhase = false;
    });
  }

  void _resetCounter() {
    _stopMetronome();
    _swapBannerTimer?.cancel();
    setState(() {
      _compressionCount = 0;
      _cycleCount = 1;
      _elapsedSeconds = 0;
      _breathSecondsLeft = _breathPauseSeconds;
      _showSwapAlert = false;
    });
  }

  void _switchMode(bool handsOnly) {
    if (_handsOnlyMode == handsOnly) return;
    HapticFeedback.selectionClick();
    // Preserve elapsed CPR time & cycles so paramedics keep accurate duration!
    setState(() {
      _handsOnlyMode = handsOnly;
    });
    if (_isRunning && handsOnly && _isBreathPhase) {
      _breathTimer?.cancel();
      _breathAnimController.stop();
      setState(() {
        _isBreathPhase = false;
        _compressionCount = 0;
      });
      _startCompressionLoop();
    }
  }

  void _onBeat() {
    if (!mounted || _isBreathPhase) return;
    final nextCount = _compressionCount >= 30 ? 1 : _compressionCount + 1;
    final nextCycle = _compressionCount >= 30 ? _cycleCount + 1 : _cycleCount;

    // Accent on beat 1 (cycle start) and beats 26..30 (countdown before breaths/30)
    final isAccent = nextCount == 1 || (!_handsOnlyMode && nextCount >= 26) || nextCount == 30;

    _pulseController.forward(from: 0.0);
    _playBeatSound(isAccent: isAccent);
    if (_hapticsEnabled) {
      HapticFeedback.heavyImpact();
    }

    setState(() {
      _compressionCount = nextCount;
      _cycleCount = nextCycle;
    });

    if (_compressionCount == 30) {
      final isHi = ref.read(awarenessProvider).language == AwarenessLanguage.hi;
      if (_handsOnlyMode) {
        if (_voiceEnabled) {
          _tts.speak(
            isHi ? '30 दबाव। दबाते रहें।' : '30 compressions. Keep pushing.',
          );
        }
      } else {
        _enterBreathPhase();
      }
    }
  }

  void _enterBreathPhase() {
    _compressionTimer?.cancel();
    _breathAnimController.repeat(reverse: true);
    setState(() {
      _isBreathPhase = true;
      _breathSecondsLeft = _breathPauseSeconds;
    });

    final isHi = ref.read(awarenessProvider).language == AwarenessLanguage.hi;
    if (_voiceEnabled) {
      _tts.speak(
        isHi
            ? 'दबाना रोकें। 2 बचाव श्वास दें।'
            : 'Stop compressions. Give 2 rescue breaths.',
      );
    }

    _breathTimer?.cancel();
    _breathTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_isRunning) {
        timer.cancel();
        return;
      }
      if (_breathSecondsLeft > 1) {
        setState(() => _breathSecondsLeft--);
      } else {
        timer.cancel();
        _breathAnimController.stop();
        setState(() {
          _isBreathPhase = false;
          _compressionCount = 0;
          _cycleCount++;
        });
        if (_voiceEnabled) {
          _tts.speak(
            isHi ? 'फिर से दबाना शुरू करें।' : 'Resume compressions.',
          );
        }
        _startCompressionLoop();
      }
    });
  }

  String _formatElapsed(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );
    final sosRed = isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
    const breathBlue = Color(0xFF38BDF8);

    final awarenessState = ref.watch(awarenessProvider);
    final s = AwarenessStrings(awarenessState.language);
    final isHi = awarenessState.language == AwarenessLanguage.hi;
    final emergencyNumber = awarenessState.emergencyNumber;

    final double progress = !_isRunning
        ? 0.0
        : _isBreathPhase
            ? _breathSecondsLeft / _breathPauseSeconds
            : _compressionCount / 30.0;

    final int breathNumber = _breathSecondsLeft >= 3 ? 1 : 2;
    final bool hasProgress = _compressionCount > 0 || _elapsedSeconds > 0;
    final Color activeRingColor = _isBreathPhase ? breathBlue : primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.cprCoach),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor:
                    sosRed.withValues(alpha: isDark ? 0.12 : 0.08),
                foregroundColor: sosRed,
                side: BorderSide(
                  color: sosRed.withValues(alpha: 0.55),
                  width: 1.2,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                showEmergencySosSheet(context, ref);
              },
              icon: const Icon(Icons.call_rounded, size: 16),
              label: Text(
                'SOS $emergencyNumber',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: Column(
            children: [
              // 1. Sleek Editorial Mode Toggle (non-destructive while running)
              _EditorialModeToggle(
                handsOnly: _handsOnlyMode,
                handsOnlyLabel: s.handsOnly,
                breathsLabel: s.breaths302,
                hairline: hairline,
                onChanged: _switchMode,
              ),
              const SizedBox(height: 10),

              // 2. Mode Description + Live Elapsed Timer Pill
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      _handsOnlyMode ? s.continuousDesc : s.breaths302Desc,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: _isRunning
                          ? primary.withValues(alpha: isDark ? 0.14 : 0.10)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: _isRunning
                            ? primary.withValues(alpha: 0.45)
                            : hairline,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 13,
                          color: _isRunning
                              ? primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatElapsed(_elapsedSeconds),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _isRunning
                                ? primary
                                : theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // 3. Visual AHA 2-Minute Rescuer Swap Banner
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                child: _showSwapAlert
                    ? Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(
                              alpha: isDark ? 0.16 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.swap_horiz_rounded,
                                color: primary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  isHi
                                      ? '${_formatElapsed(_elapsedSeconds)} पूरे — यदि कोई साथ है तो मददगार बदलें'
                                      : '${_formatElapsed(_elapsedSeconds)} elapsed — Switch rescuers if someone is with you',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _showSwapAlert = false),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              // 4. Peripheral-Vision Metronome Dial + Beat Ripple + Breath Phase
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: GestureDetector(
                            onTap: _toggleMetronome,
                            child: AnimatedBuilder(
                          animation: Listenable.merge([
                            _pulseController,
                            _breathAnimController,
                          ]),
                          builder: (context, _) {
                            final beatT = _pulseController.value;
                            final isBeating = _isRunning && !_isBreathPhase;
                            // Snappy compression bounce (1.0 -> 1.075 -> 1.0)
                            final beatPunch = isBeating
                                ? math.pow(1.0 - beatT, 2.2).toDouble()
                                : 0.0;
                            final breathWave = _isBreathPhase
                                ? Curves.easeInOutSine
                                    .transform(_breathAnimController.value)
                                : 0.0;
                            final innerScale = _isBreathPhase
                                ? 0.96 + 0.07 * breathWave
                                : 1.0 + 0.065 * beatPunch;

                            return SizedBox(
                              width: 268,
                              height: 268,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  // Expanding peripheral-vision beat ripple
                                  if (isBeating && beatT < 0.98)
                                    Container(
                                      width: 212 + 54 * Curves.easeOut.transform(beatT),
                                      height: 212 + 54 * Curves.easeOut.transform(beatT),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: primary.withValues(
                                            alpha: (1.0 - beatT) * 0.55,
                                          ),
                                          width: 3.0 * (1.0 - beatT) + 0.6,
                                        ),
                                      ),
                                    ),

                                  // Smooth calm breath aura during 2 BREATHS
                                  if (_isBreathPhase)
                                    Container(
                                      width: 222 + 34 * breathWave,
                                      height: 222 + 34 * breathWave,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: breathBlue.withValues(
                                          alpha: 0.06 + 0.08 * breathWave,
                                        ),
                                      ),
                                    ),

                                  // Precision 30-beat dial ring
                                  CustomPaint(
                                    size: const Size(242, 242),
                                    painter: _CprDialPainter(
                                      progress: progress,
                                      activeColor: activeRingColor,
                                      trackColor: hairline,
                                      tickColor: theme.colorScheme.onSurface
                                          .withValues(alpha: isDark ? 0.16 : 0.12),
                                      isBreathPhase: _isBreathPhase,
                                    ),
                                  ),

                                  // Core interactive medallion circle
                                  Transform.scale(
                                    scale: innerScale,
                                    child: Container(
                                      width: 204,
                                      height: 204,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _isRunning
                                            ? activeRingColor.withValues(
                                                alpha: _isBreathPhase
                                                    ? (isDark ? 0.14 : 0.10)
                                                    : (isDark ? 0.12 : 0.09) +
                                                        0.08 * beatPunch,
                                              )
                                            : theme.colorScheme.surface,
                                        border: Border.all(
                                          color: _isRunning
                                              ? activeRingColor.withValues(
                                                  alpha: 0.52,
                                                )
                                              : hairline,
                                          width: _isRunning ? 1.6 : 1.1,
                                        ),
                                        boxShadow: _isRunning
                                            ? [
                                                BoxShadow(
                                                  color: activeRingColor
                                                      .withValues(
                                                    alpha: 0.18 +
                                                        0.16 * beatPunch,
                                                  ),
                                                  blurRadius: 26,
                                                  spreadRadius: 1,
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            !_isRunning
                                                ? s.tapToStart
                                                : _isBreathPhase
                                                    ? (isHi
                                                        ? 'श्वास $breathNumber / 2'
                                                        : 'BREATH $breathNumber OF 2')
                                                    : s.push,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: _isRunning
                                                  ? activeRingColor
                                                  : primary,
                                              letterSpacing: 1.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            !_isRunning
                                                ? '$_bpm'
                                                : _isBreathPhase
                                                    ? '${_breathSecondsLeft}s'
                                                    : '$_compressionCount',
                                            style: theme
                                                .textTheme.headlineLarge
                                                ?.copyWith(
                                              fontSize: _isRunning ? 62 : 52,
                                              fontWeight: FontWeight.w800,
                                              height: 1.05,
                                              color: _isRunning
                                                  ? activeRingColor
                                                  : theme.colorScheme.onSurface,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            !_isRunning
                                                ? (_handsOnlyMode
                                                    ? (isHi
                                                        ? 'BPM · लगातार'
                                                        : 'BPM · Continuous')
                                                    : (isHi
                                                        ? 'BPM · 30:2 चक्र'
                                                        : 'BPM · 30:2 Cycle'))
                                                : _isBreathPhase
                                                    ? s.giveTwoBreaths
                                                    : (isHi
                                                        ? '30 में से · चक्र $_cycleCount'
                                                        : 'of 30 · Cycle $_cycleCount'),
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Quick First-Timer Hand Placement Cue
                      Text(
                        isHi
                            ? 'हथेली का निचला हिस्सा · सीने के बीच · पूरा ऊपर आने दें'
                            : 'Heel of hand · Center of chest · Full chest recoil',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.8),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 5. Localized Quick Technique Strip
              Row(
                children: [
                  _MetricChip(
                    label: isHi ? 'गति' : 'RATE',
                    value: isHi ? '100–120/मि' : '100–120/m',
                    hairline: hairline,
                  ),
                  const SizedBox(width: 8),
                  _MetricChip(
                    label: isHi ? 'गहराई' : 'DEPTH',
                    value: isHi ? '5–6 सेमी' : '5–6 cm',
                    hairline: hairline,
                  ),
                  const SizedBox(width: 8),
                  _MetricChip(
                    label: _handsOnlyMode
                        ? (isHi ? 'श्वास' : 'BREATHS')
                        : (isHi ? 'चक्र' : 'CYCLE'),
                    value: _handsOnlyMode
                        ? (isHi ? 'नहीं' : 'None')
                        : '30 : 2',
                    hairline: hairline,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 6. Audio / Voice / Haptics Toggles
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _ThemeToggleChip(
                    label: s.beatSound,
                    icon: _beatSoundEnabled
                        ? Icons.music_note_rounded
                        : Icons.music_off_rounded,
                    selected: _beatSoundEnabled,
                    hairline: hairline,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _beatSoundEnabled = !_beatSoundEnabled);
                    },
                  ),
                  const SizedBox(width: 8),
                  _ThemeToggleChip(
                    label: s.voice,
                    icon: _voiceEnabled ? Icons.volume_up : Icons.volume_off,
                    selected: _voiceEnabled,
                    hairline: hairline,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _voiceEnabled = !_voiceEnabled);
                      if (!_voiceEnabled) _tts.stop();
                    },
                  ),
                  const SizedBox(width: 8),
                  _ThemeToggleChip(
                    label: s.haptics,
                    icon: Icons.vibration,
                    selected: _hapticsEnabled,
                    hairline: hairline,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _hapticsEnabled = !_hapticsEnabled);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 7. Primary Gold-Gradient Start / Editorial Pause + Reset
              Row(
                children: [
                  if (hasProgress) ...[
                    SizedBox(
                      height: 52,
                      width: 54,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: theme.colorScheme.surface,
                          side: BorderSide(color: hairline),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          _resetCounter();
                        },
                        child: const Icon(Icons.refresh_rounded, size: 22),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: _isRunning
                        ? SizedBox(
                            height: 52,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                backgroundColor: theme.colorScheme.surface,
                                foregroundColor: theme.colorScheme.onSurface,
                                side: BorderSide(
                                  color: primary.withValues(alpha: 0.45),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: _toggleMetronome,
                              icon: const Icon(Icons.pause_rounded, size: 22),
                              label: Text(
                                s.pauseCpr,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          )
                        : Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            child: Ink(
                              height: 52,
                              decoration: BoxDecoration(
                                gradient: AppTheme.primaryGradient(context),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: _toggleMetronome,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      size: 23,
                                      color: theme.colorScheme.onPrimary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      s.startBeat,
                                      style: TextStyle(
                                        color: theme.colorScheme.onPrimary,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 8. Localized Dynamic Disclaimer
              Text(
                isHi
                    ? 'केवल सामान्य आपातकालीन जागरूकता के लिए — आपातकाल में तुरंत $emergencyNumber पर कॉल करें।'
                    : 'For general emergency awareness only — always call emergency services ($emergencyNumber) immediately.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorialModeToggle extends StatelessWidget {
  final bool handsOnly;
  final String handsOnlyLabel;
  final String breathsLabel;
  final Color hairline;
  final ValueChanged<bool> onChanged;

  const _EditorialModeToggle({
    required this.handsOnly,
    required this.handsOnlyLabel,
    required this.breathsLabel,
    required this.hairline,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    Widget buildTab({
      required bool value,
      required IconData icon,
      required String label,
    }) {
      final selected = handsOnly == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: selected
                  ? primary.withValues(alpha: isDark ? 0.18 : 0.13)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: selected
                    ? primary.withValues(alpha: 0.45)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected
                          ? primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: hairline),
      ),
      child: Row(
        children: [
          buildTab(
            value: true,
            icon: Icons.front_hand_outlined,
            label: handsOnlyLabel,
          ),
          const SizedBox(width: 4),
          buildTab(
            value: false,
            icon: Icons.air_rounded,
            label: breathsLabel,
          ),
        ],
      ),
    );
  }
}

class _CprDialPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;
  final Color tickColor;
  final bool isBreathPhase;

  _CprDialPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.tickColor,
    required this.isBreathPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;

    // 30 subtle dial ticks around perimeter (every 5th tick slightly longer)
    if (!isBreathPhase) {
      for (int i = 0; i < 30; i++) {
        final angle = -math.pi / 2 + (i / 30) * 2 * math.pi;
        final isMajor = i % 5 == 0;
        final innerR = radius - (isMajor ? 6.5 : 4.0);
        final outerR = radius + 0.5;
        final tickPaint = Paint()
          ..color = tickColor
          ..strokeWidth = isMajor ? 1.8 : 1.0
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(
            center.dx + math.cos(angle) * innerR,
            center.dy + math.sin(angle) * innerR,
          ),
          Offset(
            center.dx + math.cos(angle) * outerR,
            center.dy + math.sin(angle) * outerR,
          ),
          tickPaint,
        );
      }
    }

    // Track circle
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5;
    canvas.drawCircle(center, radius, trackPaint);

    // Active progress arc with rounded cap
    final clamped = progress.clamp(0.0, 1.0);
    if (clamped > 0) {
      final arcPaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * clamped,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CprDialPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.isBreathPhase != isBreathPhase;
}

class _ThemeToggleChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color hairline;
  final VoidCallback onTap;

  const _ThemeToggleChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.hairline,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? primary.withValues(alpha: isDark ? 0.16 : 0.11)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: selected ? primary.withValues(alpha: 0.48) : hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected
                    ? primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: 12,
                  color: selected
                      ? primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  final String label;
  final String value;
  final Color hairline;

  const _MetricChip({
    required this.label,
    required this.value,
    required this.hairline,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: hairline),
        ),
        child: Column(
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                letterSpacing: 1.0,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
