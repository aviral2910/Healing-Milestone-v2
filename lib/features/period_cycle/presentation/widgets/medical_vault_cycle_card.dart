import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_theme.dart';
import '../providers/period_cycle_provider.dart';
import '../screens/period_cycle_screen.dart';

class MedicalVaultCycleCard extends ConsumerWidget {
  const MedicalVaultCycleCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isEnabled = ref.watch(periodCycleEnabledProvider);
    if (!isEnabled) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final onAccent = theme.colorScheme.onPrimary;
    final summaryAsync = ref.watch(periodCycleSummaryProvider);

    String titleText = 'Period Cycle Tracker';
    String statusText = 'Log dates, flow & daily symptoms';
    String pillText = 'Open';

    summaryAsync.whenData((summary) {
      final p = summary.predictions;
      if (p.isCurrentlyOnPeriod && p.currentCycleDay != null) {
        titleText = 'Period Day ${p.currentCycleDay}';
        statusText = 'Tap to log flow, mood & symptoms';
        pillText = 'Log';
      } else if (p.daysUntilNextPeriod != null) {
        final days = p.daysUntilNextPeriod!;
        if (days > 0) {
          final dateStr = p.nextPeriodStartDate != null
              ? DateFormat('MMM d').format(p.nextPeriodStartDate!)
              : '';
          titleText = 'Next Period in $days ${days == 1 ? 'Day' : 'Days'}';
          statusText = 'Cycle Day ${p.currentCycleDay ?? '-'} · Around $dateStr';
          pillText = 'Track';
        } else if (days == 0) {
          titleText = 'Period Expected Today';
          statusText = 'Cycle Day ${p.currentCycleDay ?? '-'}';
          pillText = 'Log';
        } else {
          titleText = '${days.abs()}d Past Predicted';
          statusText = 'Cycle Day ${p.currentCycleDay ?? '-'} · Tap to log';
          pillText = 'Log';
        }
      }
    });

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PeriodCycleScreen()),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accent.withValues(alpha: 0.14),
                  theme.colorScheme.surface,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: accent.withValues(alpha: 0.28),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.water_drop_outlined,
                    color: accent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CYCLE INSIGHTS',
                        style: GoogleFonts.outfit(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        titleText,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        statusText,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppTheme.primaryGradient(context),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    pillText,
                    style: GoogleFonts.outfit(
                      color: onAccent,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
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
