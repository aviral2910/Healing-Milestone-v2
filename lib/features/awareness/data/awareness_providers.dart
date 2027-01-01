import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/network/api_client.dart';
import '../domain/emergency_guide_model.dart';
import 'awareness_content_repository.dart';
import 'emergency_science_data.dart';

enum AwarenessLanguage {
  en,
  hi,
}

enum ScienceDepth {
  simple,
  clinical,
}

extension AwarenessLanguageX on AwarenessLanguage {
  String get code => this == AwarenessLanguage.hi ? 'hi' : 'en';
  String get label => this == AwarenessLanguage.hi ? 'हिन्दी' : 'English';
  String get shortLabel => this == AwarenessLanguage.hi ? 'हिं' : 'EN';
  String get ttsLocale => this == AwarenessLanguage.hi ? 'hi-IN' : 'en-US';
}

class EmergencyRegionOption {
  final String region;
  final String code;
  final String number;

  const EmergencyRegionOption({
    required this.region,
    required this.code,
    required this.number,
  });
}

const List<EmergencyRegionOption> emergencyRegions = [
  EmergencyRegionOption(
      region: 'India / EU (Unified)', code: 'IN / EU', number: '112'),
  EmergencyRegionOption(
      region: 'India (Ambulance)', code: 'IN', number: '108'),
  EmergencyRegionOption(
      region: 'United States & Canada', code: 'US / CA', number: '911'),
  EmergencyRegionOption(region: 'United Kingdom', code: 'UK', number: '999'),
  EmergencyRegionOption(region: 'Australia', code: 'AU', number: '000'),
];

class AwarenessState {
  final String emergencyNumber;
  final String emergencyRegionCode;
  final Set<String> completedGuideIds;
  final AwarenessLanguage language;
  final ScienceDepth scienceDepth;

  const AwarenessState({
    this.emergencyNumber = '112',
    this.emergencyRegionCode = 'IN / EU',
    this.completedGuideIds = const {},
    this.language = AwarenessLanguage.en,
    this.scienceDepth = ScienceDepth.simple,
  });

  AwarenessState copyWith({
    String? emergencyNumber,
    String? emergencyRegionCode,
    Set<String>? completedGuideIds,
    AwarenessLanguage? language,
    ScienceDepth? scienceDepth,
  }) {
    return AwarenessState(
      emergencyNumber: emergencyNumber ?? this.emergencyNumber,
      emergencyRegionCode: emergencyRegionCode ?? this.emergencyRegionCode,
      completedGuideIds: completedGuideIds ?? this.completedGuideIds,
      language: language ?? this.language,
      scienceDepth: scienceDepth ?? this.scienceDepth,
    );
  }
}

class AwarenessNotifier extends Notifier<AwarenessState> {
  static const _keyEmergencyNumber = 'awareness_emergency_number';
  static const _keyEmergencyRegion = 'awareness_emergency_region';
  static const _keyCompletedGuides = 'awareness_completed_guides';
  static const _keyLanguage = 'awareness_language';
  static const _keyScienceDepth = 'awareness_science_depth';

  StreamSubscription<User?>? _authSub;

  @override
  AwarenessState build() {
    ref.onDispose(() => _authSub?.cancel());
    _loadFromPrefs();
    _listenAuthChanges();
    return const AwarenessState();
  }

