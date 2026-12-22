import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/report_timeline_node.dart';
import '../../data/models/medical_vault_models.dart';
import 'full_timeline_screen.dart';
import 'package:go_router/go_router.dart';
import '../widgets/upload_report_overlay.dart';
import 'trends_tab.dart';
import '../providers/medical_vault_providers.dart';
import '../../../../core/providers/feature_onboarding_provider.dart';
import '../../../../core/services/ai_access_service.dart';
import '../../data/repositories/medical_vault_repository.dart';
import '../../../../shared/widgets/feature_onboarding_screen.dart';
import '../../../period_cycle/presentation/providers/period_cycle_provider.dart';
import '../../../period_cycle/presentation/screens/period_cycle_screen.dart';
import '../../../period_cycle/presentation/widgets/medical_vault_cycle_card.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';

class MedicalVaultScreen extends ConsumerStatefulWidget {
  const MedicalVaultScreen({super.key});

  @override
  ConsumerState<MedicalVaultScreen> createState() => _MedicalVaultScreenState();
}

class _MedicalVaultScreenState extends ConsumerState<MedicalVaultScreen> {
  bool _showGuide = false;

  static const List<FeatureOnboardingSlide> _vaultSlides = [
    FeatureOnboardingSlide(
      icon: Icons.folder_special_rounded,
      badge: 'Private Health Vault',
      title: 'All Your Medical Records in One Place',
      description:
          'Keep lab reports, prescriptions, and clinical notes organized chronologically and always within reach.',
      highlights: [
        'Private to you—never shared publicly without your consent',
        'Upload PDFs, lab report photos, or enter values manually',
      ],
    ),
    FeatureOnboardingSlide(
      icon: Icons.auto_awesome_rounded,
      badge: 'AI Biomarker Extraction',
      title: 'Instant Insights From Every Lab Report',
      description:
          'Our AI reads your uploaded reports and extracts key biomarkers like Hemoglobin, HbA1c, Vitamin D, and more.',
      highlights: [
        'Review and verify extracted numbers before saving',
        'Supports multi-page lab PDFs and camera scans',
      ],
    ),
    FeatureOnboardingSlide(
      icon: Icons.insights_rounded,
      badge: 'Trends & Alerts',
      title: 'Track Changes & Spot Out-of-Range Values',
      description:
          'See how your health metrics evolve over time, pin the ones you monitor most, and share snapshots with your doctor.',
      highlights: [
        'Automatic alerts for biomarkers needing review',
        'Pin your priority metrics to the top of your vault',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasSeenOnboarding = ref.watch(
      featureOnboardingProvider.select((s) => s.hasSeenMedicalVault),
    );
    final recordsAsync = ref.watch(medicalRecordsProvider);
    final hasExistingMedicalData = (recordsAsync.value?.isNotEmpty ?? false);

    // If user already has medical data in their vault, never interrupt them with
    // onboarding slides (and persist seen state silently).
    if (hasExistingMedicalData && !hasSeenOnboarding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(featureOnboardingProvider.notifier).markMedicalVaultSeen();
        }
      });
    }

    final shouldShowOnboarding =
        _showGuide || (!hasSeenOnboarding && !hasExistingMedicalData && !recordsAsync.isLoading);

