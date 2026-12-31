import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../shared/widgets/app_gradient_fab.dart';
import '../../data/models/biomarker_model.dart';
import '../../data/models/medical_vault_models.dart';
import '../../data/repositories/medical_vault_repository.dart';
import '../providers/medical_vault_providers.dart';
import '../providers/trends_provider.dart';
import '../providers/vault_access_provider.dart';
import '../widgets/add_biomarker_bottom_sheet.dart';
import '../widgets/compare_bottom_sheet.dart';
import '../widgets/edit_biomarker_bottom_sheet.dart';

class MetricDetailScreen extends ConsumerStatefulWidget {
  final BiomarkerTrendModel trend;
  final BiomarkerTrendModel? secondaryTrend;

  const MetricDetailScreen({
    super.key,
    required this.trend,
    this.secondaryTrend,
  });

  @override
  ConsumerState<MetricDetailScreen> createState() => _MetricDetailScreenState();
}

class _MetricDetailScreenState extends ConsumerState<MetricDetailScreen> {
  bool _isPinned = false;
  final List<BiomarkerTrendModel> _comparedTrends = [];

  bool get _isDualBP => widget.secondaryTrend != null;

  String get _metricTitle => _isDualBP ? 'Blood Pressure' : widget.trend.name;

  Color _coral(ThemeData theme) => theme.brightness == Brightness.dark
      ? const Color(0xFFE56B6F)
      : const Color(0xFFD1434B);

  String _formatNumber(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(1);
  }

