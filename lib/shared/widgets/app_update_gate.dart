import 'dart:ui';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/services/app_update_service.dart';
import '../../core/theme/theme_provider.dart';

class AppUpdateGate extends ConsumerStatefulWidget {
  final Widget child;

  const AppUpdateGate({super.key, required this.child});

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate>
    with WidgetsBindingObserver {
  AppUpdateInfo _updateInfo = AppUpdateInfo.none;
  bool _softDismissedInSession = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluateUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshAndEvaluate();
    }
  }

  Future<void> _refreshAndEvaluate() async {
    try {
      await FirebaseRemoteConfig.instance.fetchAndActivate();
    } catch (_) {}
    await _evaluateUpdate();
  }

  Future<void> _evaluateUpdate() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final info = await AppUpdateService.checkForUpdate(prefs);
    if (!mounted) return;
    setState(() {
      _updateInfo = info;
      if (info.type == AppUpdateType.hard) {
        _softDismissedInSession = false;
      }
    });
  }

  Future<void> _handleLater() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await AppUpdateService.dismissSoftUpdate(prefs, _updateInfo.targetVersion);
    if (!mounted) return;
    setState(() => _softDismissedInSession = true);
  }

  @override
  Widget build(BuildContext context) {
    final showHard = _updateInfo.type == AppUpdateType.hard;
    final showSoft =
        _updateInfo.type == AppUpdateType.soft && !_softDismissedInSession;

    if (!showHard && !showSoft) {
      return widget.child;
    }

    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
    final buttonFg = primary.computeLuminance() > 0.25
        ? Colors.black
        : Colors.white;
    final hasWhatsNew = _updateInfo.whatsNew.isNotEmpty;

    return PopScope(
      canPop: !showHard,
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: GestureDetector(
              onTap: showHard ? null : _handleLater,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  color: Colors.black.withValues(alpha: showHard ? 0.78 : 0.6),
                  alignment: Alignment.bottomCenter,
                  child: GestureDetector(
                    onTap: () {}, // Absorb taps on sheet itself
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxWidth: 520),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(32),
                          ),
                          border: Border(
                            top: BorderSide(
                              color: primary.withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                          gradient: RadialGradient(
                            center: const Alignment(0, -1.1),
                            radius: 1.2,
                            colors: [
                              primary.withValues(
                                alpha: theme.brightness == Brightness.dark
                                    ? 0.16
                                    : 0.1,
                              ),
                              surface,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 32,
                              offset: const Offset(0, -8),
                            ),
                          ],
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 14, 24, 22),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Top drag indicator
                                Center(
                                  child: Container(
                                    width: 40,
                                    height: 4,
                                    margin: const EdgeInsets.only(bottom: 18),
                                    decoration: BoxDecoration(
                                      color: onSurface.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),

                                // Header row: icon badge + version pill
                                Row(
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: primary.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: primary.withValues(alpha: 0.3),
                                        ),
                                      ),
                                      child: Icon(
                                        showHard
                                            ? Icons.system_update_rounded
                                            : Icons.rocket_launch_rounded,
                                        size: 24,
                                        color: primary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: showHard
                                                      ? theme.colorScheme.error
                                                          .withValues(
                                                              alpha: 0.15)
                                                      : primary.withValues(
                                                          alpha: 0.14),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                child: Text(
                                                  showHard
                                                      ? 'REQUIRED UPDATE'
                                                      : 'NEW VERSION',
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.8,
                                                    color: showHard
                                                        ? theme
                                                            .colorScheme.error
                                                        : primary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                _updateInfo.currentVersion
                                                        .isNotEmpty
                                                    ? 'v${_updateInfo.currentVersion} → v${_updateInfo.targetVersion}'
                                                    : 'v${_updateInfo.targetVersion}',
                                                style: GoogleFonts.outfit(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _updateInfo.title,
                                            style: GoogleFonts.outfit(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.3,
                                              color: onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 14),
                                Text(
                                  _updateInfo.message,
                                  style: GoogleFonts.outfit(
                                    fontSize: 13.5,
                                    color: onSurfaceVariant,
                                    height: 1.5,
                                  ),
                                ),

                                // Optional "What's New" Changelog Card
                                if (hasWhatsNew) ...[
                                  const SizedBox(height: 16),
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: onSurface.withValues(alpha: 0.04),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: onSurface.withValues(alpha: 0.1),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.auto_awesome_rounded,
                                              size: 14,
                                              color: primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              "WHAT'S NEW",
                                              style: GoogleFonts.outfit(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.0,
                                                color: primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxHeight: 160,
                                          ),
                                          child: SingleChildScrollView(
                                            child: Column(
                                              children: _updateInfo.whatsNew
                                                  .map(
                                                    (item) => Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                        bottom: 7,
                                                      ),
                                                      child: Row(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    top: 2),
                                                            child: Icon(
                                                              Icons
                                                                  .check_circle_rounded,
                                                              size: 14,
                                                              color: primary,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Expanded(
                                                            child: Text(
                                                              item,
                                                              style: GoogleFonts
                                                                  .outfit(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                height: 1.35,
                                                                color:
                                                                    onSurface,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 22),

                                // Primary CTA
                                SizedBox(
                                  height: 54,
                                  child: ElevatedButton.icon(
                                    onPressed: () => AppUpdateService.openStore(
                                      _updateInfo.storeUrl,
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primary,
                                      foregroundColor: buttonFg,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(28),
                                      ),
                                      elevation: 0,
                                    ),
                                    icon: const Icon(
                                      Icons.download_rounded,
                                      size: 20,
                                    ),
                                    label: Text(
                                      'Update Now',
                                      style: GoogleFonts.outfit(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),

                                if (!showHard) ...[
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    height: 44,
                                    child: TextButton(
                                      onPressed: _handleLater,
                                      style: TextButton.styleFrom(
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                        ),
                                      ),
                                      child: Text(
                                        'Maybe Later',
                                        style: GoogleFonts.outfit(
                                          color: onSurfaceVariant,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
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
    );
  }
}
