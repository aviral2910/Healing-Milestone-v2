import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/providers/feature_onboarding_provider.dart';
import '../../../../shared/widgets/app_gradient_fab.dart';
import '../../../../shared/widgets/feature_onboarding_screen.dart';
import '../../../period_cycle/presentation/providers/period_cycle_provider.dart';
import '../../../period_cycle/presentation/screens/period_cycle_screen.dart';
import '../../../period_cycle/presentation/widgets/medical_vault_cycle_card.dart';
import '../providers/medical_vault_providers.dart';
import '../widgets/upload_report_overlay.dart';
import 'trends_tab.dart';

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

    if (hasExistingMedicalData && !hasSeenOnboarding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(featureOnboardingProvider.notifier).markMedicalVaultSeen();
        }
      });
    }

    final shouldShowOnboarding =
        _showGuide ||
        (!hasSeenOnboarding &&
            !hasExistingMedicalData &&
            !recordsAsync.isLoading);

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
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: theme.colorScheme.onSurface),
        title: Text(
          'Medical Vault',
          style: theme.textTheme.titleLarge?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Share with Doctor',
            icon: Icon(
              Icons.share_outlined,
              color: theme.colorScheme.primary,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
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
      floatingActionButton: AppGradientFab(
        onPressed: () => UploadReportOverlay.show(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add Report',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: TrendsTab(
        topWidget: const MedicalVaultCycleCard(),
        onUploadReport: () => UploadReportOverlay.show(context),
      ),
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
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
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
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.11 : 0.08,
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: accentColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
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
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.6,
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
