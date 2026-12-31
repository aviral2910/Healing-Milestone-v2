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
import '../providers/vault_access_provider.dart';
import '../widgets/upload_report_overlay.dart';
import 'trends_tab.dart';
import 'vault_access_screen.dart';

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

    final activeVault = ref.watch(activeVaultContextProvider);
    final accessSummary = ref.watch(vaultAccessSummaryProvider).value;
    final hasSharedVaults =
        (accessSummary?.accessibleVaults.isNotEmpty ?? false) ||
        activeVault != null;
    final pendingAccessCount = accessSummary?.pendingCount ?? 0;
    final isReadOnly = activeVault?.isReadOnly ?? false;

    void openVaultAccess() {
      HapticFeedback.selectionClick();
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const VaultAccessScreen()),
      );
    }

    final shouldShowOnboarding =
        activeVault == null &&
        (_showGuide ||
            (!hasSeenOnboarding &&
                !hasExistingMedicalData &&
                !recordsAsync.isLoading));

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

    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final bannerColor = isReadOnly
        ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
        : (isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A));

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: theme.colorScheme.onSurface),
        title: hasSharedVaults
            ? InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  VaultSwitcherSheet.show(
                    context,
                    onManageAccess: openVaultAccess,
                  );
                },
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          activeVault != null
                              ? activeVault.vaultTitle
                              : 'My Vault',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: primary,
                      ),
                    ],
                  ),
                ),
              )
            : Text(
                'Medical Vault',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
        actions: [
          IconButton(
            tooltip: 'Vault Menu',
            onPressed: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _MedicalVaultSettingsScreen(
                    isReadOnly: isReadOnly,
                    onOpenGuide: () {
                      setState(() => _showGuide = true);
                    },
                    onOpenFamilyAccess: openVaultAccess,
                    onShareWithDoctor: () {
                      HapticFeedback.selectionClick();
                      context.push('/health-snapshot/create');
                    },
                  ),
                ),
              );
            },
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.more_vert_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                if (pendingAccessCount > 0)
                  Positioned(
                    right: -1,
                    top: -1,
                    child: Container(
                      width: 8.5,
                      height: 8.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE56B6F),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.scaffoldBackgroundColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: isReadOnly
          ? null
          : AppGradientFab(
              onPressed: () => UploadReportOverlay.show(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Add Report',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
      body: Column(
        children: [
          if (activeVault != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 2, 16, 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: bannerColor.withValues(alpha: isDark ? 0.13 : 0.09),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: bannerColor.withValues(alpha: 0.30),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isReadOnly
                        ? Icons.visibility_outlined
                        : Icons.verified_user_outlined,
                    size: 16,
                    color: bannerColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${activeVault.vaultTitle} · ${activeVault.permissionBadgeLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(activeVaultContextProvider.notifier).state =
                          null;
                    },
                    borderRadius: BorderRadius.circular(100),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        'Back to Mine',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: TrendsTab(
              topWidget: activeVault == null
                  ? const MedicalVaultCycleCard()
                  : null,
              onUploadReport: isReadOnly
                  ? null
                  : () => UploadReportOverlay.show(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _MedicalVaultSettingsScreen extends ConsumerWidget {
  final bool isReadOnly;
  final VoidCallback onOpenGuide;
  final VoidCallback onOpenFamilyAccess;
  final VoidCallback onShareWithDoctor;

  const _MedicalVaultSettingsScreen({
    required this.isReadOnly,
    required this.onOpenGuide,
    required this.onOpenFamilyAccess,
    required this.onShareWithDoctor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cycleEnabled = ref.watch(periodCycleEnabledProvider);
    final accessSummary = ref.watch(vaultAccessSummaryProvider).value;
    final pendingCount = accessSummary?.pendingCount ?? 0;
    final sharedCount =
        (accessSummary?.sharedByMe.length ?? 0) +
        (accessSummary?.accessibleVaults.length ?? 0);
    final accent = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Vault Menu',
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
            icon: Icons.people_outline_rounded,
            accentColor: accent,
            title: 'Family & Vault Access',
            subtitle: pendingCount > 0
                ? '$pendingCount pending OTP approval${pendingCount == 1 ? '' : 's'}'
                : sharedCount > 0
                ? '$sharedCount connected family vault${sharedCount == 1 ? '' : 's'}'
                : 'Request or share Medical Vault access with OTP security',
            trailing: pendingCount > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE56B6F),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      '$pendingCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )
                : null,
            onTap: () {
              Navigator.pop(context);
              onOpenFamilyAccess();
            },
          ),
          if (!isReadOnly)
            _buildOptionCard(
              context,
              icon: Icons.share_outlined,
              accentColor: accent,
              title: 'Share with Doctor',
              subtitle: 'Create a temporary Health Snapshot link or QR code',
              onTap: () {
                Navigator.pop(context);
                onShareWithDoctor();
              },
            ),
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