  void _listenAuthChanges() {
    try {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        _syncUserProgress(user);
      });
    } catch (_) {
      // Ignore in widget tests where Firebase is not initialized
    }
  }

  Future<void> _syncUserProgress(User? user) async {
    if (user == null) {
      state = state.copyWith(completedGuideIds: const {});
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final cacheKey = '${_keyCompletedGuides}_${user.uid}';
    final cached = prefs.getStringList(cacheKey) ?? [];
    state = state.copyWith(completedGuideIds: cached.toSet());

    try {
      final api = ref.read(apiClientProvider);
      final res = await api.dio.get('/api/awareness/progress');
      final raw = res.data?['completedGuideIds'];
      if (raw is List) {
        final ids = raw.map((e) => e.toString()).toSet();
        state = state.copyWith(completedGuideIds: ids);
        await prefs.setStringList(cacheKey, ids.toList());
      }
    } catch (_) {
      // Offline or API error: keep cached user progress
    }
  }

  (String, String) _detectLocaleDefault() {
    final country =
        WidgetsBinding.instance.platformDispatcher.locale.countryCode?.toUpperCase();
    switch (country) {
      case 'US':
      case 'CA':
        return ('911', 'US / CA');
      case 'GB':
      case 'UK':
        return ('999', 'UK');
      case 'AU':
        return ('000', 'AU');
      default:
        return ('112', 'IN / EU');
    }
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final (defaultNum, defaultRegion) = _detectLocaleDefault();
    final savedNumber = prefs.getString(_keyEmergencyNumber) ?? defaultNum;
    final savedRegion = prefs.getString(_keyEmergencyRegion) ?? defaultRegion;
    final savedLang = prefs.getString(_keyLanguage) ?? 'en';
    final savedDepth = prefs.getString(_keyScienceDepth) ?? 'simple';

    Set<String> initialCompleted = const {};
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        initialCompleted =
            (prefs.getStringList('${_keyCompletedGuides}_${currentUser.uid}') ??
                    [])
                .toSet();
      }
    } catch (_) {}

    state = state.copyWith(
      emergencyNumber: savedNumber,
      emergencyRegionCode: savedRegion,
      completedGuideIds: initialCompleted,
      language: savedLang == 'hi' ? AwarenessLanguage.hi : AwarenessLanguage.en,
      scienceDepth:
          savedDepth == 'clinical' ? ScienceDepth.clinical : ScienceDepth.simple,
    );

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        await _syncUserProgress(currentUser);
      }
    } catch (_) {}
  }

  Future<void> setEmergencyRegion(String number, String regionCode) async {
    state = state.copyWith(
      emergencyNumber: number,
      emergencyRegionCode: regionCode,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyEmergencyNumber, number);
    await prefs.setString(_keyEmergencyRegion, regionCode);
  }

  Future<void> setLanguage(AwarenessLanguage lang) async {
    state = state.copyWith(language: lang);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLanguage, lang.code);
  }

  Future<void> setScienceDepth(ScienceDepth depth) async {
    state = state.copyWith(scienceDepth: depth);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyScienceDepth,
      depth == ScienceDepth.clinical ? 'clinical' : 'simple',
    );
  }

  Future<bool> markGuideCompleted(
    String guideId, {
    int? score,
    int? totalQuestions,
  }) async {
    User? currentUser;
    try {
      currentUser = FirebaseAuth.instance.currentUser;
    } catch (_) {}
    if (currentUser == null) return false;

    try {
      final api = ref.read(apiClientProvider);
      final res = await api.dio.post(
        '/api/awareness/progress/complete',
        data: {
          'guideId': guideId,
          'score': score ?? 1,
          'totalQuestions': totalQuestions ?? 1,
        },
      );
      final raw = res.data?['completedGuideIds'];
      final updated = raw is List
          ? raw.map((e) => e.toString()).toSet()
          : {...state.completedGuideIds, guideId};
      state = state.copyWith(completedGuideIds: updated);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        '${_keyCompletedGuides}_${currentUser.uid}',
        updated.toList(),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

final awarenessProvider =
    NotifierProvider<AwarenessNotifier, AwarenessState>(() {
  return AwarenessNotifier();
});

class AwarenessContentState {
  final AwarenessContentBundle en;
  final AwarenessContentBundle hi;
  final int? justUpdatedVersion;

  const AwarenessContentState({
    required this.en,
    required this.hi,
    this.justUpdatedVersion,
  });

  List<EmergencyGuide> guidesFor(AwarenessLanguage lang) =>
      lang == AwarenessLanguage.hi ? hi.guides : en.guides;

  EmergencyScienceInfo? scienceFor(
    String guideId,
    AwarenessLanguage lang, {
    ScienceDepth depth = ScienceDepth.simple,
  }) {
    final bundle = lang == AwarenessLanguage.hi ? hi : en;
    final map =
        depth == ScienceDepth.clinical ? bundle.scienceClinical : bundle.scienceSimple;
    return map[guideId];
  }

  List<EmergencyQuizQuestion> scienceQuizzesFor(
    String guideId,
    AwarenessLanguage lang,
  ) {
    final bundle = lang == AwarenessLanguage.hi ? hi : en;
    return bundle.scienceQuizzes[guideId] ?? const [];
  }

  AwarenessContentState copyWith({
    AwarenessContentBundle? en,
    AwarenessContentBundle? hi,
    int? justUpdatedVersion,
    bool clearUpdateNotice = false,
  }) {
    return AwarenessContentState(
      en: en ?? this.en,
      hi: hi ?? this.hi,
      justUpdatedVersion: clearUpdateNotice
          ? null
          : (justUpdatedVersion ?? this.justUpdatedVersion),
    );
  }
}

class AwarenessContentNotifier extends Notifier<AwarenessContentState> {
  @override
  AwarenessContentState build() {
    _initAndSync();
    return AwarenessContentState(
      en: AwarenessContentBundle.bundled(AwarenessLanguage.en),
      hi: AwarenessContentBundle.bundled(AwarenessLanguage.hi),
    );
  }

  Future<void> _initAndSync() async {
    final cachedEn =
        await AwarenessContentRepository.loadCached(AwarenessLanguage.en);
    final cachedHi =
        await AwarenessContentRepository.loadCached(AwarenessLanguage.hi);
    state = state.copyWith(en: cachedEn, hi: cachedHi);

    final res = await AwarenessContentRepository.syncIfNeeded();
    if (res.updated) {
      final freshEn =
          await AwarenessContentRepository.loadCached(AwarenessLanguage.en);
      final freshHi =
          await AwarenessContentRepository.loadCached(AwarenessLanguage.hi);
      state = state.copyWith(
        en: freshEn,
        hi: freshHi,
        justUpdatedVersion: res.version,
      );
    }
  }

  void dismissUpdateNotice() {
    state = state.copyWith(clearUpdateNotice: true);
  }
}

final awarenessContentProvider =
    NotifierProvider<AwarenessContentNotifier, AwarenessContentState>(() {
  return AwarenessContentNotifier();
});

Future<void> launchEmergencyDialer(BuildContext context, String number) async {
  final uri = Uri(scheme: 'tel', path: number);
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri);
  } else if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Dial $number immediately from your phone app.'),
      ),
    );
  }
}

