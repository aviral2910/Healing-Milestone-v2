import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/models/period_cycle_models.dart';
import '../../data/repositories/period_cycle_repository.dart';
import '../providers/period_cycle_provider.dart';
import '../widgets/daily_log_bottom_sheet.dart';

class PeriodCycleScreen extends ConsumerStatefulWidget {
  const PeriodCycleScreen({super.key});

  @override
  ConsumerState<PeriodCycleScreen> createState() => _PeriodCycleScreenState();
}

enum _HistoryTab { timeline, graph, logs }

class _PeriodCycleScreenState extends ConsumerState<PeriodCycleScreen> {
  static const Map<String, String> _flowEmoji = {
    'spotting': '·',
    'light': '💧',
    'medium': '💧💧',
    'heavy': '💧💧💧',
  };

  static const Map<String, String> _moodEmoji = {
    'calm': '😌',
    'happy': '😊',
    'tired': '😴',
    'irritable': '😤',
    'anxious': '😰',
    'low': '😔',
  };

  bool _mutating = false;
  _HistoryTab _historyTab = _HistoryTab.timeline;
  bool _graphShowsPeriodLength = false;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  String _formatTag(String raw) {
    final cleaned = raw.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return cleaned;
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  Future<void> _refresh() async {
    ref.invalidate(periodCycleSummaryProvider);
    await ref.read(periodCycleSummaryProvider.future);
  }

  String _phaseLabel(PeriodCyclePredictionsModel p) {
    if (p.currentCycleDay == null) return 'Ready to track';
    if (p.isCurrentlyOnPeriod) return 'Menstrual phase';
    final day = p.currentCycleDay!;
    final avg = p.averageCycleLength;
    final ovDay = (avg - 14).clamp(10, avg - 8);
    if (day < ovDay - 3) return 'Follicular phase';
    if (day <= ovDay + 1) return 'Mid-cycle window';
    return 'Luteal phase';
  }

  String _phaseInsight(PeriodCyclePredictionsModel p) {
    if (p.currentCycleDay == null) {
      return 'Log your last period to unlock personalized cycle forecasts and daily insights.';
    }
    if (p.isCurrentlyOnPeriod) {
      return 'Rest, stay warm, and keep iron-rich meals and hydration close today.';
    }
    final day = p.currentCycleDay!;
    final avg = p.averageCycleLength;
    final ovDay = (avg - 14).clamp(10, avg - 8);
    if (day < ovDay - 3) {
      return 'Energy and mental clarity naturally rebuild through the follicular phase.';
    }
    if (day <= ovDay + 1) {
      return 'Mid-cycle peak window — a great time for higher energy and focus.';
    }
    return 'Pace your energy and prioritize steady sleep as your cycle winds down.';
  }

  Future<void> _handleQuickStartPeriod() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: DateTime(now.year - 3),
      lastDate: today,
      helpText: 'When did your period start?',
    );
    if (picked == null || !mounted) return;

