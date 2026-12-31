import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/ai_access_service.dart';
import '../../../../shared/widgets/app_gradient_fab.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../data/models/biomarker_model.dart';
import '../../data/models/medical_vault_models.dart';
import '../../data/repositories/medical_vault_repository.dart';
import '../providers/medical_vault_providers.dart';
import '../providers/trends_provider.dart';
import '../providers/vault_access_provider.dart';
import '../widgets/report_timeline_node.dart';
import 'metric_detail_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Calm Color Palette & Shared Helpers (Subtle coral-red ONLY on elevated data)
// ─────────────────────────────────────────────────────────────────────────────

Color _elevatedCoral(ThemeData theme) => theme.brightness == Brightness.dark
    ? const Color(0xFFE56B6F)
    : const Color(0xFFD1434B);

bool _isQuickVitalBiomarker(String name) {
  if (_categoryForBiomarker(name) == 'Vitals & Measurements') return true;
  final lower = name.toLowerCase().trim();
  return lower == 'glucose' ||
      lower == 'blood glucose' ||
      lower == 'blood sugar' ||
      lower == 'sugar';
}

bool _isStandaloneVitalRecord(MedicalRecord record) {
  if (record.category == 'standalone_metric') return true;
  if (record.files.isEmpty &&
      record.reportTypes.length == 1 &&
      record.reportTypes.first.trim().toLowerCase() == 'standalone metric') {
    return true;
  }
  return false;
}

const List<String> _kAllCategories = [
  'Lipids & Heart Health',
  'Metabolic',
  'Vitals & Measurements',
  'Liver Function (LFT)',
  'Kidney Function (KFT)',
  'Blood Count (CBC)',
  'Electrolytes & Minerals',
  'Vitamins & Hormones',
  'Other Biomarkers',
];

const List<(String, String, String, IconData)> _kQuickVitals = [
  ('Blood Pressure', 'BP', 'mmHg', Icons.favorite_outline_rounded),
  ('Weight', 'Weight', 'kg', Icons.monitor_weight_outlined),
  ('Glucose', 'Glucose', 'mg/dL', Icons.water_drop_outlined),
  ('Heart Rate', 'Heart Rate', 'bpm', Icons.monitor_heart_outlined),
  ('Temperature', 'Temp', '°F', Icons.thermostat_outlined),
];

String _categoryForBiomarker(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('cholesterol') ||
      lower.contains('hdl') ||
      lower.contains('ldl') ||
      lower.contains('vldl') ||
      lower.contains('triglyceride') ||
      lower.contains('homocysteine') ||
      lower.contains('creatine kinase')) {
    return 'Lipids & Heart Health';
  }
  if (lower.contains('glucose') ||
      lower.contains('sugar') ||
      lower.contains('hba1c') ||
      lower.contains('hemoglobin a1c') ||
      lower.contains('eag') ||
      lower.contains('insulin')) {
    return 'Metabolic';
  }
  if (lower.contains('pressure') ||
      lower.contains('heart rate') ||
      lower.contains('weight') ||
      lower.contains('bmi') ||
      lower.contains('temperature') ||
      lower.contains('spo2') ||
      lower.contains('oxygen saturation') ||
      lower.contains('respiratory')) {
    return 'Vitals & Measurements';
  }
  if (lower.contains('alt') ||
      lower.contains('sgpt') ||
      lower.contains('ast') ||
      lower.contains('sgot') ||
      lower.contains('alp') ||
      lower.contains('alkaline phosphatase') ||
      lower.contains('ggt') ||
      lower.contains('bilirubin') ||
      lower.contains('albumin') ||
      lower.contains('globulin') ||
      lower.contains('total protein')) {
    return 'Liver Function (LFT)';
  }
  if (lower.contains('creatinine') ||
      lower.contains('bun') ||
      lower.contains('urea') ||
      lower.contains('egfr') ||
      lower.contains('uric acid')) {
    return 'Kidney Function (KFT)';
  }
  if (lower.contains('white blood') ||
      lower.contains('wbc') ||
      lower.contains('red blood') ||
      lower.contains('rbc') ||
      lower.contains('hemoglobin') ||
      lower.contains('platelet') ||
      lower.contains('hematocrit') ||
      lower.contains('mcv') ||
      lower.contains('mch') ||
      lower.contains('mchc') ||
      lower.contains('rdw') ||
      lower.contains('neutrophil') ||
      lower.contains('lymphocyte') ||
      lower.contains('monocyte') ||
      lower.contains('eosinophil') ||
      lower.contains('basophil') ||
      lower.contains('esr')) {
    return 'Blood Count (CBC)';
  }
  if (lower.contains('sodium') ||
      lower.contains('potassium') ||
      lower.contains('chloride') ||
      lower.contains('calcium') ||
      lower.contains('magnesium') ||
      lower.contains('phosphorus') ||
      lower.contains('carbon dioxide') ||
      lower.contains('co2') ||
      lower.contains('iron') ||
      lower.contains('tibc') ||
      lower.contains('ferritin') ||
      lower.contains('transferrin')) {
    return 'Electrolytes & Minerals';
  }
  if (lower.contains('vitamin') ||
      lower.contains('folate') ||
      lower.contains('folic') ||
      lower.contains('thyroid') ||
      lower.contains('tsh') ||
      lower.contains('free t3') ||
      lower.contains('free t4') ||
      lower.contains('total t3') ||
      lower.contains('total t4')) {
    return 'Vitamins & Hormones';
  }
  return 'Other Biomarkers';
}

IconData _categoryIcon(String category) {
  switch (category) {
    case 'Lipids & Heart Health':
      return Icons.favorite_outline_rounded;
    case 'Metabolic':
      return Icons.bolt_rounded;
    case 'Vitals & Measurements':
      return Icons.monitor_heart_outlined;
    case 'Liver Function (LFT)':
      return Icons.science_outlined;
    case 'Kidney Function (KFT)':
      return Icons.water_damage_outlined;
    case 'Blood Count (CBC)':
      return Icons.water_drop_outlined;
    case 'Electrolytes & Minerals':
      return Icons.grain_rounded;
    case 'Vitamins & Hormones':
      return Icons.wb_sunny_outlined;
    default:
      return Icons.biotech_rounded;
  }
}

/// Crisp short label for the horizontal biomarker category tiles.
String _oneWordCategoryName(String category) {
  switch (category) {
    case 'Lipids & Heart Health':
      return 'Heart';
    case 'Metabolic':
      return 'Metabolic';
    case 'Vitals & Measurements':
      return 'Vitals';
    case 'Liver Function (LFT)':
      return 'Liver';
    case 'Kidney Function (KFT)':
      return 'Kidney';
    case 'Blood Count (CBC)':
      return 'Blood';
    case 'Electrolytes & Minerals':
      return 'Minerals';
    case 'Vitamins & Hormones':
      return 'Vitamins';
    default:
      return 'Other';
  }
}

/// Friendly filter-pill label inside the Lab Trends screen.
String _pillCategoryName(String category) {
  switch (category) {
    case 'Lipids & Heart Health':
      return 'Heart & Lipids';
    case 'Vitals & Measurements':
      return 'Vitals';
    case 'Liver Function (LFT)':
      return 'Liver (LFT)';
    case 'Kidney Function (KFT)':
      return 'Kidney (KFT)';
    case 'Blood Count (CBC)':
      return 'Blood (CBC)';
    case 'Electrolytes & Minerals':
      return 'Minerals';
    case 'Vitamins & Hormones':
      return 'Vitamins';
    case 'Other Biomarkers':
      return 'Other';
    default:
      return category;
  }
}