  String _formatRelativeDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d, yyyy').format(date);
  }

  (double?, double?) _extractRefRange(List<TrendDataPoint> points) {
    double? low;
    double? high;
    for (final p in points.reversed) {
      if (low == null && p.rangeLow != null) low = p.rangeLow;
      if (high == null && p.rangeHigh != null) high = p.rangeHigh;
      if (low != null && high != null) break;
    }
    return (low, high);
  }

  String? _formatRefRange(List<TrendDataPoint> points, String? unit) {
    final (low, high) = _extractRefRange(points);
    if (low == null && high == null) return null;
    final u = (unit != null && unit.trim().isNotEmpty) ? ' ${unit.trim()}' : '';
    if (low != null && high != null) {
      return 'Ref: ${_formatNumber(low)} – ${_formatNumber(high)}$u';
    }
    if (high != null) return 'Ref: < ${_formatNumber(high)}$u';
    return 'Ref: > ${_formatNumber(low!)}$u';
  }

  @override
  void initState() {
    super.initState();
    _checkPinned();
  }

  Future<void> _checkPinned() async {
    final prefs = await SharedPreferences.getInstance();
    final key = pinnedMetricsPrefsKey(
      ref.read(activeVaultContextProvider)?.ownerUserId,
    );
    final pinned = prefs.getStringList(key) ?? [];
    if (!mounted) return;
    setState(() {
      _isPinned = pinned.contains(_metricTitle);
    });
  }

  Future<void> _togglePin() async {
    HapticFeedback.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    final key = pinnedMetricsPrefsKey(
      ref.read(activeVaultContextProvider)?.ownerUserId,
    );
    final pinned = prefs.getStringList(key) ?? [];
    if (_isPinned) {
      pinned.remove(_metricTitle);
    } else {
      pinned.add(_metricTitle);
    }
    await prefs.setStringList(key, pinned);
    if (!mounted) return;
    setState(() => _isPinned = !_isPinned);
  }

  /// Resolves the live trend from [biomarkerTrendsProvider] so adding, editing,
  /// or deleting a reading immediately refreshes the hero, chart, and history!
  (BiomarkerTrendModel, BiomarkerTrendModel?) _resolveLiveTrends(
    List<BiomarkerTrendModel>? allTrends,
  ) {
    if (allTrends == null || allTrends.isEmpty) {
      return (widget.trend, widget.secondaryTrend);
    }

    if (_isDualBP) {
      BiomarkerTrendModel? liveSys;
      BiomarkerTrendModel? liveDia;
      for (final t in allTrends) {
        final lower = t.name.toLowerCase();
        if (lower.contains('systolic')) liveSys = t;
        if (lower.contains('diastolic')) liveDia = t;
      }
      return (liveSys ?? widget.trend, liveDia ?? widget.secondaryTrend);
    }

    final targetLower = widget.trend.name.toLowerCase();
    BiomarkerTrendModel? liveMatch;
    for (final t in allTrends) {
      if (t.name.toLowerCase() == targetLower) {
        liveMatch = t;
        break;
      }
    }
    if (liveMatch == null) {
      for (final t in allTrends) {
        if (t.name.toLowerCase().contains(targetLower)) {
          liveMatch = t;
          break;
        }
      }
    }
    return (liveMatch ?? widget.trend, null);
  }

  void _openLogReading(BiomarkerTrendModel livePrimary) {
    HapticFeedback.selectionClick();
    final sortedPts = List<TrendDataPoint>.from(livePrimary.dataPoints)
      ..sort((a, b) => a.date.compareTo(b.date));
    final (existingLow, existingHigh) = _isDualBP
        ? (null, null)
        : _extractRefRange(sortedPts);

    AddBiomarkerBottomSheet.show(
      context,
      (_) {},
      initialName: _metricTitle,
      initialUnit: livePrimary.unit ?? (_isDualBP ? 'mmHg' : null),
      initialRangeLow: existingLow,
      initialRangeHigh: existingHigh,
      lockMetric: true,
      showDatePicker: true,
      onSaveWithDate: (metrics, encounterDate) async {
        final repo = ref.read(medicalVaultRepositoryProvider);
        final newRecord = await repo.uploadReport(
          files: [],
          reportTypes: ['Standalone Metric'],
          encounterDate: encounterDate,
          category: 'standalone_metric',
          notes: 'Quick logged metric',
        );
        await repo.saveBiomarkers(newRecord.id, metrics);
        ref.invalidate(medicalRecordsProvider);
        ref.invalidate(biomarkerTrendsProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Reading saved')),
          );
        }
      },
    );
  }

  void _showCompareSheet(
    BiomarkerTrendModel livePrimary,
    BiomarkerTrendModel? liveSecondary,
  ) {
    HapticFeedback.selectionClick();
    final allTrendsAsync = ref.read(biomarkerTrendsProvider);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return allTrendsAsync.when(
          data: (trends) {
            final available = trends.where((t) {
              if (t.name == livePrimary.name) return false;
              if (liveSecondary != null && t.name == liveSecondary.name) {
                return false;
              }
              if (_comparedTrends.any((c) => c.name == t.name)) return false;
              if (liveSecondary != null &&
                  (t.name.toLowerCase().contains('systolic') ||
                      t.name.toLowerCase().contains('diastolic'))) {
                return false;
              }
              return true;
            }).toList();

            return CompareBottomSheet(
              availableTrends: available,
              onSelect: (t) {
                setState(() => _comparedTrends.add(t));
                Navigator.pop(ctx);
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = _coral(theme);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final isReadOnly = ref.watch(isActiveVaultReadOnlyProvider);
    final allTrends = ref.watch(biomarkerTrendsProvider).value;
    final records = ref.watch(medicalRecordsProvider).value;
    final (livePrimary, liveSecondary) = _resolveLiveTrends(allTrends);

    final dataPoints = List<TrendDataPoint>.from(livePrimary.dataPoints)
      ..sort((a, b) => a.date.compareTo(b.date));
    final secDataPoints = liveSecondary != null
        ? (List<TrendDataPoint>.from(liveSecondary.dataPoints)
            ..sort((a, b) => a.date.compareTo(b.date)))
        : const <TrendDataPoint>[];

    final latest = dataPoints.isNotEmpty ? dataPoints.last : null;
    final latestSec = secDataPoints.isNotEmpty ? secDataPoints.last : null;
    final bool isElevated =
        (latest?.isAbnormal == true) || (latestSec?.isAbnormal == true);

    String displayValue = latest != null ? _formatNumber(latest.value) : '--';
    if (_isDualBP && latest != null) {
      displayValue = latestSec != null
          ? '${latest.value.toInt()}/${latestSec.value.toInt()}'
          : '${latest.value.toInt()}';
    }

    final String? displayUnit =
        livePrimary.unit ?? (_isDualBP ? 'mmHg' : null);
    final String? refRangeLabel = _isDualBP
        ? null
        : _formatRefRange(dataPoints, displayUnit);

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
          _metricTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            tooltip: _isPinned ? 'Unpin from Vault' : 'Pin to Vault',
            icon: Icon(
              _isPinned ? Icons.star_rounded : Icons.star_outline_rounded,
              color: _isPinned
                  ? primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: _togglePin,
          ),
        ],
      ),
      floatingActionButton: isReadOnly
          ? null
          : AppGradientFab(
              onPressed: () => _openLogReading(livePrimary),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Log Reading',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
      body: RefreshIndicator(
        color: primary,
        backgroundColor: theme.colorScheme.surface,
        onRefresh: () async {
          ref.invalidate(biomarkerTrendsProvider);
          ref.invalidate(medicalRecordsProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 112),
          children: [
            // 1. Calm Latest Reading Hero Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: primary.withValues(alpha: isDark ? 0.20 : 0.14),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'LATEST READING',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                      if (latest != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (isElevated ? coral : primary).withValues(
                              alpha: isDark ? 0.14 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isElevated ? coral : primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isElevated ? 'Out of Range' : 'In Range',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isElevated ? coral : primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        displayValue,
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          color: isElevated
                              ? coral
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (displayUnit != null && displayUnit.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          displayUnit,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        latest != null
                            ? 'Updated ${_formatRelativeDate(latest.date)}'
                            : 'No readings logged yet',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (refRangeLabel != null) ...[
                        const Spacer(),
                        Text(
                          refRangeLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // 2. Trend Section
            const SizedBox(height: 26),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Trend',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                ),
                if (dataPoints.length > 1)
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () =>
                          _showCompareSheet(livePrimary, liveSecondary),
                      borderRadius: BorderRadius.circular(100),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: primary.withValues(
                            alpha: isDark ? 0.13 : 0.09,
                          ),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_rounded, size: 15, color: primary),
                            const SizedBox(width: 4),
                            Text(
                              'Compare',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            if (_comparedTrends.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _comparedTrends
                    .map(
                      (t) => Chip(
                        label: Text(
                          t.name,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onDeleted: () {
                          setState(() => _comparedTrends.remove(t));
                        },
                        deleteIcon: const Icon(Icons.close_rounded, size: 15),
                        backgroundColor: theme.colorScheme.surface,
                        side: BorderSide(color: hairline),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],

            const SizedBox(height: 12),

            if (dataPoints.length > 1)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 18, 18, 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: hairline),
                ),
                child: _buildStackedCharts(theme, livePrimary, liveSecondary),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: hairline),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.show_chart_rounded,
                        size: 19,
                        color: primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dataPoints.isEmpty
                                ? 'Start tracking $_metricTitle'
                                : 'One more reading unlocks your chart',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dataPoints.isEmpty
                                ? 'Tap Log Reading below to add your first entry.'
                                : 'Add another reading over time to see how your values trend.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // 3. History Section
            const SizedBox(height: 26),
            Row(
              children: [
                Text(
                  'History',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                ),
                if (dataPoints.isNotEmpty) ...[
                  const SizedBox(width: 7),
                  Text(
                    '${dataPoints.length}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),

            if (dataPoints.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: hairline),
                ),
                child: Text(
                  'No readings recorded yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ...dataPoints.reversed.map(
                (dp) => _buildHistoryItem(
                  context: context,
                  theme: theme,
                  dp: dp,
                  livePrimary: livePrimary,
                  liveSecondary: liveSecondary,
                  records: records,
                  totalCount: dataPoints.length,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStackedCharts(
    ThemeData theme,
    BiomarkerTrendModel livePrimary,
    BiomarkerTrendModel? liveSecondary,
  ) {
    final List<BiomarkerTrendModel> allPlottedTrends = [livePrimary];
    if (liveSecondary != null) {
      allPlottedTrends.add(liveSecondary);
    }
    allPlottedTrends.addAll(_comparedTrends);

    double overallMinX = double.infinity;
    double overallMaxX = double.negativeInfinity;

    for (final t in allPlottedTrends) {
      if (t.dataPoints.isEmpty) continue;
      final pts = List<TrendDataPoint>.from(t.dataPoints)
        ..sort((a, b) => a.date.compareTo(b.date));
      final firstMs = pts.first.date.millisecondsSinceEpoch.toDouble();
      final lastMs = pts.last.date.millisecondsSinceEpoch.toDouble();
      if (firstMs < overallMinX) overallMinX = firstMs;
      if (lastMs > overallMaxX) overallMaxX = lastMs;
    }

    if (overallMinX >= overallMaxX) {
      overallMinX -= 86400000;
      overallMaxX += 86400000;
    }

    final List<Widget> charts = [
      _buildSingleChart(
        title: _metricTitle,
        trends: liveSecondary != null
            ? [livePrimary, liveSecondary]
            : [livePrimary],
        theme: theme,
        colorIndex: 0,
        minX: overallMinX,
        maxX: overallMaxX,
        showXAxis: _comparedTrends.isEmpty,
      ),
    ];

    for (int i = 0; i < _comparedTrends.length; i++) {
      charts.add(const SizedBox(height: 24));
      charts.add(
        _buildSingleChart(
          title: _comparedTrends[i].name,
          trends: [_comparedTrends[i]],
          theme: theme,
          colorIndex: i + 2,
          minX: overallMinX,
          maxX: overallMaxX,
          showXAxis: i == _comparedTrends.length - 1,
        ),
      );
    }

    return Column(children: charts);
  }

  Widget _buildSingleChart({
    required String title,
    required List<BiomarkerTrendModel> trends,
    required ThemeData theme,
    required int colorIndex,
    required double minX,
    required double maxX,
    required bool showXAxis,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final coral = _coral(theme);
    final Color rangeAccent = isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF10B981);

    double tMin = double.infinity;
    double tMax = double.negativeInfinity;
    final barDataList = <LineChartBarData>[];

    double? refLow;
    double? refHigh;

    for (int i = 0; i < trends.length; i++) {
      final pts = List<TrendDataPoint>.from(trends[i].dataPoints)
        ..sort((a, b) => a.date.compareTo(b.date));
      for (final p in pts) {
        if (p.value < tMin) tMin = p.value;
        if (p.value > tMax) tMax = p.value;
      }

      if (i == 0) {
        final (low, high) = _extractRefRange(pts);
        refLow = low;
        refHigh = high;
        if (refLow != null && refLow < tMin) tMin = refLow;
        if (refHigh != null && refHigh > tMax) tMax = refHigh;
      }

      final latestElevated = pts.isNotEmpty && pts.last.isAbnormal == true;
      final color = colorIndex == 0
          ? (i == 0
                ? (latestElevated ? coral : theme.colorScheme.primary)
                : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7))
          : Colors.primaries[(colorIndex + i) % Colors.primaries.length];

      final spots = pts
          .map((p) => FlSpot(p.date.millisecondsSinceEpoch.toDouble(), p.value))
          .toList();

      barDataList.add(
        LineChartBarData(
          spots: spots,
          isCurved: true,
          color: color,
          barWidth: 2.8,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, percent, barData, index) {
              final isPtAbnormal =
                  index >= 0 &&
                  index < pts.length &&
                  pts[index].isAbnormal == true;
              final dotColor = (colorIndex == 0 && i == 0)
                  ? (isPtAbnormal ? coral : theme.colorScheme.primary)
                  : color;
              return FlDotCirclePainter(
                radius: isPtAbnormal ? 4.6 : 3.6,
                color: dotColor,
                strokeWidth: isPtAbnormal ? 1.5 : 0,
                strokeColor: theme.colorScheme.surface,
              );
            },
          ),
          belowBarData: i == 0
              ? BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    colors: [
                      color.withValues(alpha: latestElevated ? 0.14 : 0.18),
                      color.withValues(alpha: 0.0),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                )
              : null,
        ),
      );
    }

    if (tMin == double.infinity) return const SizedBox.shrink();

    final double rawSpan = (tMax - tMin).abs();
    final double padding = rawSpan > 0 ? rawSpan * 0.24 : 10.0;
    tMin -= padding;
    tMax += padding;
    if (tMin >= tMax) {
      tMin -= 10;
      tMax += 10;
    }

    final xSpan = (maxX - minX).abs();
    final double bottomInterval = xSpan > 0 ? xSpan / 2 : 86400000.0;
    final double yInterval = (tMax - tMin).abs() > 0 ? (tMax - tMin) / 3 : 1.0;

    final bool hasAnyRange = refLow != null || refHigh != null;

    final horizontalLines = <HorizontalLine>[
      if (refHigh != null)
        HorizontalLine(
          y: refHigh,
          color: rangeAccent.withValues(alpha: isDark ? 0.72 : 0.78),
          strokeWidth: 1.2,
          dashArray: [5, 4],
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.topRight,
            padding: const EdgeInsets.only(right: 4, bottom: 2),
            style: TextStyle(
              color: rangeAccent.withValues(alpha: isDark ? 0.92 : 0.95),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
            labelResolver: (line) => 'Max ${_formatNumber(line.y)}',
          ),
        ),
      if (refLow != null)
        HorizontalLine(
          y: refLow,
          color: rangeAccent.withValues(alpha: isDark ? 0.72 : 0.78),
          strokeWidth: 1.2,
          dashArray: [5, 4],
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.bottomRight,
            padding: const EdgeInsets.only(right: 4, top: 2),
            style: TextStyle(
              color: rangeAccent.withValues(alpha: isDark ? 0.92 : 0.95),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
            labelResolver: (line) => 'Min ${_formatNumber(line.y)}',
          ),
        ),
    ];

    final String? unitStr =
        trends.first.unit != null && trends.first.unit!.trim().isNotEmpty
        ? ' ${trends.first.unit!.trim()}'
        : '';
    String? rangeSummary;
    if (refLow != null && refHigh != null) {
      rangeSummary =
          'Normal range: ${_formatNumber(refLow)} – ${_formatNumber(refHigh)}$unitStr';
    } else if (refHigh != null) {
      rangeSummary = 'Normal: < ${_formatNumber(refHigh)}$unitStr';
    } else if (refLow != null) {
      rangeSummary = 'Normal: > ${_formatNumber(refLow)}$unitStr';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (colorIndex != 0) ...[
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.primaries[colorIndex % Colors.primaries.length],
              ),
            ),
          ),
        ],
        if (hasAnyRange || trends.length > 1)
          Padding(
            padding: const EdgeInsets.only(left: 8, right: 4, bottom: 12),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (trends.length > 1) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: barDataList.first.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Systolic',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: barDataList[1].color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Diastolic',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
                if (rangeSummary != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: rangeAccent.withValues(
                            alpha: isDark ? 0.24 : 0.20,
                          ),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: rangeAccent.withValues(alpha: 0.75),
                            width: 1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        rangeSummary,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: rangeAccent.withValues(
                            alpha: isDark ? 0.90 : 0.95,
                          ),
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          )
        else if (colorIndex == 0 && trends.length == 1)
          Padding(
            padding: const EdgeInsets.only(left: 8, right: 4, bottom: 10),
            child: Text(
              'No normal range saved yet · edit a reading to add min/max',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.65,
                ),
                fontSize: 11,
              ),
            ),
          ),
        SizedBox(
          height: 204,
          child: LineChart(
            LineChartData(
              minY: tMin,
              maxY: tMax,
              minX: minX,
              maxX: maxX,
              rangeAnnotations: RangeAnnotations(
                horizontalRangeAnnotations:
                    (refLow != null && refHigh != null && refHigh > refLow)
                    ? [
                        HorizontalRangeAnnotation(
                          y1: refLow,
                          y2: refHigh,
                          color: rangeAccent.withValues(
                            alpha: isDark ? 0.14 : 0.12,
                          ),
                        ),
                      ]
                    : const [],
              ),
              extraLinesData: ExtraLinesData(
                extraLinesOnTop: false,
                horizontalLines: horizontalLines,
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: yInterval,
                getDrawingHorizontalLine: (value) => FlLine(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.10,
                  ),
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              titlesData: FlTitlesData(
                show: true,
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    interval: yInterval,
                    getTitlesWidget: (value, meta) {
                      if (value == meta.min || value == meta.max) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        _formatNumber(value),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.7,
                          ),
                          fontSize: 10.5,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: showXAxis,
                    reservedSize: showXAxis ? 28 : 0,
                    interval: bottomInterval,
                    getTitlesWidget: (value, meta) {
                      if (!showXAxis) return const SizedBox.shrink();
                      final date = DateTime.fromMillisecondsSinceEpoch(
                        value.toInt(),
                      );
                      return Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Text(
                          DateFormat('MMM d').format(date),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.75),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: barDataList,
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (spot) =>
                      theme.colorScheme.surfaceContainerHighest,
                  getTooltipItems: (touchedSpots) {
                    return touchedSpots.map((spot) {
                      final date = DateTime.fromMillisecondsSinceEpoch(
                        spot.x.toInt(),
                      );
                      return LineTooltipItem(
                        '${_formatNumber(spot.y)}\n${DateFormat('MMM d, y').format(date)}',
                        theme.textTheme.labelSmall!.copyWith(
                          fontWeight: FontWeight.w700,
                          color: barDataList[spot.barIndex].color,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryItem({
    required BuildContext context,
    required ThemeData theme,
    required TrendDataPoint dp,
    required BiomarkerTrendModel livePrimary,
    required BiomarkerTrendModel? liveSecondary,
    required List<MedicalRecord>? records,
    required int totalCount,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = _coral(theme);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    TrendDataPoint? secDp;
    if (liveSecondary != null) {
      for (final s in liveSecondary.dataPoints) {
        if (s.recordId == dp.recordId && s.date == dp.date) {
          secDp = s;
          break;
        }
      }
    }

    final bool isElevated =
        (dp.isAbnormal == true) || (secDp?.isAbnormal == true);
    final String valueStr = secDp != null
        ? '${dp.value.toInt()}/${secDp.value.toInt()}'
        : _formatNumber(dp.value);
    final String? unit = livePrimary.unit ?? (_isDualBP ? 'mmHg' : null);

    MedicalRecord? record;
    if (records != null) {
      for (final r in records) {
        if (r.id == dp.recordId) {
          record = r;
          break;
        }
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: (isElevated ? coral : primary).withValues(
                alpha: isDark ? 0.14 : 0.09,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _isDualBP
                  ? Icons.favorite_outline_rounded
                  : Icons.monitor_heart_outlined,
              color: isElevated ? coral : primary,
              size: 17,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      valueStr,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isElevated
                            ? coral
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    if (unit != null && unit.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(
                        unit,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  DateFormat('MMM d, yyyy').format(dp.date),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (record != null)
            if (!ref.watch(isActiveVaultReadOnlyProvider))
              PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert_rounded,
                size: 19,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              color: theme.colorScheme.surface,
              onSelected: (value) async {
                final rec = record!;
                if (value == 'edit') {
                  final biomarkers = rec.biomarkers;
                  final nameLower = livePrimary.name.toLowerCase();
                  if (liveSecondary != null) {
                    final sysB = biomarkers.firstWhere(
                      (b) => b.rawName.toLowerCase().contains('systolic'),
                    );
                    final diaB = biomarkers.firstWhere(
                      (b) => b.rawName.toLowerCase().contains('diastolic'),
                    );
                    EditBiomarkerBottomSheet.show(context, sysB, diaB);
                  } else {
                    final b = biomarkers.firstWhere(
                      (b) =>
                          b.rawName.toLowerCase() == nameLower ||
                          b.rawName == livePrimary.name ||
                          (b.aiPredictedStandardName?.toLowerCase() ==
                              nameLower),
                    );
                    EditBiomarkerBottomSheet.show(context, b, null);
                  }
                } else if (value == 'delete') {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Reading'),
                      content: const Text(
                        'Are you sure you want to delete this reading?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(
                            'Delete',
                            style: TextStyle(color: coral),
                          ),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true && context.mounted) {
                    try {
                      final repo = ref.read(medicalVaultRepositoryProvider);
                      if (rec.category == 'standalone_metric') {
                        await repo.deleteReport(rec.id);
                      } else {
                        final biomarkers = rec.biomarkers;
                        final nameLower = livePrimary.name.toLowerCase();
                        if (liveSecondary != null) {
                          final sysB = biomarkers.firstWhere(
                            (b) =>
                                b.rawName.toLowerCase().contains('systolic'),
                          );
                          final diaB = biomarkers.firstWhere(
                            (b) =>
                                b.rawName.toLowerCase().contains('diastolic'),
                          );
                          await repo.deleteBiomarker(sysB.id!);
                          await repo.deleteBiomarker(diaB.id!);
                        } else {
                          final b = biomarkers.firstWhere(
                            (b) =>
                                b.rawName.toLowerCase() == nameLower ||
                                b.rawName == livePrimary.name ||
                                (b.aiPredictedStandardName?.toLowerCase() ==
                                    nameLower),
                          );
                          await repo.deleteBiomarker(b.id!);
                        }
                      }
                      ref.invalidate(medicalRecordsProvider);
                      ref.invalidate(biomarkerTrendsProvider);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Reading deleted')),
                        );
                        if (totalCount <= 1 && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to delete: $e')),
                        );
                      }
                    }
                  }
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 19),
                      SizedBox(width: 10),
                      Text('Edit'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded, size: 19, color: coral),
                      const SizedBox(width: 10),
                      Text('Delete', style: TextStyle(color: coral)),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