    setState(() => _mutating = true);
    try {
      await ref
          .read(periodCycleRepositoryProvider)
          .createCycle(startDate: picked);
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Period started on ${DateFormat('MMM d').format(picked)}.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not log period: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _handleQuickEndPeriod(PeriodCycleSummary summary) async {
    final activeId = summary.predictions.activeCycleId;
    if (activeId == null) return;
    final activeCycle = summary.cycles.firstWhere(
      (c) => c.id == activeId,
      orElse: () => summary.cycles.first,
    );
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: today.isBefore(activeCycle.startDate)
          ? activeCycle.startDate
          : today,
      firstDate: activeCycle.startDate,
      lastDate: today,
      helpText: 'When did your period end?',
    );
    if (picked == null || !mounted) return;

    setState(() => _mutating = true);
    try {
      await ref
          .read(periodCycleRepositoryProvider)
          .updateCycle(cycleId: activeCycle.id, endDate: picked);
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Period ended on ${DateFormat('MMM d').format(picked)}.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update period: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _openDailyLog(DateTime day, PeriodCycleSummary summary) async {
    final existing = summary.logForDate(day);
    await DailyLogBottomSheet.show(
      context,
      date: day,
      existingLog: existing,
      onSave: ({
        required String flowIntensity,
        required List<String> symptoms,
        String? mood,
        String? notes,
      }) async {
        await ref
            .read(periodCycleRepositoryProvider)
            .upsertDailyLog(
              logDate: day,
              flowIntensity: flowIntensity,
              symptoms: symptoms,
              mood: mood,
              notes: notes,
            );
        await _refresh();
      },
      onClear: existing != null
          ? () async {
              await ref.read(periodCycleRepositoryProvider).deleteDailyLog(day);
              await _refresh();
            }
          : null,
    );
  }

  Future<void> _showDefaultsDialog(PeriodCycleSummary summary) async {
    int cycleLen = summary.settings.defaultCycleLength;
    int periodLen = summary.settings.defaultPeriodLength;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: const Text(
                'Prediction Defaults',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Used to estimate your next period until you have 2+ logged cycles.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(dialogCtx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _stepperRow(
                    'Typical Cycle',
                    '$cycleLen d',
                    onMinus: cycleLen > 18
                        ? () => setDialogState(() => cycleLen--)
                        : null,
                    onPlus: cycleLen < 60
                        ? () => setDialogState(() => cycleLen++)
                        : null,
                  ),
                  const SizedBox(height: 6),
                  _stepperRow(
                    'Typical Period',
                    '$periodLen d',
                    onMinus: periodLen > 1
                        ? () => setDialogState(() => periodLen--)
                        : null,
                    onPlus: periodLen < 15
                        ? () => setDialogState(() => periodLen++)
                        : null,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(dialogCtx).colorScheme.primary,
                    foregroundColor: Theme.of(dialogCtx).colorScheme.onPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(dialogCtx);
                    await ref
                        .read(periodCycleRepositoryProvider)
                        .updateSettings(
                          defaultCycleLength: cycleLen,
                          defaultPeriodLength: periodLen,
                        );
                    await _refresh();
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _stepperRow(
    String label,
    String value, {
    VoidCallback? onMinus,
    VoidCallback? onPlus,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: onMinus,
        ),
        SizedBox(
          width: 46,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          icon: const Icon(Icons.add_circle_outline),
          onPressed: onPlus,
        ),
      ],
    );
  }

  Future<void> _showCycleEditorSheet({
    PeriodCycleRecord? existing,
    required int defaultPeriodLength,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CycleEditorSheet(
        existing: existing,
        defaultPeriodLength: defaultPeriodLength,
        onSave: ({
          required DateTime startDate,
          DateTime? endDate,
          required bool isOngoing,
          required String notes,
        }) async {
          final repo = ref.read(periodCycleRepositoryProvider);
          if (existing == null) {
            await repo.createCycle(
              startDate: startDate,
              endDate: isOngoing ? null : endDate,
              notes: notes.isEmpty ? null : notes,
            );
          } else {
            await repo.updateCycle(
              cycleId: existing.id,
              startDate: startDate,
              endDate: isOngoing ? null : endDate,
              clearEndDate: isOngoing,
              notes: notes,
            );
          }
          await _refresh();
        },
        onDelete: existing != null
            ? () async {
                await ref
                    .read(periodCycleRepositoryProvider)
                    .deleteCycle(existing.id);
                await _refresh();
              }
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summaryAsync = ref.watch(periodCycleSummaryProvider);
    final focusedMonth = ref.watch(periodCycleFocusedMonthProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Cycle Insights',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            fontSize: 19,
            letterSpacing: -0.4,
          ),
        ),
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        actions: [
          summaryAsync.maybeWhen(
            data: (summary) => IconButton(
              tooltip: 'Prediction defaults',
              icon: const Icon(Icons.tune_rounded, size: 21),
              onPressed: () => _showDefaultsDialog(summary),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 40,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  'Could not load cycle data',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _refresh,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (summary) => RefreshIndicator(
          color: theme.colorScheme.primary,
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 44),
            children: [
              _buildMinimalHero(theme, summary),
              const SizedBox(height: 16),
              _buildSelectedDayPanel(theme, summary),
              const SizedBox(height: 14),
              _buildConnectedCalendar(theme, focusedMonth, summary),
              const SizedBox(height: 20),
              _buildCycleTimelineSection(theme, summary),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  'For personal tracking & wellness awareness only — predictions are estimates and not intended for contraception, birth control, or medical diagnosis.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    height: 1.45,
                    color: theme.colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Oura × Apple Health inspired luxury cycle hero matched to Healing Milestones
  Widget _buildMinimalHero(ThemeData theme, PeriodCycleSummary summary) {
    final p = summary.predictions;
    final isOnPeriod = p.isCurrentlyOnPeriod;
    final avgCycle = p.averageCycleLength.clamp(18, 60);
    final currentDay = p.currentCycleDay;
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    double progress = 0.0;
    if (currentDay != null && avgCycle > 0) {
      progress = (currentDay / avgCycle).clamp(0.05, 1.0);
    }

    String headline;
    String caption;
    String? subBadge;

    if (isOnPeriod && currentDay != null) {
      headline = 'Day $currentDay';
      caption = 'MENSTRUAL';
      subBadge = 'Active period';
    } else if (p.daysUntilNextPeriod != null) {
      final days = p.daysUntilNextPeriod!;
      final dateStr = p.nextPeriodStartDate != null
          ? DateFormat('MMM d').format(p.nextPeriodStartDate!)
          : '';
      if (days > 0) {
        headline = '$days ${days == 1 ? 'day' : 'days'}';
        caption = 'NEXT PERIOD';
        subBadge = dateStr.isNotEmpty ? 'Est. $dateStr' : null;
      } else if (days == 0) {
        headline = 'Today';
        caption = 'EXPECTED';
        subBadge = 'Estimated start';
      } else {
        headline = 'Day ${currentDay ?? '-'}';
        caption = 'EXTENDED';
        subBadge = 'Longer cycle';
      }
    } else {
      headline = 'Ready';
      caption = 'CYCLE INSIGHTS';
      subBadge = 'Start tracking';
    }

    final nextDateShort = p.nextPeriodStartDate != null
        ? DateFormat('MMM d').format(p.nextPeriodStartDate!)
        : '—';

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: theme.dividerColor, width: 1),
        gradient: RadialGradient(
          center: const Alignment(0, -0.55),
          radius: 1.05,
          colors: [
            accent.withValues(alpha: isDark ? 0.13 : 0.08),
            theme.colorScheme.surface,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          children: [
            // Top Oura-style phase header strip
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.16 : 0.11),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.28),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _phaseLabel(p).toUpperCase(),
                        style: GoogleFonts.outfit(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (currentDay != null)
                  Text(
                    'Day $currentDay of $avgCycle',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            // Precision tick-dial cycle ring
            SizedBox(
              width: 196,
              height: 196,
              child: CustomPaint(
                painter: _MinimalCycleWheelPainter(
                  progress: progress,
                  periodFraction: (p.averagePeriodLength / avgCycle).clamp(
                    0.08,
                    0.35,
                  ),
                  totalDays: avgCycle,
                  trackColor: theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.09 : 0.07,
                  ),
                  tickColor: theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.16 : 0.14,
                  ),
                  periodArcColor: accent,
                  cycleArcColor: accent.withValues(alpha: 0.55),
                  dotCenterColor: theme.colorScheme.onPrimary,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        caption,
                        style: GoogleFonts.outfit(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                          color: isOnPeriod
                              ? accent
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        headline,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 34,
                          letterSpacing: -1.1,
                          height: 1.05,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (subBadge != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subBadge,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: accent.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            // Editorial Lora serif contextual phase insight
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                _phaseInsight(p),
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  height: 1.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 18),
            // 3-column Oura-style vitals strip
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.04 : 0.03,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.7),
                  width: 0.8,
                ),
              ),
              child: Row(
                children: [
                  _heroVitalCell(
                    theme: theme,
                    label: 'AVG CYCLE',
                    value: '${p.averageCycleLength}d',
                  ),
                  Container(
                    width: 1,
                    height: 26,
                    color: theme.dividerColor,
                  ),
                  _heroVitalCell(
                    theme: theme,
                    label: 'AVG PERIOD',
                    value: '${p.averagePeriodLength}d',
                  ),
                  Container(
                    width: 1,
                    height: 26,
                    color: theme.dividerColor,
                  ),
                  _heroVitalCell(
                    theme: theme,
                    label: 'NEXT EST.',
                    value: nextDateShort,
                    accentValue: p.nextPeriodStartDate != null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Signature Healing Milestones pill buttons (30px radius)
            Row(
              children: [
                Expanded(
                  flex: 6,
                  child: ElevatedButton.icon(
                    onPressed: _mutating
                        ? null
                        : () => isOnPeriod
                              ? _handleQuickEndPeriod(summary)
                              : _handleQuickStartPeriod(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: theme.colorScheme.onPrimary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    icon: Icon(
                      isOnPeriod
                          ? Icons.check_circle_outline_rounded
                          : Icons.water_drop_outlined,
                      size: 18,
                    ),
                    label: Text(
                      isOnPeriod ? 'Period Ended' : 'Log Period',
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: OutlinedButton(
                    onPressed: _mutating
                        ? null
                        : () => _showCycleEditorSheet(
                              defaultPeriodLength: p.averagePeriodLength,
                            ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurface,
                      side: BorderSide(color: theme.dividerColor, width: 1),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: Text(
                      '+ Past',
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroVitalCell({
    required ThemeData theme,
    required String label,
    required String value,
    bool accentValue = false,
  }) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: accentValue
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  /// Inline read-only preview panel for whichever calendar day is selected.
  /// Lets the user clearly see already-logged flow, mood, symptoms, and notes
  /// without throwing a full edit form at them on tap.
  Widget _buildSelectedDayPanel(ThemeData theme, PeriodCycleSummary summary) {
    final now = DateTime.now();
    final isToday =
        _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
    final isPeriod = summary.isLoggedPeriodDay(_selectedDate);
    final isPredicted = !isPeriod && summary.isPredictedPeriodDay(_selectedDate);
    final log = summary.logForDate(_selectedDate);
    final hasLog = log != null && log.hasAnyEntry;
    final accent = theme.colorScheme.primary;

    final dateHeading = isToday
        ? 'Today · ${DateFormat('MMM d').format(_selectedDate)}'
        : DateFormat('EEE, MMM d').format(_selectedDate);

    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        reverseDuration: const Duration(milliseconds: 140),
        switchInCurve: Curves.linear,
        switchOutCurve: Curves.linear,
        transitionBuilder: (child, animation) {
          final slide = Tween<Offset>(
            begin: const Offset(0, 0.22),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation);
          final scale = Tween<double>(
            begin: 0.94,
            end: 1.0,
          ).chain(CurveTween(curve: Curves.easeOutBack)).animate(animation);
          final fade = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          );
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: slide,
              child: ScaleTransition(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: child,
              ),
            ),
          );
        },
        child: Container(
          key: ValueKey(
            '${_selectedDate.year}-${_selectedDate.month}-${_selectedDate.day}-$hasLog',
          ),
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: hasLog
                  ? accent.withValues(alpha: 0.35)
                  : theme.dividerColor,
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          dateHeading,
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (isPeriod || isPredicted)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(
                                alpha: isPeriod ? 0.16 : 0.10,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              isPeriod ? 'PERIOD DAY' : 'PREDICTED',
                              style: GoogleFonts.outfit(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                                color: accent,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: hasLog
                          ? accent.withValues(alpha: 0.14)
                          : accent,
                      foregroundColor: hasLog
                          ? accent
                          : theme.colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    onPressed: () => _openDailyLog(_selectedDate, summary),
                    icon: Icon(
                      hasLog ? Icons.edit_outlined : Icons.add_rounded,
                      size: 15,
                    ),
                    label: Text(
                      hasLog ? 'Edit' : 'Log Day',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!hasLog)
                Text(
                  'Tap Log Day to record flow, mood, symptoms, or a quick note.',
                  style: GoogleFonts.outfit(
                    fontSize: 12.5,
                    height: 1.45,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (log.flowIntensity != 'none')
                      _logInfoPill(
                        theme: theme,
                        label:
                            '${_flowEmoji[log.flowIntensity] ?? '💧'} ${_formatTag(log.flowIntensity)} flow',
                        highlighted: true,
                      ),
                    if (log.mood != null && log.mood!.isNotEmpty)
                      _logInfoPill(
                        theme: theme,
                        label:
                            '${_moodEmoji[log.mood] ?? '✨'} ${_formatTag(log.mood!)}',
                        highlighted: true,
                      ),
                    ...log.symptoms.map(
                      (s) => _logInfoPill(
                        theme: theme,
                        label: _formatTag(s),
                        highlighted: false,
                      ),
                    ),
                  ],
                ),
                if (log.notes != null && log.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.035,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.dividerColor.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.format_quote_rounded,
                          size: 16,
                          color: accent.withValues(alpha: 0.8),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            log.notes!.trim(),
                            style: GoogleFonts.outfit(
                              fontSize: 12.5,
                              height: 1.45,
                              fontStyle: FontStyle.italic,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.88,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _logInfoPill({
    required ThemeData theme,
    required String label,
    required bool highlighted,
  }) {
    final accent = theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: 0.14)
            : theme.colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted
              ? accent.withValues(alpha: 0.35)
              : theme.dividerColor.withValues(alpha: 0.8),
        ),
      ),
      child: Text(
        label,
        style: GoogleFonts.outfit(
          fontSize: 12,
          fontWeight: highlighted ? FontWeight.w700 : FontWeight.w600,
          color: highlighted ? accent : theme.colorScheme.onSurface,
        ),
      ),
    );
  }

  /// Calendar with connected pill bands across consecutive period days
  Widget _buildConnectedCalendar(
    ThemeData theme,
    DateTime focusedMonth,
    PeriodCycleSummary summary,
  ) {
    final firstOfMonth = DateTime(focusedMonth.year, focusedMonth.month, 1);
    final daysInMonth = DateUtils.getDaysInMonth(
      focusedMonth.year,
      focusedMonth.month,
    );
    final startOffset = firstOfMonth.weekday % 7;
    final today = DateTime.now();
    final isCurrentMonth =
        focusedMonth.year == today.year && focusedMonth.month == today.month;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: theme.dividerColor, width: 1),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => ref
                    .read(periodCycleFocusedMonthProvider.notifier)
                    .previousMonth(),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      DateFormat('MMMM yyyy').format(focusedMonth),
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (!isCurrentMonth)
                      GestureDetector(
                        onTap: () {
                          ref
                              .read(periodCycleFocusedMonthProvider.notifier)
                              .setMonth(today);
                          setState(() {
                            _selectedDate = DateTime(
                              today.year,
                              today.month,
                              today.day,
                            );
                          });
                        },
                        child: Text(
                          'Back to Today',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => ref
                    .read(periodCycleFocusedMonthProvider.notifier)
                    .nextMonth(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.65,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 0,
              childAspectRatio: 1.05,
            ),
            itemCount: startOffset + daysInMonth,
            itemBuilder: (context, index) {
              if (index < startOffset) return const SizedBox.shrink();
              final dayNum = index - startOffset + 1;
              final day = DateTime(
                focusedMonth.year,
                focusedMonth.month,
                dayNum,
              );
              final col = index % 7;
              final isToday =
                  day.year == today.year &&
                  day.month == today.month &&
                  day.day == today.day;
              final isSelected =
                  day.year == _selectedDate.year &&
                  day.month == _selectedDate.month &&
                  day.day == _selectedDate.day;
              final isPeriod = summary.isLoggedPeriodDay(day);
              final isPredicted =
                  !isPeriod && summary.isPredictedPeriodDay(day);

              final prevIsPeriod =
                  col > 0 &&
                  dayNum > 1 &&
                  summary.isLoggedPeriodDay(day.subtract(const Duration(days: 1)));
              final nextIsPeriod =
                  col < 6 &&
                  dayNum < daysInMonth &&
                  summary.isLoggedPeriodDay(day.add(const Duration(days: 1)));

              final log = summary.logForDate(day);
              final hasLog = log != null && log.hasAnyEntry;

              BorderRadius cellRadius = BorderRadius.circular(14);
              if (isPeriod) {
                cellRadius = BorderRadius.horizontal(
                  left: prevIsPeriod ? Radius.zero : const Radius.circular(18),
                  right: nextIsPeriod ? Radius.zero : const Radius.circular(18),
                );
              }

              return InkWell(
                borderRadius: cellRadius,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedDate = day);
                },
                child: Container(
                  margin: EdgeInsets.symmetric(
                    horizontal: isPeriod ? 0 : 3,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isPeriod
                        ? theme.colorScheme.primary
                        : isSelected
                        ? theme.colorScheme.primary.withValues(alpha: 0.14)
                        : isPredicted
                        ? theme.colorScheme.primary.withValues(alpha: 0.13)
                        : Colors.transparent,
                    borderRadius: cellRadius,
                    border: isSelected
                        ? Border.all(
                            color: isPeriod
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.primary,
                            width: 1.9,
                          )
                        : isPredicted
                        ? Border.all(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.55,
                            ),
                            width: 1.1,
                          )
                        : isToday && !isPeriod
                        ? Border.all(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.35,
                            ),
                            width: 1.3,
                          )
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: isToday || isPeriod || isSelected
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: isPeriod
                              ? theme.colorScheme.onPrimary
                              : isSelected || isPredicted
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (hasLog)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 4.5,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: isPeriod
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.secondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 6,
            children: [
              _legendDot(theme.colorScheme.primary, 'Period'),
              _legendDot(
                theme.colorScheme.primary.withValues(alpha: 0.2),
                'Predicted',
                borderColor: theme.colorScheme.primary,
              ),
              _legendDot(theme.colorScheme.secondary, 'Daily Log'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label, {Color? borderColor}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8.5,
          height: 8.5,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: borderColor != null
                ? Border.all(color: borderColor, width: 1.1)
                : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
      ],
    );
  }

  /// Apple Health & Clue style Horizontal Cycle Length Strip Timeline
  /// Each row is one cycle: coral left bar = period duration, muted bar = rest of cycle.
  /// Tap any row directly to edit or delete — zero cluttered accordions!
  Widget _buildCycleTimelineSection(
    ThemeData theme,
    PeriodCycleSummary summary,
  ) {
    final asc = List<PeriodCycleRecord>.from(summary.cycles)
      ..sort((a, b) => a.startDate.compareTo(b.startDate));

    // Compute cycle length for each cycle (gap to next cycle start, or current day if latest)
    final today = DateTime.now();
    final rows = <({
      PeriodCycleRecord cycle,
      int periodDays,
      int cycleDays,
      bool isCurrent,
    })>[];

    for (int i = 0; i < asc.length; i++) {
      final c = asc[i];
      final periodDays =
          c.periodLengthDays ?? summary.predictions.averagePeriodLength;
      final isLatest = i == asc.length - 1;
      int cycleDays;
      if (!isLatest) {
        cycleDays = asc[i + 1].startDate.difference(c.startDate).inDays;
        if (cycleDays < periodDays) cycleDays = periodDays;
      } else {
        final elapsed = today.difference(c.startDate).inDays + 1;
        cycleDays = math.max(periodDays, elapsed.clamp(1, 60));
      }
      rows.add((
        cycle: c,
        periodDays: periodDays,
        cycleDays: cycleDays,
        isCurrent: isLatest,
      ));
    }

    // Show newest cycle at the top (Apple Health / Flo order)
    final displayRows = rows.reversed.take(8).toList();
    final maxScaleDays = displayRows.fold<int>(
      35,
      (prev, r) => math.max(prev, r.cycleDays),
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: theme.dividerColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cycle History',
                      style: GoogleFonts.outfit(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      switch (_historyTab) {
                        _HistoryTab.timeline => 'Tap any cycle bar to edit dates',
                        _HistoryTab.graph => 'Tap a metric card to compare trends',
                        _HistoryTab.logs => 'Tap any entry to view or edit',
                      },
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _mutating
                    ? null
                    : () => _showCycleEditorSheet(
                          defaultPeriodLength:
                              summary.predictions.averagePeriodLength,
                        ),
                child: const Text(
                  '+ Add Past',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 3-way segmented toggle: Timeline | Trend Graph | Daily Logs
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _historyModeTab(
                  theme: theme,
                  label: 'Timeline',
                  selected: _historyTab == _HistoryTab.timeline,
                  onTap: () =>
                      setState(() => _historyTab = _HistoryTab.timeline),
                ),
                _historyModeTab(
                  theme: theme,
                  label: 'Trend Graph',
                  selected: _historyTab == _HistoryTab.graph,
                  onTap: () => setState(() => _historyTab = _HistoryTab.graph),
                ),
                _historyModeTab(
                  theme: theme,
                  label: 'Daily Logs',
                  selected: _historyTab == _HistoryTab.logs,
                  onTap: () => setState(() => _historyTab = _HistoryTab.logs),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_historyTab == _HistoryTab.logs)
            _buildDailyLogsTab(theme, summary)
          else if (displayRows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Your past cycles will appear here as clean visual bars and a trend graph so you can spot patterns at a glance.',
                style: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else if (_historyTab == _HistoryTab.graph)
            _buildCleanTrendLineGraph(theme, rows, summary)
          else
            ...displayRows.map((r) {
              final startLabel = DateFormat('MMM d').format(r.cycle.startDate);
              final rightLabel = r.isCurrent
                  ? 'Current · Day ${r.cycleDays}'
                  : '${r.cycleDays} days';
              final periodTag = r.cycle.endDate == null
                  ? 'Ongoing'
                  : '${r.periodDays}d period';
              final totalFrac = (r.cycleDays / maxScaleDays).clamp(0.12, 1.0);
              final periodFrac = (r.periodDays / math.max(r.cycleDays, 1))
                  .clamp(0.08, 1.0);

              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _showCycleEditorSheet(
                  existing: r.cycle,
                  defaultPeriodLength: summary.predictions.averagePeriodLength,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$startLabel  ·  $periodTag',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            rightLabel,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: r.isCurrent
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Apple Health / Clue horizontal strip bar
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final barW = constraints.maxWidth * totalFrac;
                          final periodW = math.max(12.0, barW * periodFrac);
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: barW,
                              height: 11,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.09,
                                ),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  width: periodW,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _historyModeTab({
    required ThemeData theme,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDailyLogsTab(ThemeData theme, PeriodCycleSummary summary) {
    final logs = summary.dailyLogs.where((l) => l.hasAnyEntry).toList()
      ..sort((a, b) => b.logDate.compareTo(a.logDate));

    if (logs.isEmpty) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your daily flow, mood, symptoms, and notes will appear here so you can easily review them anytime.',
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              style: TextButton.styleFrom(
                backgroundColor: theme.colorScheme.primary.withValues(
                  alpha: 0.12,
                ),
                foregroundColor: theme.colorScheme.primary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => _openDailyLog(today, summary),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'Log Today',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    final accent = theme.colorScheme.primary;
    return Column(
      children: logs.take(30).map((log) {
        final isPeriodDay = summary.isLoggedPeriodDay(log.logDate);
        final extraSymptoms = log.symptoms.length > 4
            ? log.symptoms.length - 4
            : 0;

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              final d = DateTime(
                log.logDate.year,
                log.logDate.month,
                log.logDate.day,
              );
              setState(() => _selectedDate = d);
              ref
                  .read(periodCycleFocusedMonthProvider.notifier)
                  .setMonth(d);
              _openDailyLog(d, summary);
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: isPeriodDay
                          ? accent.withValues(alpha: 0.14)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isPeriodDay
                            ? accent.withValues(alpha: 0.35)
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.08,
                              ),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          DateFormat('MMM').format(log.logDate).toUpperCase(),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: isPeriodDay
                                ? accent
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          DateFormat('d').format(log.logDate),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: isPeriodDay
                                ? accent
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (log.flowIntensity != 'none')
                              _logInfoPill(
                                theme: theme,
                                label:
                                    '${_flowEmoji[log.flowIntensity] ?? '💧'} ${_formatTag(log.flowIntensity)}',
                                highlighted: true,
                              ),
                            if (log.mood != null && log.mood!.isNotEmpty)
                              _logInfoPill(
                                theme: theme,
                                label:
                                    '${_moodEmoji[log.mood] ?? '✨'} ${_formatTag(log.mood!)}',
                                highlighted: true,
                              ),
                            ...log.symptoms.take(4).map(
                              (s) => _logInfoPill(
                                theme: theme,
                                label: _formatTag(s),
                                highlighted: false,
                              ),
                            ),
                            if (extraSymptoms > 0)
                              _logInfoPill(
                                theme: theme,
                                label: '+$extraSymptoms more',
                                highlighted: false,
                              ),
                          ],
                        ),
                        if (log.notes != null &&
                            log.notes!.trim().isNotEmpty) ...[
                          const SizedBox(height: 7),
                          Text(
                            log.notes!.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.3,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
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
      }).toList(),
    );
  }

  Widget _buildCleanTrendLineGraph(
    ThemeData theme,
    List<({
      PeriodCycleRecord cycle,
      int periodDays,
      int cycleDays,
      bool isCurrent,
    })> ascRows,
    PeriodCycleSummary summary,
  ) {
    const normalGreen = Color(0xFF22C55E);
    const warnAmber = Color(0xFFF59E0B);

    final completed = ascRows.where((r) => !r.isCurrent).toList();
    final showPeriod = _graphShowsPeriodLength || completed.isEmpty;

    final avgCycle = summary.predictions.averageCycleLength;
    final avgPeriod = summary.predictions.averagePeriodLength;
    final cycleNormal = avgCycle >= 21 && avgCycle <= 35;
    final periodNormal = avgPeriod >= 2 && avgPeriod <= 7;

    // Clinical ACOG normal ranges (used by Flo, Samsung Health & Fitbit)
    final double normalLow = showPeriod ? 2.0 : 21.0;
    final double normalHigh = showPeriod ? 7.0 : 35.0;

    final source = showPeriod ? ascRows : completed;
    final recent = source.length > 6 ? source.sublist(source.length - 6) : source;

    final values = recent
        .map((r) => (showPeriod ? r.periodDays : r.cycleDays).toDouble())
        .toList();

    final double minY = showPeriod
        ? 0.0
        : math.max(10.0, math.min(normalLow - 4, values.fold<double>(normalLow, math.min) - 4));
    final double maxY = showPeriod
        ? math.max(10.0, values.fold<double>(normalHigh, math.max) + 2)
        : math.max(42.0, values.fold<double>(normalHigh, math.max) + 5);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Flo-style clinical status pills (ACOG normal range)
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: completed.isNotEmpty
                    ? () => setState(() => _graphShowsPeriodLength = false)
                    : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: !showPeriod
                        ? theme.colorScheme.primary.withValues(alpha: 0.1)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: !showPeriod
                          ? theme.colorScheme.primary.withValues(alpha: 0.5)
                          : theme.colorScheme.onSurface.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cycle Length',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '${avgCycle}d',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (cycleNormal ? normalGreen : warnAmber)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                cycleNormal ? 'Normal' : 'Varies',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: cycleNormal ? normalGreen : warnAmber,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Normal: 21–35d',
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _graphShowsPeriodLength = true),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: showPeriod
                        ? theme.colorScheme.primary.withValues(alpha: 0.1)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: showPeriod
                          ? theme.colorScheme.primary.withValues(alpha: 0.5)
                          : theme.colorScheme.onSurface.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Period Length',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '${avgPeriod}d',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (periodNormal ? normalGreen : warnAmber)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                periodNormal ? 'Normal' : 'Varies',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: periodNormal ? normalGreen : warnAmber,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Normal: 2–7d',
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Samsung Health / Flo pill-column chart with shaded Normal Range band
        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Log a past cycle to see your cycle length graph.',
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          SizedBox(
            height: 195,
            child: BarChart(
              BarChartData(
                minY: minY,
                maxY: maxY,
                alignment: BarChartAlignment.spaceAround,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: showPeriod ? 2 : 7,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                rangeAnnotations: RangeAnnotations(
                  horizontalRangeAnnotations: [
                    HorizontalRangeAnnotation(
                      y1: normalLow,
                      y2: normalHigh,
                      color: normalGreen.withValues(alpha: 0.09),
                    ),
                  ],
                ),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: normalHigh,
                      color: normalGreen.withValues(alpha: 0.4),
                      strokeWidth: 1,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: normalGreen,
                        ),
                        labelResolver: (_) =>
                            'Normal ${normalLow.toInt()}–${normalHigh.toInt()}d',
                      ),
                    ),
                    HorizontalLine(
                      y: normalLow,
                      color: normalGreen.withValues(alpha: 0.35),
                      strokeWidth: 1,
                      dashArray: [4, 4],
                    ),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= recent.length) {
                          return const SizedBox.shrink();
                        }
                        final v = showPeriod
                            ? recent[idx].periodDays
                            : recent[idx].cycleDays;
                        final inRange = v >= normalLow && v <= normalHigh;
                        return Text(
                          '${v}d',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: inRange
                                ? theme.colorScheme.primary
                                : warnAmber,
                          ),
                        );
                      },
                    ),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: showPeriod ? 2 : 7,
                      getTitlesWidget: (val, _) => Text(
                        '${val.toInt()}d',
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= recent.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            DateFormat('MMM d').format(
                              recent[idx].cycle.startDate,
                            ),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    tooltipBorderRadius: BorderRadius.circular(12),
                    getTooltipItem: (group, _, rod, __) {
                      final item = recent[group.x.toInt()];
                      final dateStr = DateFormat('MMM d, yyyy').format(
                        item.cycle.startDate,
                      );
                      final metricLabel = showPeriod
                          ? 'Period: ${item.periodDays} days'
                          : 'Cycle: ${item.cycleDays} days';
                      return BarTooltipItem(
                        '$dateStr\n$metricLabel',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),
                barGroups: List.generate(recent.length, (i) {
                  final v = (showPeriod
                          ? recent[i].periodDays
                          : recent[i].cycleDays)
                      .toDouble();
                  final inRange = v >= normalLow && v <= normalHigh;
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: v,
                        width: 22,
                        color: inRange ? theme.colorScheme.primary : warnAmber,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(10),
                          bottom: Radius.circular(4),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Tap Cycle Length or Period Length card above to switch metric',
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MinimalCycleWheelPainter extends CustomPainter {
  final double progress;
  final double periodFraction;
  final int totalDays;
  final Color trackColor;
  final Color tickColor;
  final Color periodArcColor;
  final Color cycleArcColor;
  final Color dotCenterColor;

  _MinimalCycleWheelPainter({
    required this.progress,
    required this.periodFraction,
    required this.totalDays,
    required this.trackColor,
    required this.tickColor,
    required this.periodArcColor,
    required this.cycleArcColor,
    required this.dotCenterColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 14;
    const strokeWidth = 10.0;

    // Precision outer day tick marks (Oura / luxury watch dial feel)
    final tickCount = totalDays.clamp(20, 45);
    final tickPaint = Paint()
      ..color = tickColor
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final tickOuter = radius + 11;
    final tickInner = radius + 7.5;
    for (int i = 0; i < tickCount; i++) {
      final a = -math.pi / 2 + (2 * math.pi * i / tickCount);
      final p1 = Offset(
        center.dx + tickInner * math.cos(a),
        center.dy + tickInner * math.sin(a),
      );
      final p2 = Offset(
        center.dx + tickOuter * math.cos(a),
        center.dy + tickOuter * math.sin(a),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    // Subtle full track ring
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    // Menstrual window arc highlight at top of dial
    final periodSweep = 2 * math.pi * periodFraction;
    final periodPaint = Paint()
      ..color = periodArcColor.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      periodSweep,
      false,
      periodPaint,
    );

    if (progress > 0) {
      final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);

      // Soft ambient glow behind active arc
      final glowPaint = Paint()
        ..color = periodArcColor.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweep,
        false,
        glowPaint,
      );

      final activePaint = Paint()
        ..color = progress <= periodFraction ? periodArcColor : cycleArcColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweep,
        false,
        activePaint,
      );

      // Precision double-ring marker at current cycle day
      final angle = -math.pi / 2 + sweep;
      final dotPos = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      canvas.drawCircle(
        dotPos,
        8.5,
        Paint()..color = periodArcColor.withValues(alpha: 0.28),
      );
      canvas.drawCircle(dotPos, 6.0, Paint()..color = periodArcColor);
      canvas.drawCircle(dotPos, 2.5, Paint()..color = dotCenterColor);
    }
  }

  @override
  bool shouldRepaint(covariant _MinimalCycleWheelPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.periodFraction != periodFraction ||
      oldDelegate.totalDays != totalDays ||
      oldDelegate.periodArcColor != periodArcColor ||
      oldDelegate.cycleArcColor != cycleArcColor ||
      oldDelegate.dotCenterColor != dotCenterColor;
}

class _CycleEditorSheet extends StatefulWidget {
  final PeriodCycleRecord? existing;
  final int defaultPeriodLength;
  final Future<void> Function({
    required DateTime startDate,
    DateTime? endDate,
    required bool isOngoing,
    required String notes,
  })
  onSave;
  final Future<void> Function()? onDelete;

  const _CycleEditorSheet({
    this.existing,
    required this.defaultPeriodLength,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<_CycleEditorSheet> createState() => _CycleEditorSheetState();
}

class _CycleEditorSheetState extends State<_CycleEditorSheet> {
  late DateTime _startDate;
  DateTime? _endDate;
  late bool _isOngoing;
  late TextEditingController _notesCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _startDate =
        widget.existing?.startDate ?? today.subtract(const Duration(days: 28));
    _isOngoing = widget.existing != null
        ? widget.existing!.endDate == null
        : false;
    _endDate = widget.existing != null
        ? widget.existing!.endDate
        : _startDate.add(Duration(days: widget.defaultPeriodLength - 1));
    if (_endDate != null && _endDate!.isAfter(today)) {
      _endDate = today;
    }
    _notesCtrl = TextEditingController(text: widget.existing?.notes ?? '');
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Widget _datePickerCard({
    required ThemeData theme,
    required String label,
    required String dateText,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_rounded, color: accent, size: 19),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateText,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null
                          ? 'Add Past Period'
                          : 'Edit Period',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (widget.onDelete != null)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () async {
                              setState(() => _saving = true);
                              try {
                                await widget.onDelete!();
                                if (mounted) Navigator.pop(context);
                              } finally {
                                if (mounted) setState(() => _saving = false);
                              }
                            },
                      child: Text(
                        'Delete',
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _datePickerCard(
                theme: theme,
                label: 'START DATE',
                dateText: DateFormat('EEE, MMM d, yyyy').format(_startDate),
                accent: theme.colorScheme.primary,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _startDate,
                    firstDate: DateTime(now.year - 3),
                    lastDate: today,
                    helpText: 'Select period start date',
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _startDate = picked;
                      if (!_isOngoing &&
                          (_endDate == null || _endDate!.isBefore(picked))) {
                        final suggested = picked.add(
                          Duration(days: widget.defaultPeriodLength - 1),
                        );
                        _endDate = suggested.isAfter(today) ? today : suggested;
                      }
                    });
                  }
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text(
                  'Still ongoing',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
                value: _isOngoing,
                activeThumbColor: theme.colorScheme.primary,
                onChanged: (val) {
                  setState(() {
                    _isOngoing = val;
                    if (!val &&
                        (_endDate == null || _endDate!.isBefore(_startDate))) {
                      final suggested = _startDate.add(
                        Duration(days: widget.defaultPeriodLength - 1),
                      );
                      _endDate = suggested.isAfter(today) ? today : suggested;
                    }
                  });
                },
              ),
              if (!_isOngoing) ...[
                const SizedBox(height: 4),
                _datePickerCard(
                  theme: theme,
                  label: 'END DATE',
                  dateText: _endDate != null
                      ? DateFormat('EEE, MMM d, yyyy').format(_endDate!)
                      : 'Select end date',
                  accent: theme.colorScheme.secondary,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          (_endDate != null && !_endDate!.isBefore(_startDate))
                              ? _endDate!
                              : _startDate,
                      firstDate: _startDate,
                      lastDate: today,
                      helpText: 'Select period end date',
                    );
                    if (picked != null && mounted) {
                      setState(() => _endDate = picked);
                    }
                  },
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: 'Notes (optional)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          try {
                            await widget.onSave(
                              startDate: _startDate,
                              endDate: _isOngoing ? null : _endDate,
                              isOngoing: _isOngoing,
                              notes: _notesCtrl.text.trim(),
                            );
                            if (mounted) Navigator.pop(context);
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Could not save cycle: $e'),
                                ),
                              );
                            }
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _saving
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.colorScheme.onPrimary,
                          ),
                        )
                      : Text(
                          widget.existing == null ? 'Save Period' : 'Save Changes',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