List<BiomarkerTrendModel> _concerningTrends(List<BiomarkerTrendModel> trends) {
  final now = DateTime.now();
  final flagged = trends.where((t) {
    if (t.dataPoints.isEmpty) return false;
    final latest = t.dataPoints.reduce((a, b) => a.date.isAfter(b.date) ? a : b);
    return latest.isAbnormal == true &&
        now.difference(latest.date).inDays <= 180;
  }).toList();
  flagged.sort((a, b) {
    final aDate = a.dataPoints
        .reduce((x, y) => x.date.isAfter(y.date) ? x : y)
        .date;
    final bDate = b.dataPoints
        .reduce((x, y) => x.date.isAfter(y.date) ? x : y)
        .date;
    return bDate.compareTo(aDate);
  });
  return flagged;
}

String _formatRelativeDate(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(date.year, date.month, date.day);
  final diff = today.difference(target).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return DateFormat('MMM d').format(date);
}

String _formatCompactNumber(double value) {
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
}

class _ParsedTrendsData {
  final Map<String, BiomarkerTrendModel> processed;
  final BiomarkerTrendModel? sysTrend;
  final BiomarkerTrendModel? diaTrend;
  final List<Map<String, BiomarkerTrendModel?>> allBundles;
  final List<BiomarkerTrendModel> concerning;
  final DateTime? latestReadingDate;

  const _ParsedTrendsData({
    required this.processed,
    required this.sysTrend,
    required this.diaTrend,
    required this.allBundles,
    required this.concerning,
    required this.latestReadingDate,
  });

  int get totalTrackedCount => allBundles.length;

  factory _ParsedTrendsData.from(List<BiomarkerTrendModel> trends) {
    final processed = <String, BiomarkerTrendModel>{};
    BiomarkerTrendModel? sys;
    BiomarkerTrendModel? dia;
    DateTime? latestDate;

    for (final t in trends) {
      for (final p in t.dataPoints) {
        if (latestDate == null || p.date.isAfter(latestDate)) {
          latestDate = p.date;
        }
      }
      final lower = t.name.toLowerCase();
      if (lower.contains('systolic')) {
        sys = t;
      } else if (lower.contains('diastolic')) {
        dia = t;
      } else {
        processed[t.name] = t;
      }
    }

    final bundles = <Map<String, BiomarkerTrendModel?>>[
      for (final t in processed.values) {'primary': t, 'secondary': null},
      if (sys != null) {'primary': sys, 'secondary': dia},
    ];

    return _ParsedTrendsData(
      processed: processed,
      sysTrend: sys,
      diaTrend: dia,
      allBundles: bundles,
      concerning: _concerningTrends(trends),
      latestReadingDate: latestDate,
    );
  }

  BiomarkerTrendModel? matchVitalTrend(String name) {
    final exact = processed[name];
    if (exact != null) return exact;
    final lowerTarget = name.toLowerCase();
    for (final entry in processed.entries) {
      if (entry.key.toLowerCase().contains(lowerTarget)) {
        return entry.value;
      }
    }
    return null;
  }
}

class _CategoryTileInfo {
  final String category;
  final String label;
  final IconData icon;
  final int count;
  final bool hasReview;

