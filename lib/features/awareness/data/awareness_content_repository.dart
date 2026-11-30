import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/emergency_guide_model.dart';
import 'awareness_providers.dart';
import 'emergency_guides_data.dart';
import 'emergency_guides_data_hi.dart';
import 'emergency_science_data.dart';
import 'emergency_science_quizzes.dart';

class AwarenessContentBundle {
  final int version;
  final AwarenessLanguage language;
  final List<EmergencyGuide> guides;
  final Map<String, EmergencyScienceInfo> scienceSimple;
  final Map<String, EmergencyScienceInfo> scienceClinical;
  final Map<String, List<EmergencyQuizQuestion>> scienceQuizzes;

  const AwarenessContentBundle({
    required this.version,
    required this.language,
    required this.guides,
    required this.scienceSimple,
    required this.scienceClinical,
    required this.scienceQuizzes,
  });

  factory AwarenessContentBundle.bundled(AwarenessLanguage language) {
    final guides =
        language == AwarenessLanguage.hi ? emergencyGuidesDataHi : emergencyGuidesData;
    final simple = <String, EmergencyScienceInfo>{};
    final clinical = <String, EmergencyScienceInfo>{};
    final quizzes = <String, List<EmergencyQuizQuestion>>{};

    for (final g in guides) {
      final s = getEmergencyScience(g.id, language, depth: ScienceDepth.simple);
      if (s != null) simple[g.id] = s;
      final c = getEmergencyScience(g.id, language, depth: ScienceDepth.clinical);
      if (c != null) clinical[g.id] = c;
      final q = getScienceQuizzes(g.id, language);
      if (q.isNotEmpty) quizzes[g.id] = q;
    }

    return AwarenessContentBundle(
      version: AwarenessContentRepository.bundledVersion,
      language: language,
      guides: guides,
      scienceSimple: simple,
      scienceClinical: clinical,
      scienceQuizzes: quizzes,
    );
  }

  static AwarenessContentBundle? fromJsonMap(
    Map<String, dynamic> map,
    AwarenessLanguage fallbackLang,
  ) {
    try {
      final version = (map['version'] as num?)?.toInt() ?? 0;
      final rawGuides = map['guides'] as List<dynamic>?;
      if (version <= 0 || rawGuides == null || rawGuides.isEmpty) return null;

      final guides = rawGuides
          .whereType<Map<String, dynamic>>()
          .map(_guideFromJson)
          .toList();
      if (guides.isEmpty) return null;

      final simple = _scienceMapFromJson(map['scienceSimple']);
      final clinical = _scienceMapFromJson(map['scienceClinical']);
      final quizzes = _quizMapFromJson(map['scienceQuizzes']);

      return AwarenessContentBundle(
        version: version,
        language: map['language'] == 'hi' ? AwarenessLanguage.hi : fallbackLang,
        guides: guides,
        scienceSimple: simple,
        scienceClinical: clinical,
        scienceQuizzes: quizzes,
      );
    } catch (_) {
      return null;
    }
  }

  static EmergencyCategory _categoryFromString(String? raw) {
    for (final c in EmergencyCategory.values) {
      if (c.name == raw) return c;
    }
    return EmergencyCategory.cardiac;
  }