void showEmergencySosSheet(BuildContext context, WidgetRef ref) {
  final theme = Theme.of(context);
  final primary = theme.colorScheme.primary;
  final customController = TextEditingController();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: theme.cardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return Consumer(
        builder: (ctx, sheetRef, _) {
          final state = sheetRef.watch(awarenessProvider);
          final isHi = state.language == AwarenessLanguage.hi;

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.dividerColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Primary Call CTA (prevents accidental 1-tap dialing)
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: (theme.brightness == Brightness.dark
                              ? const Color(0xFFEF4444)
                              : const Color(0xFFDC2626))
                          .withValues(
                            alpha:
                                theme.brightness == Brightness.dark ? 0.14 : 0.08,
                          ),
                      foregroundColor: theme.brightness == Brightness.dark
                          ? const Color(0xFFEF4444)
                          : const Color(0xFFDC2626),
                      side: BorderSide(
                        color: (theme.brightness == Brightness.dark
                                ? const Color(0xFFEF4444)
                                : const Color(0xFFDC2626))
                            .withValues(alpha: 0.6),
                        width: 1.3,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      launchEmergencyDialer(context, state.emergencyNumber);
                    },
                    icon: const Icon(Icons.call_rounded, size: 20),
                    label: Text(
                      isHi
                          ? 'अभी ${state.emergencyNumber} पर कॉल करें'
                          : 'Call ${state.emergencyNumber} Now',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  isHi
                      ? 'क्षेत्र या नंबर बदलें'
                      : 'Switch Emergency Number',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                ...emergencyRegions.map((opt) {
                  final selected = state.emergencyNumber == opt.number &&
                      state.emergencyRegionCode == opt.code;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        sheetRef
                            .read(awarenessProvider.notifier)
                            .setEmergencyRegion(opt.number, opt.code);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? primary.withValues(alpha: 0.12)
                              : theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? primary : theme.dividerColor,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              opt.number,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                opt.region,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            if (selected)
                              Icon(Icons.check_circle,
                                  color: primary, size: 18),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: customController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          hintText: isHi
                              ? 'या कस्टम नंबर दर्ज करें...'
                              : 'Or enter custom number...',
                          isDense: true,
                          filled: true,
                          fillColor: theme.scaffoldBackgroundColor,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: theme.dividerColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: theme.dividerColor),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () {
                        final num = customController.text.trim();
                        if (num.isNotEmpty) {
                          sheetRef
                              .read(awarenessProvider.notifier)
                              .setEmergencyRegion(num, 'CUSTOM');
                          customController.clear();
                        }
                      },
                      child: Text(isHi ? 'सहेजें' : 'Save'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