  const _CategoryTileInfo({
    required this.category,
    required this.label,
    required this.icon,
    required this.count,
    required this.hasReview,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Main Medical Vault Screen — Serene Editorial Redesign
// ─────────────────────────────────────────────────────────────────────────────

class TrendsTab extends ConsumerStatefulWidget {
  final Widget? topWidget;
  final VoidCallback? onUploadReport;

  const TrendsTab({
    super.key,
    this.topWidget,
    this.onUploadReport,
  });

  @override
  ConsumerState<TrendsTab> createState() => _TrendsTabState();
}

class _TrendsTabState extends ConsumerState<TrendsTab> {
  List<String> _pinnedMetrics = [];

  @override
  void initState() {
    super.initState();
    _loadPinned();
  }

  Future<void> _loadPinned() async {
    final prefs = await SharedPreferences.getInstance();
    final key = pinnedMetricsPrefsKey(
      ref.read(activeVaultContextProvider)?.ownerUserId,
    );
    if (!mounted) return;
    setState(() {
      _pinnedMetrics = prefs.getStringList(key) ?? [];
    });
  }

  Future<void> _refreshAll() async {
    await _loadPinned();
    ref.invalidate(vaultAccessSummaryProvider);
    ref.invalidate(biomarkerTrendsProvider);
    ref.invalidate(medicalRecordsProvider);
    ref.invalidate(labAiQuotaProvider);
  }

  Future<void> _openMetricDetail(
    BiomarkerTrendModel trend,
    BiomarkerTrendModel? secondary,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            MetricDetailScreen(trend: trend, secondaryTrend: secondary),
      ),
    );
    _loadPinned();
  }

  Future<void> _openLabTrendsScreen({String initialCategory = 'All'}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _LabTrendsScreen(initialCategory: initialCategory),
      ),
    );
    _loadPinned();
  }

  void _openAllReportsScreen() {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _AllReportsScreen(
          onUploadReport: widget.onUploadReport,
        ),
      ),
    );
  }

  void _openVital(
    String name,
    String defaultUnit,
    _ParsedTrendsData parsed,
  ) {
    HapticFeedback.selectionClick();
    if (name == 'Blood Pressure') {
      _openMetricDetail(
        parsed.sysTrend ??
            const BiomarkerTrendModel(
              name: 'Systolic Blood Pressure',
              dataPoints: [],
            ),
        parsed.diaTrend ??
            const BiomarkerTrendModel(
              name: 'Diastolic Blood Pressure',
              dataPoints: [],
            ),
      );
    } else {
      final matched = parsed.matchVitalTrend(name);
      _openMetricDetail(
        matched ??
            BiomarkerTrendModel(
              name: name,
              unit: defaultUnit,
              dataPoints: [],
            ),
        null,
      );
    }
  }

  void _showFtuxVitalPickerSheet(
    BuildContext context,
    ThemeData theme,
    bool isDark,
    _ParsedTrendsData parsed,
  ) {
    HapticFeedback.selectionClick();
    final primary = theme.colorScheme.primary;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.12 : 0.08,
              ),
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Choose a Vital to Log',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                ..._kQuickVitals.map((entry) {
                  final name = entry.$1;
                  final unit = entry.$3;
                  final icon = entry.$4;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.pop(ctx);
                          _openVital(name, unit, parsed);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: isDark ? 0.04 : 0.03,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.09 : 0.07,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: primary.withValues(
                                    alpha: isDark ? 0.15 : 0.10,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(icon, size: 18, color: primary),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                unit,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeVaultContextProvider, (_, __) => _loadPinned());
    final activeVault = ref.watch(activeVaultContextProvider);
    final isReadOnly = activeVault?.isReadOnly ?? false;
    final trendsAsync = ref.watch(biomarkerTrendsProvider);
    final recordsAsync = ref.watch(medicalRecordsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    if ((trendsAsync.isLoading && !trendsAsync.hasValue) &&
        (recordsAsync.isLoading && !recordsAsync.hasValue)) {
      return const Center(child: AppLoader());
    }

    final trends = trendsAsync.value ?? const <BiomarkerTrendModel>[];
    final records = recordsAsync.value ?? const <MedicalRecord>[];
    final parsed = _ParsedTrendsData.from(trends);
    final bool isLoadedBoth = !trendsAsync.isLoading && !recordsAsync.isLoading;
    final bool isFirstTimeVaultUser =
        isLoadedBoth && trends.isEmpty && records.isEmpty;

    // ─── FTUX: Calm empty state (read-only notice if viewing an empty View-Only vault) ───
    if (isFirstTimeVaultUser) {
      if (isReadOnly && activeVault != null) {
        return RefreshIndicator(
          color: primary,
          backgroundColor: theme.colorScheme.surface,
          onRefresh: _refreshAll,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(20, 48, 20, 100),
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: hairline),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.folder_open_rounded,
                      size: 38,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No records in ${activeVault.vaultTitle} yet',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'You have View Only access. Once ${activeVault.shortLabel} adds lab reports or vitals, they will appear here automatically.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      return RefreshIndicator(
        color: primary,
        backgroundColor: theme.colorScheme.surface,
        onRefresh: _refreshAll,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.only(top: 10, bottom: 112),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.topWidget != null) ...[
                widget.topWidget!,
                const SizedBox(height: 14),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _VaultFirstTimeGuideCard(
                  isDark: isDark,
                  onUploadReport: () => widget.onUploadReport?.call(),
                  onLogVital: () =>
                      _showFtuxVitalPickerSheet(context, theme, isDark, parsed),
                ),
              ),
              if (AiAccessService.biomarkerMode != AiFeatureMode.disabled) ...[
                const SizedBox(height: 4),
                _buildAiQuotaStrip(theme, isDark),
              ],
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _TrustFeaturePill(
                      icon: Icons.lock_outline_rounded,
                      label: 'Private to you',
                      isDark: isDark,
                    ),
                    _TrustFeaturePill(
                      icon: Icons.auto_awesome_rounded,
                      label: 'AI lab extraction',
                      isDark: isDark,
                    ),
                    _TrustFeaturePill(
                      icon: Icons.ios_share_rounded,
                      label: 'Doctor share links',
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ─── RETURNING USER DATA PREP ───
    final pinnedBundles = parsed.allBundles.where((b) {
      final p = b['primary'];
      if (p == null || p.dataPoints.isEmpty) return false;
      final name = b['secondary'] != null ? 'Blood Pressure' : p.name;
      return _pinnedMetrics.contains(name);
    }).toList();

    // Lab Biomarkers only (excludes Vitals & quick-logged Glucose already in Vitals row)
    final categoryBuckets = <String, List<Map<String, BiomarkerTrendModel?>>>{};
    int labBiomarkerCount = 0;
    for (final b in parsed.allBundles) {
      final p = b['primary'];
      if (p == null || p.dataPoints.isEmpty) continue;
      final name = b['secondary'] != null ? 'Blood Pressure' : p.name;
      if (_isQuickVitalBiomarker(name)) continue;
      labBiomarkerCount++;
      final cat = _categoryForBiomarker(name);
      categoryBuckets.putIfAbsent(cat, () => []).add(b);
    }
    final activeCategories = categoryBuckets.entries.map((e) {
      final hasReview = e.value.any((b) {
        final p = b['primary']!;
        final latest = p.dataPoints.reduce(
          (a, c) => a.date.isAfter(c.date) ? a : c,
        );
        return latest.isAbnormal == true;
      });
      return _CategoryTileInfo(
        category: e.key,
        label: _oneWordCategoryName(e.key),
        icon: _categoryIcon(e.key),
        count: e.value.length,
        hasReview: hasReview,
      );
    }).toList()
      ..sort((a, b) {
        if (a.category == 'Other Biomarkers') return 1;
        if (b.category == 'Other Biomarkers') return -1;
        final cmp = b.count.compareTo(a.count);
        return cmp != 0 ? cmp : a.label.compareTo(b.label);
      });

    final labReports =
        records.where((r) => !_isStandaloneVitalRecord(r)).toList();
    final sortedReports = List<MedicalRecord>.from(labReports)
      ..sort((a, b) {
        final cmp = b.encounterDate.compareTo(a.encounterDate);
        if (cmp != 0) return cmp;
        return b.createdAt.compareTo(a.createdAt);
      });
    final previewReports = sortedReports.take(3).toList();
    final groupedPreview = <DateTime, List<MedicalRecord>>{};
    for (final r in previewReports) {
      final d = DateTime(
        r.encounterDate.year,
        r.encounterDate.month,
        r.encounterDate.day,
      );
      groupedPreview.putIfAbsent(d, () => []).add(r);
    }
    final sortedPreviewDates = groupedPreview.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return RefreshIndicator(
      color: primary,
      backgroundColor: theme.colorScheme.surface,
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.only(top: 8, bottom: 112),
        children: [
          // Optional Period Cycle Card (scrolls naturally)
          if (widget.topWidget != null) ...[
            widget.topWidget!,
            const SizedBox(height: 14),
          ],

          // 1. Calm Health Pulse Ring Card (Gold + subtle coral sliver for elevated)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _HealthRingCard(
              isDark: isDark,
              totalTracked: parsed.totalTrackedCount,
              reportCount: labReports.length,
              reviewCount: parsed.concerning.length,
              lastUpdatedDate:
                  parsed.latestReadingDate ??
                  (sortedReports.isNotEmpty
                      ? sortedReports.first.encounterDate
                      : null),
              onTapReview: parsed.concerning.isNotEmpty
                  ? () => _presentReviewSheet(
                        context: context,
                        concerning: parsed.concerning,
                        theme: theme,
                        onOpenMetric: (t) => _openMetricDetail(t, null),
                      )
                  : null,
            ),
          ),

          // 2. Vitals — Above Biomarkers & Pinned (horizontal scroll)
          const SizedBox(height: 26),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Vitals',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                ),
                Text(
                  'Tap to log',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _kQuickVitals.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final entry = _kQuickVitals[index];
                return _buildCalmVitalCard(
                  fullName: entry.$1,
                  shortName: entry.$2,
                  defaultUnit: entry.$3,
                  icon: entry.$4,
                  parsed: parsed,
                  theme: theme,
                  isDark: isDark,
                );
              },
            ),
          ),

          // 3. Biomarkers — Single horizontal scrollable row (Lab categories only)
          if (activeCategories.isNotEmpty) ...[
            const SizedBox(height: 26),
            _SectionHeadingRow(
              title: 'Biomarkers',
              actionLabel: 'All $labBiomarkerCount',
              onAction: () => _openLabTrendsScreen(),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: activeCategories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final item = activeCategories[index];
                  return SizedBox(
                    width: 104,
                    child: _CategoryMinimalTile(
                      item: item,
                      isDark: isDark,
                      onTap: () => _openLabTrendsScreen(
                        initialCategory: item.category,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          // 4. Pinned Trends — Sleek horizontal swipeable mini-chart rail
          if (pinnedBundles.isNotEmpty) ...[
            const SizedBox(height: 26),
            _SectionHeadingRow(
              title: 'Pinned',
              count: pinnedBundles.length,
              actionLabel: 'All',
              onAction: () => _openLabTrendsScreen(),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: pinnedBundles.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final b = pinnedBundles[index];
                  return _CompactPinnedCard(
                    trend: b['primary']!,
                    secondaryTrend: b['secondary'],
                    onTap: () =>
                        _openMetricDetail(b['primary']!, b['secondary']),
                  );
                },
              ),
            ),
          ],

          // 5. Lab Reports — Uploaded & created reports only (excludes quick-logged vitals)
          const SizedBox(height: 26),
          _SectionHeadingRow(
            title: 'Lab Reports',
            count: labReports.isNotEmpty ? labReports.length : null,
            actionLabel: labReports.isNotEmpty ? 'View All' : null,
            onAction: labReports.isNotEmpty ? _openAllReportsScreen : null,
          ),

          // Always show daily AI extraction quota cleanly under Lab Reports
          if (AiAccessService.biomarkerMode != AiFeatureMode.disabled)
            _buildAiQuotaStrip(theme, isDark),

          const SizedBox(height: 12),

          if (recordsAsync.isLoading && labReports.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: AppLoader.small()),
            )
          else if (previewReports.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onUploadReport?.call();
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: hairline),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: primary.withValues(
                              alpha: isDark ? 0.14 : 0.10,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.upload_file_rounded,
                            color: primary,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Add your first lab report',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Upload a PDF or photo — AI extracts values automatically.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else ...[
            ...sortedPreviewDates.map((date) {
              final dateRecords = groupedPreview[date]!;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 6, 20, 8),
                    child: Text(
                      DateFormat('MMMM d, yyyy').format(date),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ...List.generate(dateRecords.length, (i) {
                    final isFirst = i == 0;
                    final isLast = i == dateRecords.length - 1;
                    TimelinePosition position = TimelinePosition.middle;
                    if (dateRecords.length == 1) {
                      position = TimelinePosition.standalone;
                    } else if (isFirst) {
                      position = TimelinePosition.start;
                    } else if (isLast) {
                      position = TimelinePosition.end;
                    }

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: ReportTimelineNode(
                        report: dateRecords[i],
                        position: position,
                      ),
                    );
                  }),
                ],
              );
            }),

            if (labReports.length > 3)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _openAllReportsScreen,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: primary.withValues(
                            alpha: isDark ? 0.24 : 0.18,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'View all ${labReports.length} lab reports',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCalmVitalCard({
    required String fullName,
    required String shortName,
    required String defaultUnit,
    required IconData icon,
    required _ParsedTrendsData parsed,
    required ThemeData theme,
    required bool isDark,
  }) {
    final primary = theme.colorScheme.primary;
    final coral = _elevatedCoral(theme);

    String? latestValue;
    DateTime? latestDate;
    bool needsReview = false;
    BiomarkerTrendModel? matched;

    if (fullName == 'Blood Pressure') {
      if (parsed.sysTrend != null && parsed.sysTrend!.dataPoints.isNotEmpty) {
        final sLast = parsed.sysTrend!.dataPoints.reduce(
          (a, b) => a.date.isAfter(b.date) ? a : b,
        );
        latestDate = sLast.date;
        needsReview = sLast.isAbnormal == true;
        if (parsed.diaTrend != null && parsed.diaTrend!.dataPoints.isNotEmpty) {
          final dLast = parsed.diaTrend!.dataPoints.reduce(
            (a, b) => a.date.isAfter(b.date) ? a : b,
          );
          needsReview = needsReview || dLast.isAbnormal == true;
          latestValue = '${sLast.value.toInt()}/${dLast.value.toInt()}';
        } else {
          latestValue = '${sLast.value.toInt()}';
        }
      }
    } else {
      matched = parsed.matchVitalTrend(fullName);
      if (matched != null && matched.dataPoints.isNotEmpty) {
        final last = matched.dataPoints.reduce(
          (a, b) => a.date.isAfter(b.date) ? a : b,
        );
        latestDate = last.date;
        needsReview = last.isAbnormal == true;
        latestValue = _formatCompactNumber(last.value);
      }
    }

    final displayUnit = matched?.unit ?? defaultUnit;
    final hasValue = latestValue != null;

    return Container(
      width: 142,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasValue
              ? primary.withValues(alpha: isDark ? 0.22 : 0.16)
              : theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.09 : 0.07,
                ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openVital(fullName, defaultUnit, parsed),
            splashColor: primary.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: primary, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          shortName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      if (needsReview)
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: coral,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  if (hasValue) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: Text(
                            latestValue,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              letterSpacing: -0.3,
                              color: needsReview
                                  ? coral
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          displayUnit,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (latestDate != null)
                      Text(
                        _formatRelativeDate(latestDate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.68,
                          ),
                        ),
                      ),
                  ] else
                    Row(
                      children: [
                        Icon(Icons.add_rounded, size: 15, color: primary),
                        const SizedBox(width: 4),
                        Text(
                          'Log',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAiQuotaStrip(
    ThemeData theme,
    bool isDark, {
    bool onlyWhenLow = false,
  }) {
    return Consumer(
      builder: (context, ref, _) {
        final q = ref.watch(labAiQuotaProvider).value;
        if (q == null) return const SizedBox.shrink();
        final isZero = q.remaining <= 0;
        final isLow = q.remaining == 1 && q.dailyLimit > 1;
        if (onlyWhenLow && !isZero && !isLow && q.dailyLimit > 0) {
          return const SizedBox.shrink();
        }
        final Color pillColor = isZero || q.dailyLimit <= 0
            ? _elevatedCoral(theme)
            : theme.colorScheme.primary;
        final String label = q.dailyLimit <= 0
            ? 'AI lab extraction is temporarily paused'
            : isZero
            ? 'Daily AI limit reached (0 of ${q.dailyLimit} left) · Resets midnight IST'
            : '${q.remaining} of ${q.dailyLimit} AI lab extractions left today';

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: pillColor.withValues(alpha: isDark ? 0.10 : 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: pillColor.withValues(alpha: 0.22)),
            ),
            child: Row(
              children: [
                Icon(
                  isZero
                      ? Icons.schedule_rounded
                      : Icons.auto_awesome_rounded,
                  size: 14,
                  color: pillColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: pillColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section Heading Row
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeadingRow extends StatelessWidget {
  final String title;
  final int? count;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SectionHeadingRow({
    required this.title,
    this.count,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 17.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 7),
            Text(
              '$count',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const Spacer(),
          if (actionLabel != null && onAction != null)
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onAction!();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 18, color: primary),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 1. Calm Health Pulse Ring Card (Warm Gold + Obsidian — ZERO Red Wall)
// ─────────────────────────────────────────────────────────────────────────────

class _HealthRingCard extends StatelessWidget {
  final bool isDark;
  final int totalTracked;
  final int reportCount;
  final int reviewCount;
  final DateTime? lastUpdatedDate;
  final VoidCallback? onTapReview;

  const _HealthRingCard({
    required this.isDark,
    required this.totalTracked,
    required this.reportCount,
    required this.reviewCount,
    required this.lastUpdatedDate,
    this.onTapReview,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;
    final coral = _elevatedCoral(theme);

    final int inRange = (totalTracked - reviewCount).clamp(0, totalTracked);
    final double ratio = totalTracked > 0 ? (inRange / totalTracked) : 1.0;
    final double elevatedRatio =
        totalTracked > 0 ? (reviewCount.clamp(0, totalTracked) / totalTracked) : 0.0;
    final String? updatedLabel =
        lastUpdatedDate != null ? _formatRelativeDate(lastUpdatedDate!) : null;

    final Color gradientStart = Color.alphaBlend(
      primary.withValues(alpha: isDark ? 0.11 : 0.065),
      surface,
    );
    final Color gradientEnd = Color.alphaBlend(
      primary.withValues(alpha: isDark ? 0.02 : 0.01),
      surface,
    );

    final String headline = totalTracked == 0
        ? 'Your Records Are Safe'
        : reviewCount == 0
        ? 'All $totalTracked metrics in range'
        : '$inRange of $totalTracked in range';

    final String meta = totalTracked == 0
        ? '$reportCount saved ${reportCount == 1 ? 'record' : 'records'}'
        : '${updatedLabel != null ? 'Updated $updatedLabel · ' : ''}$reportCount ${reportCount == 1 ? 'report' : 'reports'}';

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [gradientStart, gradientEnd],
        ),
        border: Border.all(
          color: primary.withValues(alpha: isDark ? 0.22 : 0.16),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Row(
        children: [
          // Minimal Circular Progress Ring (Warm Gold + subtle coral sliver for elevated)
          SizedBox(
            width: 72,
            height: 72,
            child: CustomPaint(
              painter: _HealthRingPainter(
                progress: ratio,
                elevatedRatio: elevatedRatio,
                trackColor: theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.09 : 0.08,
                ),
                progressColor: primary,
                elevatedColor: coral,
                strokeWidth: 5.5,
              ),
              child: Center(
                child: totalTracked == 0
                    ? Icon(Icons.shield_outlined, color: primary, size: 26)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$inRange',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                              height: 1.0,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'of $totalTracked',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    letterSpacing: -0.3,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  meta,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 10),
                if (reviewCount > 0 && onTapReview != null)
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onTapReview,
                      borderRadius: BorderRadius.circular(100),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: coral.withValues(alpha: isDark ? 0.13 : 0.09),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: coral,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              '$reviewCount to review',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: coral,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 15,
                              color: coral,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (totalTracked > 0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 14,
                        color: primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Looking steady',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    'Upload labs to track biomarkers',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HealthRingPainter extends CustomPainter {
  final double progress;
  final double elevatedRatio;
  final Color trackColor;
  final Color progressColor;
  final Color elevatedColor;
  final double strokeWidth;

  _HealthRingPainter({
    required this.progress,
    required this.elevatedRatio,
    required this.trackColor,
    required this.progressColor,
    required this.elevatedColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    final clampedProgress = progress.clamp(0.0, 1.0);
    final clampedElevated = elevatedRatio.clamp(0.0, 1.0);
    final bool hasBoth = clampedProgress > 0 && clampedElevated > 0;
    final double gap = hasBoth ? 0.14 : 0.0;

    if (clampedProgress > 0) {
      final sweepPaint = Paint()
        ..color = progressColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      final sweep = (2 * math.pi * clampedProgress - gap).clamp(
        0.04,
        2 * math.pi,
      );
      canvas.drawArc(rect, -math.pi / 2 + gap / 2, sweep, false, sweepPaint);
    }

    if (clampedElevated > 0) {
      final elevatedPaint = Paint()
        ..color = elevatedColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      final elevatedStart =
          -math.pi / 2 + (2 * math.pi * clampedProgress) + gap / 2;
      final elevatedSweep = (2 * math.pi * clampedElevated - gap).clamp(
        0.06,
        2 * math.pi,
      );
      canvas.drawArc(rect, elevatedStart, elevatedSweep, false, elevatedPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HealthRingPainter old) {
    return old.progress != progress ||
        old.elevatedRatio != elevatedRatio ||
        old.trackColor != trackColor ||
        old.progressColor != progressColor ||
        old.elevatedColor != elevatedColor;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. Minimal 3-Column Category Tile (1-word label, calm icon, optional amber dot)
// ─────────────────────────────────────────────────────────────────────────────

class _CategoryMinimalTile extends StatelessWidget {
  final _CategoryTileInfo item;
  final bool isDark;
  final VoidCallback onTap;

  const _CategoryMinimalTile({
    required this.item,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final coral = _elevatedCoral(theme);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: hairline),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(item.icon, size: 18, color: primary),
                  ),
                  if (item.hasReview)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: coral,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.surface,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${item.count} ${item.count == 1 ? 'metric' : 'metrics'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. Compact Pinned Chart Card (Horizontal rail on Main Page)
// ─────────────────────────────────────────────────────────────────────────────

class _CompactPinnedCard extends StatelessWidget {
  final BiomarkerTrendModel trend;
  final BiomarkerTrendModel? secondaryTrend;
  final VoidCallback onTap;

  const _CompactPinnedCard({
    required this.trend,
    required this.secondaryTrend,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = _elevatedCoral(theme);

    final dataPoints = List<TrendDataPoint>.from(trend.dataPoints)
      ..sort((a, b) => a.date.compareTo(b.date));
    if (dataPoints.isEmpty) return const SizedBox.shrink();

    final latest = dataPoints.last;
    final needsReview = latest.isAbnormal == true;
    final name = secondaryTrend != null ? 'Blood Pressure' : trend.name;

    String displayValue = _formatCompactNumber(latest.value);
    if (secondaryTrend != null) {
      final secData = List<TrendDataPoint>.from(secondaryTrend!.dataPoints)
        ..sort((a, b) => a.date.compareTo(b.date));
      if (secData.isNotEmpty) {
        displayValue = '${latest.value.toInt()}/${secData.last.value.toInt()}';
      }
    }

    return Container(
      width: 224,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: primary.withValues(alpha: isDark ? 0.22 : 0.16),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (needsReview) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: coral,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.star_rounded, size: 15, color: primary),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        displayValue,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          letterSpacing: -0.4,
                          color: needsReview
                              ? coral
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (trend.unit != null) ...[
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            trend.unit!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 46,
                    width: double.infinity,
                    child: _TrendSparkline(
                      dataPoints: dataPoints,
                      isElevated: needsReview,
                      isExpanded: false,
                      showGradient: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Dedicated All Lab Reports Screen (Full Timelined Reports + Search & Filters)
// ─────────────────────────────────────────────────────────────────────────────

class _AllReportsScreen extends ConsumerStatefulWidget {
  final VoidCallback? onUploadReport;

  const _AllReportsScreen({this.onUploadReport});

  @override
  ConsumerState<_AllReportsScreen> createState() => _AllReportsScreenState();
}

class _AllReportsScreenState extends ConsumerState<_AllReportsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  String _query = '';
  String _filter = 'all'; // 'all', 'report', 'prescription'

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.hasClients &&
        _scrollCtrl.position.pixels >=
            _scrollCtrl.position.maxScrollExtent - 240) {
      ref.read(medicalRecordsProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final recordsAsync = ref.watch(medicalRecordsProvider);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final notifier = ref.read(medicalRecordsProvider.notifier);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Lab Reports',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      floatingActionButton: widget.onUploadReport != null
          ? AppGradientFab(
              onPressed: () => widget.onUploadReport?.call(),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Add Report',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: recordsAsync.when(
        loading: () => const Center(child: AppLoader()),
        error: (_, __) => Center(
          child: Text(
            'Could not load reports right now.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        data: (records) {
          final q = _query.toLowerCase();
          final filtered = records.where((r) {
            if (_isStandaloneVitalRecord(r)) return false;
            if (_filter != 'all' && r.category != _filter) return false;
            if (q.isEmpty) return true;
            final dateStr = DateFormat('MMMM d, yyyy').format(r.encounterDate);
            final haystack = [
              r.category,
              r.notes ?? '',
              dateStr,
              ...r.reportTypes,
              ...r.files.map((f) => f.fileName),
              ...r.biomarkers.map(
                (b) => '${b.rawName} ${b.aiPredictedStandardName ?? ''}',
              ),
            ].join(' ').toLowerCase();
            return haystack.contains(q);
          }).toList();

          final grouped = <DateTime, List<MedicalRecord>>{};
          for (final r in filtered) {
            final d = DateTime(
              r.encounterDate.year,
              r.encounterDate.month,
              r.encounterDate.day,
            );
            grouped.putIfAbsent(d, () => []).add(r);
          }
          final sortedDates = grouped.keys.toList()
            ..sort((a, b) => b.compareTo(a));

          return RefreshIndicator(
            color: primary,
            backgroundColor: theme.colorScheme.surface,
            onRefresh: () async {
              ref.invalidate(medicalRecordsProvider);
              ref.invalidate(biomarkerTrendsProvider);
            },
            child: ListView(
              controller: _scrollCtrl,
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.only(top: 6, bottom: 112),
              children: [
                if (AiAccessService.biomarkerMode != AiFeatureMode.disabled)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Consumer(
                      builder: (ctx, ref, _) {
                        final q = ref.watch(labAiQuotaProvider).value;
                        if (q == null) return const SizedBox.shrink();
                        final isDark = theme.brightness == Brightness.dark;
                        final isZero = q.remaining <= 0 || q.dailyLimit <= 0;
                        final Color pillColor = isZero
                            ? _elevatedCoral(theme)
                            : theme.colorScheme.primary;
                        final String label = q.dailyLimit <= 0
                            ? 'AI lab extraction is temporarily paused'
                            : isZero
                            ? 'Daily AI limit reached (0 of ${q.dailyLimit} left) · Resets midnight IST'
                            : '${q.remaining} of ${q.dailyLimit} AI lab extractions left today';
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: pillColor.withValues(
                                alpha: isDark ? 0.10 : 0.07,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: pillColor.withValues(alpha: 0.22),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isZero
                                      ? Icons.schedule_rounded
                                      : Icons.auto_awesome_rounded,
                                  size: 14,
                                  color: pillColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    label,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: pillColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _VaultSearchField(
                    controller: _searchCtrl,
                    query: _query,
                    hint: 'Search reports, labs, dates...',
                    onChanged: (v) => setState(() => _query = v.trim()),
                    onClear: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: Row(
                    children: [
                      _ReportFilterChip(
                        label: 'All',
                        selected: _filter == 'all',
                        onTap: () => setState(() => _filter = 'all'),
                      ),
                      const SizedBox(width: 8),
                      _ReportFilterChip(
                        label: 'Reports',
                        selected: _filter == 'report',
                        onTap: () => setState(() => _filter = 'report'),
                      ),
                      const SizedBox(width: 8),
                      _ReportFilterChip(
                        label: 'Prescriptions',
                        selected: _filter == 'prescription',
                        onTap: () => setState(() => _filter = 'prescription'),
                      ),
                    ],
                  ),
                ),
                if (sortedDates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 48,
                    ),
                    child: Center(
                      child: Text(
                        'No matching reports found.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else
                  ...sortedDates.map((date) {
                    final dateRecords = List<MedicalRecord>.from(grouped[date]!)
                      ..sort((a, b) {
                        final cmp = b.encounterDate.compareTo(a.encounterDate);
                        if (cmp != 0) return cmp;
                        return b.createdAt.compareTo(a.createdAt);
                      });
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 6, 20, 8),
                          child: Text(
                            DateFormat('MMMM d, yyyy').format(date),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        ...List.generate(dateRecords.length, (i) {
                          final isFirst = i == 0;
                          final isLast = i == dateRecords.length - 1;
                          TimelinePosition position = TimelinePosition.middle;
                          if (dateRecords.length == 1) {
                            position = TimelinePosition.standalone;
                          } else if (isFirst) {
                            position = TimelinePosition.start;
                          } else if (isLast) {
                            position = TimelinePosition.end;
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: ReportTimelineNode(
                              report: dateRecords[i],
                              position: position,
                            ),
                          );
                        }),
                      ],
                    );
                  }),
                if (notifier.isLoadingMore)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: AppLoader.small()),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Dedicated Lab Trends Screen (Calm Obsidian + Gold + Soft Amber)
// ─────────────────────────────────────────────────────────────────────────────

class _LabTrendsScreen extends ConsumerStatefulWidget {
  final String initialCategory;

  const _LabTrendsScreen({this.initialCategory = 'All'});

  @override
  ConsumerState<_LabTrendsScreen> createState() => _LabTrendsScreenState();
}

class _LabTrendsScreenState extends ConsumerState<_LabTrendsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<String> _pinnedMetrics = [];
  String _query = '';
  late String _selectedCategory;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _loadPinned();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPinned() async {
    final prefs = await SharedPreferences.getInstance();
    final key = pinnedMetricsPrefsKey(
      ref.read(activeVaultContextProvider)?.ownerUserId,
    );
    if (!mounted) return;
    setState(() {
      _pinnedMetrics = prefs.getStringList(key) ?? [];
    });
  }

  Future<void> _openDetail(
    BiomarkerTrendModel trend,
    BiomarkerTrendModel? secondary,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            MetricDetailScreen(trend: trend, secondaryTrend: secondary),
      ),
    );
    _loadPinned();
  }

  bool _hasReview(List<Map<String, BiomarkerTrendModel?>> bundles) {
    for (final b in bundles) {
      final p = b['primary'];
      if (p != null && p.dataPoints.isNotEmpty) {
        final latest = p.dataPoints.reduce(
          (a, b) => a.date.isAfter(b.date) ? a : b,
        );
        if (latest.isAbnormal == true) return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final trendsAsync = ref.watch(biomarkerTrendsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = _elevatedCoral(theme);

    final trends = trendsAsync.value ?? const <BiomarkerTrendModel>[];
    final parsed = _ParsedTrendsData.from(trends);

    final pinned = <Map<String, BiomarkerTrendModel?>>[];
    final labBundles = <Map<String, BiomarkerTrendModel?>>[];
    final categories = <String, List<Map<String, BiomarkerTrendModel?>>>{
      for (final c in _kAllCategories) c: [],
    };

    for (final bundle in parsed.allBundles) {
      final p = bundle['primary']!;
      final name = bundle['secondary'] != null ? 'Blood Pressure' : p.name;
      if (_pinnedMetrics.contains(name)) {
        pinned.add(bundle);
      }
      if (_isQuickVitalBiomarker(name)) continue;
      labBundles.add(bundle);
      final cat = _categoryForBiomarker(name);
      categories.putIfAbsent(cat, () => []).add(bundle);
    }

    final activeCategories = categories.keys
        .where((k) => categories[k]!.isNotEmpty)
        .toList()
      ..sort((a, b) {
        if (a == 'Other Biomarkers') return 1;
        if (b == 'Other Biomarkers') return -1;
        final cmp = categories[b]!.length.compareTo(categories[a]!.length);
        return cmp != 0 ? cmp : a.compareTo(b);
      });

    final effectiveCategory =
        _selectedCategory == 'All' ||
            activeCategories.contains(_selectedCategory)
        ? _selectedCategory
        : 'All';

    final q = _query.toLowerCase();
    final isSearching = q.isNotEmpty;

    final visibleBundles = (isSearching
            ? parsed.allBundles.where((b) {
                final p = b['primary']!;
                final name =
                    b['secondary'] != null ? 'Blood Pressure' : p.name;
                return name.toLowerCase().contains(q) ||
                    _categoryForBiomarker(name).toLowerCase().contains(q);
              })
            : (effectiveCategory == 'All'
                  ? labBundles
                  : (categories[effectiveCategory] ??
                        const <Map<String, BiomarkerTrendModel?>>[])))
        .where((b) => (b['primary']?.dataPoints.isNotEmpty ?? false))
        .toList()
      ..sort((a, b) {
        final aLatest = a['primary']!.dataPoints.reduce(
          (x, y) => x.date.isAfter(y.date) ? x : y,
        );
        final bLatest = b['primary']!.dataPoints.reduce(
          (x, y) => x.date.isAfter(y.date) ? x : y,
        );
        final dayA = DateTime(
          aLatest.date.year,
          aLatest.date.month,
          aLatest.date.day,
        );
        final dayB = DateTime(
          bLatest.date.year,
          bLatest.date.month,
          bLatest.date.day,
        );
        final dateCmp = dayB.compareTo(dayA);
        if (dateCmp != 0) return dateCmp;
        final aAbn = aLatest.isAbnormal == true ? 1 : 0;
        final bAbn = bLatest.isAbnormal == true ? 1 : 0;
        if (aAbn != bAbn) return bAbn.compareTo(aAbn);
        return a['primary']!.name.compareTo(b['primary']!.name);
      });

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Biomarkers',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (parsed.concerning.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _presentReviewSheet(
                      context: context,
                      concerning: parsed.concerning,
                      theme: theme,
                      onOpenMetric: (t) => _openDetail(t, null),
                    ),
                    borderRadius: BorderRadius.circular(100),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: coral.withValues(alpha: isDark ? 0.14 : 0.10),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: coral,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${parsed.concerning.length} to review',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: coral,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: trendsAsync.isLoading && !trendsAsync.hasValue
          ? const Center(child: AppLoader())
          : parsed.totalTrackedCount == 0
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.14 : 0.09),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.insights_rounded,
                        color: primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No biomarker trends yet',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Upload a lab report or log a vital in your Medical Vault to track trends over time.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              color: primary,
              backgroundColor: theme.colorScheme.surface,
              onRefresh: () async {
                await _loadPinned();
                ref.invalidate(biomarkerTrendsProvider);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.only(top: 6, bottom: 48),
                children: [
                  if (parsed.totalTrackedCount >= 4) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                      child: _VaultSearchField(
                        controller: _searchCtrl,
                        query: _query,
                        hint: 'Search biomarkers...',
                        onChanged: (v) => setState(() => _query = v.trim()),
                        onClear: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
                    ),
                  ],

                  if (!isSearching && activeCategories.length >= 2) ...[
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        children: [
                          _CategoryPill(
                            label: 'All',
                            count: labBundles.length,
                            isSelected: effectiveCategory == 'All',
                            hasReview: false,
                            onTap: () =>
                                setState(() => _selectedCategory = 'All'),
                          ),
                          ...activeCategories.map((cat) {
                            final list = categories[cat]!;
                            return _CategoryPill(
                              label: _pillCategoryName(cat),
                              count: list.length,
                              isSelected: effectiveCategory == cat,
                              hasReview: _hasReview(list),
                              onTap: () =>
                                  setState(() => _selectedCategory = cat),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (!isSearching &&
                      effectiveCategory == 'All' &&
                      pinned.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'Pinned',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 150,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: pinned.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final b = pinned[index];
                          return _CompactPinnedCard(
                            trend: b['primary']!,
                            secondaryTrend: b['secondary'],
                            onTap: () =>
                                _openDetail(b['primary']!, b['secondary']),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'All Biomarkers',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  if (visibleBundles.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 40,
                      ),
                      child: Center(
                        child: Text(
                          'No biomarkers matching "$_query"',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    ...visibleBundles.map(
                      (b) => Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: _MetricTrendCard(
                          trend: b['primary']!,
                          secondaryTrend: b['secondary'],
                          onTap: () =>
                              _openDetail(b['primary']!, b['secondary']),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Calm Metric Card & Warm-Gold Sparkline (ZERO Red Borders or Red Graph Lines)
// ─────────────────────────────────────────────────────────────────────────────

class _MetricTrendCard extends StatelessWidget {
  final BiomarkerTrendModel trend;
  final BiomarkerTrendModel? secondaryTrend;
  final VoidCallback onTap;

  const _MetricTrendCard({
    required this.trend,
    required this.secondaryTrend,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = _elevatedCoral(theme);

    final dataPoints = List<TrendDataPoint>.from(trend.dataPoints)
      ..sort((a, b) => a.date.compareTo(b.date));
    if (dataPoints.isEmpty) return const SizedBox.shrink();

    final latest = dataPoints.last;
    final needsReview = latest.isAbnormal == true;
    final name = secondaryTrend != null ? 'Blood Pressure' : trend.name;

    String displayValue = _formatCompactNumber(latest.value);
    if (secondaryTrend != null) {
      final secData = List<TrendDataPoint>.from(secondaryTrend!.dataPoints)
        ..sort((a, b) => a.date.compareTo(b.date));
      if (secData.isNotEmpty) {
        displayValue = '${latest.value.toInt()}/${secData.last.value.toInt()}';
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(
            alpha: isDark ? 0.09 : 0.07,
          ),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _categoryIcon(_categoryForBiomarker(name)),
                    color: primary,
                    size: 17,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (needsReview) ...[
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: coral,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            displayValue,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: needsReview
                                  ? coral
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                          if (trend.unit != null) ...[
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                trend.unit!.trim(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 10.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 34,
                    child: _TrendSparkline(
                      dataPoints: dataPoints,
                      isElevated: needsReview,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrendSparkline extends StatelessWidget {
  final List<TrendDataPoint> dataPoints;
  final bool isElevated;
  final bool isExpanded;
  final bool showGradient;

  const _TrendSparkline({
    required this.dataPoints,
    this.isElevated = false,
    this.isExpanded = false,
    this.showGradient = false,
  });

  @override
  Widget build(BuildContext context) {
    if (dataPoints.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final coral = _elevatedCoral(theme);
    final Color lineColor = isElevated ? coral : primary;

    double minY = dataPoints.first.value;
    double maxY = dataPoints.first.value;
    for (final p in dataPoints) {
      if (p.value < minY) minY = p.value;
      if (p.value > maxY) maxY = p.value;
    }

    final isDark = theme.brightness == Brightness.dark;
    final Color rangeAccent = isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF10B981);

    double? rLow;
    double? rHigh;
    for (final p in dataPoints.reversed) {
      if (rLow == null && p.rangeLow != null) rLow = p.rangeLow;
      if (rHigh == null && p.rangeHigh != null) rHigh = p.rangeHigh;
      if (rLow != null && rHigh != null) break;
    }

    final bool showRange = isExpanded || showGradient;
    if (showRange) {
      if (rLow != null && rLow < minY) minY = rLow;
      if (rHigh != null && rHigh > maxY) maxY = rHigh;
    }

    final padding = (maxY - minY) * 0.18;
    minY = minY - padding;
    maxY = maxY + padding;
    if (minY == maxY) {
      minY -= 1;
      maxY += 1;
    }

    final sparkHorizontalLines = <HorizontalLine>[
      if (showRange && rHigh != null)
        HorizontalLine(
          y: rHigh,
          color: rangeAccent.withValues(alpha: isDark ? 0.50 : 0.55),
          strokeWidth: 0.9,
          dashArray: [3, 3],
        ),
      if (showRange && rLow != null)
        HorizontalLine(
          y: rLow,
          color: rangeAccent.withValues(alpha: isDark ? 0.50 : 0.55),
          strokeWidth: 0.9,
          dashArray: [3, 3],
        ),
    ];

    final spots = dataPoints
        .map((p) => FlSpot(p.date.millisecondsSinceEpoch.toDouble(), p.value))
        .toList();

    final double xSpan =
        (dataPoints.last.date.millisecondsSinceEpoch -
                dataPoints.first.date.millisecondsSinceEpoch)
            .toDouble();
    final double bottomInterval = xSpan > 0
        ? (xSpan / (dataPoints.length > 3 ? 3 : dataPoints.length).toDouble())
        : 86400000.0;
    final double horizontalInterval =
        (maxY - minY).abs() > 0 ? (maxY - minY).abs() / 2 : 1.0;

    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        minX: xSpan == 0
            ? dataPoints.first.date.millisecondsSinceEpoch.toDouble() - 86400000
            : dataPoints.first.date.millisecondsSinceEpoch.toDouble(),
        maxX: xSpan == 0
            ? dataPoints.last.date.millisecondsSinceEpoch.toDouble() + 86400000
            : dataPoints.last.date.millisecondsSinceEpoch.toDouble(),
        rangeAnnotations: RangeAnnotations(
          horizontalRangeAnnotations:
              (showRange && rLow != null && rHigh != null && rHigh > rLow)
              ? [
                  HorizontalRangeAnnotation(
                    y1: rLow,
                    y2: rHigh,
                    color: rangeAccent.withValues(alpha: isDark ? 0.13 : 0.11),
                  ),
                ]
              : const [],
        ),
        extraLinesData: ExtraLinesData(
          extraLinesOnTop: false,
          horizontalLines: sparkHorizontalLines,
        ),
        gridData: FlGridData(
          show: isExpanded,
          drawVerticalLine: false,
          horizontalInterval: horizontalInterval,
          getDrawingHorizontalLine: (value) => FlLine(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.08),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
        ),
        titlesData: FlTitlesData(
          show: isExpanded,
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: bottomInterval,
              getTitlesWidget: (value, meta) {
                if (value == meta.min || value == meta.max) {
                  return const SizedBox.shrink();
                }
                final date = DateTime.fromMillisecondsSinceEpoch(value.toInt());
                return Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    DateFormat('MMM d').format(date),
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.7,
                      ),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: const LineTouchData(enabled: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: lineColor,
            barWidth: isExpanded ? 2.4 : 2.0,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: isExpanded || dataPoints.length == 1 || isElevated,
              checkToShowDot: (spot, barData) {
                if (isExpanded || dataPoints.length == 1) return true;
                final idx = barData.spots.indexOf(spot);
                return idx >= 0 &&
                    idx < dataPoints.length &&
                    dataPoints[idx].isAbnormal == true;
              },
              getDotPainter: (spot, percent, barData, index) {
                final p = dataPoints[index];
                final isFlagged = p.isAbnormal == true;
                return FlDotCirclePainter(
                  radius: isExpanded ? 3.8 : 3.0,
                  color: isFlagged ? coral : primary,
                  strokeWidth: 0,
                  strokeColor: Colors.transparent,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: isExpanded || showGradient,
              gradient: LinearGradient(
                colors: [
                  lineColor.withValues(alpha: isElevated ? 0.16 : 0.22),
                  lineColor.withValues(alpha: 0.0),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Calm "To Review" Sheet (Soft Amber — Zero Alarm Red)
// ─────────────────────────────────────────────────────────────────────────────

void _presentReviewSheet({
  required BuildContext context,
  required List<BiomarkerTrendModel> concerning,
  required ThemeData theme,
  required ValueChanged<BiomarkerTrendModel> onOpenMetric,
}) {
  HapticFeedback.selectionClick();
  final isDark = theme.brightness == Brightness.dark;
  final coral = _elevatedCoral(theme);
  final hairline = theme.colorScheme.onSurface.withValues(
    alpha: isDark ? 0.10 : 0.08,
  );

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: hairline)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: coral.withValues(alpha: isDark ? 0.14 : 0.10),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.visibility_outlined,
                          color: coral,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Metrics to Review',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Outside reference range in recent labs',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: hairline),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    itemCount: concerning.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final trend = concerning[index];
                      final latest = trend.dataPoints.reduce(
                        (a, b) => a.date.isAfter(b.date) ? a : b,
                      );
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            Navigator.pop(ctx);
                            onOpenMetric(trend);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? theme.scaffoldBackgroundColor.withValues(
                                      alpha: 0.55,
                                    )
                                  : theme.colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: hairline),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: coral,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        trend.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        DateFormat(
                                          'MMM d, yyyy',
                                        ).format(latest.date),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${_formatCompactNumber(latest.value)} ${trend.unit ?? ''}'
                                      .trim(),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: coral,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Small Shared UI Controls (Search, Pills, FTUX Card)
// ─────────────────────────────────────────────────────────────────────────────

class _VaultSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _VaultSearchField({
    required this.controller,
    required this.query,
    required this.hint,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final active = query.isNotEmpty;

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: active
              ? primary.withValues(alpha: 0.45)
              : theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.11 : 0.08,
                ),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Icon(
            Icons.search_rounded,
            size: 18,
            color: active ? primary : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14.5),
              decoration: InputDecoration(
                hintText: hint,
                border: InputBorder.none,
                isDense: true,
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.65,
                  ),
                  fontSize: 14.5,
                ),
              ),
            ),
          ),
          if (active)
            IconButton(
              onPressed: onClear,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  final String label;
  final int count;
  final bool isSelected;
  final bool hasReview;
  final VoidCallback onTap;

  const _CategoryPill({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.hasReview,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = _elevatedCoral(theme);

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              color: isSelected
                  ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                  : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected
                    ? primary.withValues(alpha: 0.55)
                    : theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.11 : 0.08,
                      ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasReview) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: coral,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isSelected
                        ? primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isSelected
                        ? primary.withValues(alpha: 0.85)
                        : theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.65,
                          ),
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ReportFilterChip({
    required this.label,
    required this.selected,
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
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? primary.withValues(alpha: 0.55)
                  : theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.11 : 0.08,
                    ),
            ),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? primary : theme.colorScheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _VaultFirstTimeGuideCard extends StatelessWidget {
  final bool isDark;
  final VoidCallback onUploadReport;
  final VoidCallback onLogVital;

  const _VaultFirstTimeGuideCard({
    required this.isDark,
    required this.onUploadReport,
    required this.onLogVital,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: primary.withValues(alpha: isDark ? 0.24 : 0.20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'START YOUR VAULT',
            style: theme.textTheme.labelSmall?.copyWith(
              color: primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Two simple ways to begin',
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          _VaultGuideActionRow(
            icon: Icons.upload_file_rounded,
            title: 'Upload a Lab Report or Prescription',
            subtitle: 'PDF or photo · AI extracts biomarkers automatically',
            emphasized: true,
            isDark: isDark,
            onTap: onUploadReport,
          ),
          const SizedBox(height: 10),
          _VaultGuideActionRow(
            icon: Icons.monitor_heart_outlined,
            title: 'Log a Quick Vital',
            subtitle: 'Blood Pressure, Weight, Glucose, or Heart Rate',
            emphasized: false,
            isDark: isDark,
            onTap: onLogVital,
          ),
        ],
      ),
    );
  }
}

class _VaultGuideActionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool emphasized;
  final bool isDark;
  final VoidCallback onTap;

  const _VaultGuideActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.emphasized,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          decoration: BoxDecoration(
            color: emphasized
                ? Color.alphaBlend(
                    primary.withValues(alpha: isDark ? 0.12 : 0.08),
                    theme.colorScheme.surface,
                  )
                : isDark
                ? theme.scaffoldBackgroundColor.withValues(alpha: 0.55)
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: emphasized
                  ? primary.withValues(alpha: isDark ? 0.36 : 0.28)
                  : hairline,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: emphasized
                      ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                      : theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: emphasized
                      ? primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: emphasized
                            ? primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: emphasized
                    ? primary
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrustFeaturePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;

  const _TrustFeaturePill({
    required this.icon,
    required this.label,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(
            alpha: isDark ? 0.10 : 0.08,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}