  static EmergencyGuide _guideFromJson(Map<String, dynamic> m) {
    final steps = (m['steps'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(
          (s) => EmergencyStep(
            stepNumber: (s['stepNumber'] as num?)?.toInt() ?? 1,
            title: (s['title'] ?? '') as String,
            instruction: (s['instruction'] ?? '') as String,
            voicePrompt: (s['voicePrompt'] ?? '') as String,
            criticalNote: s['criticalNote'] as String?,
          ),
        )
        .toList();

    final quizzes = (m['quizzes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(_quizFromJson)
        .toList();

    return EmergencyGuide(
      id: (m['id'] ?? '') as String,
      title: (m['title'] ?? '') as String,
      subtitle: (m['subtitle'] ?? '') as String,
      category: _categoryFromString(m['category'] as String?),
      isCritical: (m['isCritical'] as bool?) ?? false,
      hasMetronome: (m['hasMetronome'] as bool?) ?? false,
      estimatedReadMinutes: (m['estimatedReadMinutes'] as num?)?.toInt() ?? 2,
      whenToCallEmergency: (m['whenToCallEmergency'] ?? '') as String,
      steps: steps,
      doNots: (m['doNots'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      quizzes: quizzes,
    );
  }

  static EmergencyQuizQuestion _quizFromJson(Map<String, dynamic> q) {
    return EmergencyQuizQuestion(
      question: (q['question'] ?? '') as String,
      options: (q['options'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      correctIndex: (q['correctIndex'] as num?)?.toInt() ?? 0,
      explanation: (q['explanation'] ?? '') as String,
    );
  }

  static Map<String, EmergencyScienceInfo> _scienceMapFromJson(dynamic raw) {
    if (raw is! Map<String, dynamic>) return const {};
    final out = <String, EmergencyScienceInfo>{};
    raw.forEach((key, val) {
      if (val is Map<String, dynamic>) {
        final facts = (val['facts'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(
              (f) => EmergencyScienceFact(
                action: (f['action'] ?? '') as String,
                reason: (f['reason'] ?? '') as String,
              ),
            )
            .toList();
        out[key] = EmergencyScienceInfo(
          bodyMechanism: (val['bodyMechanism'] ?? '') as String,
          facts: facts,
          mythBuster: (val['mythBuster'] ?? '') as String,
          reference: (val['reference'] as String?) ??
              'AHA / Red Cross / WHO First-Aid Guidelines',
        );
      }
    });
    return out;
  }

  static Map<String, List<EmergencyQuizQuestion>> _quizMapFromJson(
      dynamic raw) {
    if (raw is! Map<String, dynamic>) return const {};
    final out = <String, List<EmergencyQuizQuestion>>{};
    raw.forEach((key, val) {
      if (val is List<dynamic>) {
        out[key] = val
            .whereType<Map<String, dynamic>>()
            .map(_quizFromJson)
            .toList();
      }
    });
    return out;
  }
}

class AwarenessSyncResult {
  final bool updated;
  final int version;
  const AwarenessSyncResult({required this.updated, required this.version});
}

class AwarenessContentRepository {
  static const int bundledVersion = 1;
  static const _keyVersion = 'awareness_cache_version';
  static const _keyLastSyncMs = 'awareness_last_sync_ms';
  static const _keyBundleEn = 'awareness_cache_bundle_en';
  static const _keyBundleHi = 'awareness_cache_bundle_hi';
  static const _syncIntervalMs = 6 * 60 * 60 * 1000; // 6 hours

  static Future<AwarenessContentBundle> loadCached(
    AwarenessLanguage language,
  ) async {
    final fallback = AwarenessContentBundle.bundled(language);
    try {
      final prefs = await SharedPreferences.getInstance();
      final key =
          language == AwarenessLanguage.hi ? _keyBundleHi : _keyBundleEn;
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return fallback;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final bundle = AwarenessContentBundle.fromJsonMap(decoded, language);
        if (bundle != null && bundle.version >= bundledVersion) {
          return bundle;
        }
      }
    } catch (_) {
      // Corrupt cache: keep using bundled fallback
    }
    return fallback;
  }

  static Future<AwarenessSyncResult> syncIfNeeded({bool force = false}) async {
    int cachedVersion = bundledVersion;
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedVer = prefs.getInt(_keyVersion) ?? 0;
      if (storedVer > cachedVersion) cachedVersion = storedVer;

      if (!force) {
        final lastSync = prefs.getInt(_keyLastSyncMs) ?? 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastSync < _syncIntervalMs) {
          return AwarenessSyncResult(updated: false, version: cachedVersion);
        }
      }
      await prefs.setInt(
        _keyLastSyncMs,
        DateTime.now().millisecondsSinceEpoch,
      );

      final firestore = FirebaseFirestore.instance;
      final manifestDoc =
          await firestore.collection('awareness_meta').doc('manifest').get();
      if (!manifestDoc.exists) {
        return AwarenessSyncResult(updated: false, version: cachedVersion);
      }

      final remoteVersion =
          (manifestDoc.data()?['version'] as num?)?.toInt() ?? 0;
      if (remoteVersion <= cachedVersion) {
        return AwarenessSyncResult(updated: false, version: cachedVersion);
      }

      final snaps = await Future.wait([
        firestore.collection('awareness_content').doc('en').get(),
        firestore.collection('awareness_content').doc('hi').get(),
      ]);

      final enMap = snaps[0].data();
      final hiMap = snaps[1].data();
      if (enMap == null || hiMap == null) {
        return AwarenessSyncResult(updated: false, version: cachedVersion);
      }

      final enBundle =
          AwarenessContentBundle.fromJsonMap(enMap, AwarenessLanguage.en);
      final hiBundle =
          AwarenessContentBundle.fromJsonMap(hiMap, AwarenessLanguage.hi);
      if (enBundle == null || hiBundle == null) {
        return AwarenessSyncResult(updated: false, version: cachedVersion);
      }

      await prefs.setString(_keyBundleEn, jsonEncode(enMap));
      await prefs.setString(_keyBundleHi, jsonEncode(hiMap));
      await prefs.setInt(_keyVersion, remoteVersion);

      return AwarenessSyncResult(updated: true, version: remoteVersion);
    } catch (_) {
      // Offline or Firestore unavailable: keep using local cache / bundled fallback
      return AwarenessSyncResult(updated: false, version: cachedVersion);
    }
  }
}