    if (shouldShowOnboarding) {
      return FeatureOnboardingScreen(
        appBarTitle: 'Medical Vault',
        slides: _vaultSlides,
        finalCtaLabel: 'Open Medical Vault',
        onComplete: () {
          ref.read(featureOnboardingProvider.notifier).markMedicalVaultSeen();
          if (_showGuide) {
            setState(() => _showGuide = false);
          }
        },
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'My Medical Vault',
          style: TextStyle(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        iconTheme: IconThemeData(color: theme.colorScheme.onSurface),
        actions: [
          IconButton(
            tooltip: 'Share Health Snapshot',
            icon: Icon(Icons.share_rounded, color: theme.colorScheme.primary),
            onPressed: () {
              context.push('/health-snapshot/create');
            },
          ),
          IconButton(
            tooltip: 'Vault Settings',
            icon: Icon(
              Icons.more_vert_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _MedicalVaultSettingsScreen(
                    onOpenGuide: () {
                      setState(() => _showGuide = true);
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => UploadReportOverlay.show(context),
        backgroundColor: theme.colorScheme.primary,
        icon: Icon(Icons.add, color: theme.colorScheme.onPrimary),
        label: Text(
          'Add Report',
          style: TextStyle(
            color: theme.colorScheme.onPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: TrendsTab(
        topWidget: const MedicalVaultCycleCard(),
        bottomWidget: _buildRecentReports(context, ref),
      ),
    );
  }

  Widget _buildRecentReports(BuildContext context, WidgetRef ref) {
    final recordsAsync = ref.watch(medicalRecordsProvider);
    final theme = Theme.of(context);

    return recordsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, stack) => const SizedBox.shrink(),
      data: (records) {
        if (records.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.15),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.description_rounded,
                    color: theme.colorScheme.primary,
                    size: 40,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No Recent Reports',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Upload a report and extract data, or manually enter biomarkers to start tracking your health trends.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.7,
                      ),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final sortedRecords = List<MedicalRecord>.from(records)
          ..sort((a, b) {
            final cmp = b.encounterDate.compareTo(a.encounterDate);
            if (cmp != 0) return cmp;
            return b.createdAt.compareTo(a.createdAt);
          });

        final recentRecords = sortedRecords.take(3).toList();

        final grouped = <DateTime, List<MedicalRecord>>{};
        for (final record in recentRecords) {
          final date = DateTime(
            record.encounterDate.year,
            record.encounterDate.month,
            record.encounterDate.day,
          );
          grouped.putIfAbsent(date, () => []).add(record);
        }

        final sortedDates = grouped.keys.toList()
          ..sort((a, b) => b.compareTo(a));

        return AnimationLimiter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: AnimationConfiguration.toStaggeredList(
              duration: const Duration(milliseconds: 400),
              childAnimationBuilder: (widget) => SlideAnimation(
                verticalOffset: 50.0,
                child: FadeInAnimation(child: widget),
              ),
              children: [
                SizedBox(height: 24),
                Divider(color: theme.primaryColor.withValues(alpha: 0.2)),
                Padding(
                  padding: const EdgeInsets.only(
                    left: 24,
                    right: 24,
                    top: 16,
                    bottom: 16,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recent Reports',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      if (records.length > 3)
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const FullTimelineScreen(),
                              ),
                            );
                          },
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(50, 30),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'View All',
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Daily Lab AI Extraction Quota Pill (shown only when AI is enabled)
                if (AiAccessService.biomarkerMode != AiFeatureMode.disabled)
                  Consumer(
                    builder: (context, ref, _) {
                      final quotaAsync = ref.watch(labAiQuotaProvider);
                      final q = quotaAsync.value;
                      if (q == null) return const SizedBox.shrink();
                      final isZero = q.remaining <= 0;
                      final isLow = q.remaining == 1 && q.dailyLimit > 1;
                      final pillColor = isZero
                          ? theme.colorScheme.error
                          : isLow
                              ? const Color(0xFFF59E0B)
                              : theme.colorScheme.primary;
                      final label = q.dailyLimit <= 0
                          ? 'AI lab extraction is temporarily paused'
                          : isZero
                              ? '0 of ${q.dailyLimit} AI lab extractions left today · Resets midnight IST'
                              : '${q.remaining} of ${q.dailyLimit} AI lab extractions left today';
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: pillColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: pillColor.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isZero
                                    ? Icons.schedule_rounded
                                    : Icons.auto_awesome_rounded,
                                size: 15,
                                color: pillColor,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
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

                ...sortedDates.map((date) {
                  final dateRecords = grouped[date]!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        child: Text(
                          DateFormat('MMMM d, yyyy').format(date),
                          style: const TextStyle(
                            fontWeight: FontWeight.w400,
                            fontSize: 14,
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
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: ReportTimelineNode(
                            report: dateRecords[i],
                            position: position,
                          ),
                        );
                      }),
                      const SizedBox(height: 16), // Gap between dates
                    ],
                  );
                }).toList(),

                const SizedBox(height: 100),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MedicalVaultSettingsScreen extends ConsumerWidget {
  final VoidCallback onOpenGuide;

  const _MedicalVaultSettingsScreen({required this.onOpenGuide});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cycleEnabled = ref.watch(periodCycleEnabledProvider);
    final accent = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Vault Settings',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
        children: [
          _buildOptionCard(
            context,
            icon: Icons.water_drop_rounded,
            accentColor: accent,
            title: 'Period Cycle Tracker',
            subtitle: cycleEnabled
                ? 'Shown in Medical Vault · Tap to open'
                : 'Hidden by default · Turn on to track cycles',
            onTap: () {
              if (cycleEnabled) {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PeriodCycleScreen()),
                );
              } else {
                ref.read(periodCycleEnabledProvider.notifier).setEnabled(true);
              }
            },
            trailing: Switch(
              value: cycleEnabled,
              activeThumbColor: accent,
              onChanged: (val) {
                ref.read(periodCycleEnabledProvider.notifier).setEnabled(val);
              },
            ),
          ),
          _buildOptionCard(
            context,
            icon: Icons.help_outline_rounded,
            accentColor: theme.colorScheme.primary,
            title: 'How Medical Vault Works',
            subtitle: 'View quick walkthrough of reports, AI & trends',
            onTap: () {
              Navigator.pop(context);
              onOpenGuide();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOptionCard(
    BuildContext context, {
    required IconData icon,
    required Color accentColor,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Material(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: accentColor, size: 26),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null)
                  trailing
                else
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.5,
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
