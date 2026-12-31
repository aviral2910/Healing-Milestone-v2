import 'package:healing_milestones/features/medical_vault/data/repositories/medical_vault_repository.dart';
import 'package:healing_milestones/features/medical_vault/presentation/providers/trends_provider.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'biomarker_card.dart';
import '../screens/report_detail_screen.dart';
import '../providers/medical_vault_providers.dart';
import 'package:intl/intl.dart';
import '../../data/models/medical_vault_models.dart';
import '../../data/models/biomarker_model.dart';
import '../providers/medical_vault_providers.dart';
import '../providers/vault_access_provider.dart';
import 'edit_report_overlay.dart';
import '../../../../core/services/ai_access_service.dart';
import '../../../../core/theme/app_theme.dart';

enum TimelinePosition { standalone, start, middle, end }

class ReportTimelineNode extends ConsumerWidget {
  List<BiomarkerModel> _mergeBPForDisplay(List<BiomarkerModel> original) {
    final List<BiomarkerModel> merged = [];
    final List<BiomarkerModel> sysList = [];
    final List<BiomarkerModel> diaList = [];

    for (final b in original) {
      final lowerName = b.rawName.toLowerCase();
      if (lowerName.contains('systolic')) {
        sysList.add(b);
      } else if (lowerName.contains('diastolic')) {
        diaList.add(b);
      } else {
        merged.add(b);
      }
    }

    final int pairs = sysList.length < diaList.length
        ? sysList.length
        : diaList.length;
    for (int i = 0; i < pairs; i++) {
      final sys = sysList[i];
      final dia = diaList[i];
      merged.insert(
        0,
        BiomarkerModel(
          id: sys.id,
          rawName: 'Blood Pressure',
          rawUnit: sys.rawUnit ?? 'mmHg',
          resultType: 'numeric',
          valueNumeric: null,
          valueText:
              '${sys.valueNumeric?.toInt() ?? '-'}/${dia.valueNumeric?.toInt() ?? '-'}',
          isAbnormal: (sys.isAbnormal ?? false) || (dia.isAbnormal ?? false),
          aiPredictedStandardName: 'Blood Pressure',
        ),
      );
    }

    if (sysList.length > pairs) merged.addAll(sysList.sublist(pairs));
    if (diaList.length > pairs) merged.addAll(diaList.sublist(pairs));

    return merged;
  }

  void _extractAI(
    BuildContext context,
    MedicalRecord report,
    LabAiQuota? quota,
  ) {
    final mode = AiAccessService.biomarkerMode;
    if (mode == AiFeatureMode.disabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AiAccessService.pausedMessage)),
      );
      return;
    }
    if (mode == AiFeatureMode.paid) {
      AiAccessService.showUpgradePrompt(
        context,
        featureName: 'AI Biomarker Extraction',
      );
      return;
    }
    if (quota != null && (quota.dailyLimit <= 0 || quota.remaining <= 0)) {
      final msg = quota.dailyLimit <= 0
          ? 'AI lab extraction is temporarily paused.'
          : 'Daily AI extraction limit reached (0 of ${quota.dailyLimit} left today). Resets at midnight IST — you can still add metrics manually.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ReportDetailScreen(report: report, autoExtract: true),
      ),
    );
  }

  final MedicalRecord report;
  final TimelinePosition position;
  final bool isSelected;
  final bool showEditMenu;

  const ReportTimelineNode({
    Key? key,
    required this.report,
    required this.position,
    this.isSelected = false,
    this.showEditMenu = true,
  }) : super(key: key);

  void _showFullScreenGallery(BuildContext context, int initialIndex) {
    Navigator.of(context, rootNavigator: false).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.9),
        barrierDismissible: true,
        pageBuilder: (context, _, __) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              children: [
                Positioned.fill(
                  child: Builder(
                    builder: (context) {
                      final file = report.files[initialIndex];
                      final isImage = file.fileType.startsWith('image/');

                      if (isImage) {
                        return InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 5.0,
                          panEnabled: true,
                          scaleEnabled: true,
                          child: Center(
                            child: CachedNetworkImage(
                              imageUrl: file.url,
                              fit: BoxFit.contain,
                              placeholder: (context, url) => Center(
                                child: SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: CircularProgressIndicator(
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      if (file.fileType == 'application/pdf') {
                        return SfPdfViewer.network(
                          file.url,
                          canShowScrollHead: false,
                          canShowScrollStatus: false,
                          pageSpacing: 2,
                        );
                      }

                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.insert_drive_file_rounded,
                              size: 80,
                              color: Colors.white.withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              file.fileName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 16,
                  right: 16,
                  child: IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final dotColor = theme.colorScheme.primary;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Timeline Line and Dot Column
          SizedBox(
            width: 40,
            child: CustomPaint(
              painter: _ReportTimelinePainter(
                position: position,
                color: theme.colorScheme.primary.withValues(alpha: 0.25),
                dotColor: dotColor,
              ),
            ),
          ),
          // Content Card
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24.0, right: 16.0),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.primary.withValues(alpha: 0.05)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.primary.withValues(alpha: 0.15),
                    width: isSelected ? 2 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.04),
                      blurRadius: 24,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    if (isSelected)
                      Positioned(
                        top: 0,
                        right: 16,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check,
                            size: 16,
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      ),

                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                            left: 20,
                            right: 40,
                            bottom: 8,
                          ),
                          child: report.category == 'prescription'
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.medication_rounded,
                                        size: 14,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Prescription',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: theme.colorScheme.primary,
                                            ),
                                      ),
                                    ],
                                  ),
                                )
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.description_rounded,
                                        size: 14,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Report',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: theme.colorScheme.primary,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 20, right: 40),
                          child: Text(
                            DateFormat(
                              'MMM d, yyyy',
                            ).format(report.encounterDate),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: report.reportTypes.asMap().entries.map((
                              entry,
                            ) {
                              final index = entry.key;
                              final type = entry.value;
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: index == report.reportTypes.length - 1
                                      ? 0
                                      : 8.0,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.2),
                                    ),
                                  ),
                                  child: Text(
                                    type,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Builder(
                          builder: (context) {
                            final indexedFiles = report.files
                                .asMap()
                                .entries
                                .toList();
                            final imageEntries = indexedFiles
                                .where(
                                  (e) => e.value.fileType.startsWith('image/'),
                                )
                                .toList();
                            final docEntries = indexedFiles
                                .where(
                                  (e) => !e.value.fileType.startsWith('image/'),
                                )
                                .toList();

                            Widget buildSectionHeader(
                              IconData icon,
                              int count,
                            ) {
                              return Padding(
                                padding: const EdgeInsets.only(
                                  left: 20,
                                  right: 20,
                                  bottom: 16,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Icon(
                                      icon,
                                      size: 18,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primary
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$count',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }

                            Widget buildImageItem(
                              MapEntry<int, dynamic> entry,
                              bool isLast,
                            ) {
                              final index = entry.key;
                              final file = entry.value;
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: isLast ? 0 : 12.0,
                                ),
                                child: InkWell(
                                  onTap: () =>
                                      _showFullScreenGallery(context, index),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    width: 110,
                                    height: 110,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: theme.colorScheme.primary
                                            .withValues(alpha: 0.15),
                                      ),
                                      color: theme.colorScheme.surface,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: CachedNetworkImage(
                                        imageUrl: file.url,
                                        fit: BoxFit.cover,
                                        placeholder: (context, url) =>
                                            Shimmer.fromColors(
                                              baseColor: theme
                                                  .colorScheme
                                                  .primary
                                                  .withValues(alpha: 0.1),
                                              highlightColor: theme
                                                  .colorScheme
                                                  .primary
                                                  .withValues(alpha: 0.25),
                                              child: Container(
                                                color: Colors.white,
                                              ),
                                            ),
                                        errorWidget: (context, url, error) =>
                                            const Icon(Icons.error),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }

                            Widget buildDocItem(
                              MapEntry<int, dynamic> entry,
                              bool isLast,
                            ) {
                              final index = entry.key;
                              final file = entry.value;
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: isLast ? 0 : 12.0,
                                ),
                                child: InkWell(
                                  onTap: () =>
                                      _showFullScreenGallery(context, index),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    width: 220,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: theme.colorScheme.primary
                                            .withValues(alpha: 0.15),
                                      ),
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.03),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.primary
                                                .withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.picture_as_pdf_rounded,
                                            color: theme.colorScheme.primary,
                                            size: 24,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                file.fileName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: theme
                                                          .colorScheme
                                                          .onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Document',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .primary,
                                                      fontSize: 10,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (imageEntries.isNotEmpty) ...[
                                  buildSectionHeader(
                                    Icons.image_outlined,
                                    imageEntries.length,
                                  ),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    child: Row(
                                      children: imageEntries
                                          .asMap()
                                          .entries
                                          .map((e) {
                                            return buildImageItem(
                                              e.value,
                                              e.key == imageEntries.length - 1,
                                            );
                                          })
                                          .toList(),
                                    ),
                                  ),
                                ],
                                if (imageEntries.isNotEmpty &&
                                    docEntries.isNotEmpty)
                                  const SizedBox(height: 16),
                                if (docEntries.isNotEmpty) ...[
                                  buildSectionHeader(
                                    Icons.description_rounded,
                                    docEntries.length,
                                  ),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    child: Row(
                                      children: docEntries.asMap().entries.map((
                                        e,
                                      ) {
                                        return buildDocItem(
                                          e.value,
                                          e.key == docEntries.length - 1,
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ],
                                if (report.biomarkers.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.monitor_heart_outlined,
                                              size: 16,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              'Extracted Metrics',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelMedium
                                                  ?.copyWith(
                                                    color: Theme.of(
                                                      context,
                                                    ).colorScheme.primary,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Column(
                                          children:
                                              _mergeBPForDisplay(
                                                report.biomarkers,
                                              ).take(4).map((b) {
                                                return BiomarkerCard(
                                                  biomarker: b,
                                                  compact: true,
                                                );
                                              }).toList(),
                                        ),
                                        if (_mergeBPForDisplay(
                                              report.biomarkers,
                                            ).length >
                                            4) ...[
                                          const SizedBox(height: 4),
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton(
                                              onPressed: () {
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (ctx) =>
                                                        ReportDetailScreen(
                                                          report: report,
                                                        ),
                                                  ),
                                                );
                                              },
                                              style: OutlinedButton.styleFrom(
                                                side: BorderSide(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                      .withValues(alpha: 0.5),
                                                  width: 1.5,
                                                ),
                                                backgroundColor: Theme.of(
                                                  context,
                                                ).colorScheme.surface,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 12,
                                                    ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                              ),
                                              child: Text(
                                                'View Full Report (${report.biomarkers.length} Metrics) →',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 0.3,
                                                  color: Theme.of(
                                                    context,
                                                  ).colorScheme.primary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ] else ...[
                                          const SizedBox(height: 4),
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton(
                                              onPressed: () {
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (ctx) =>
                                                        ReportDetailScreen(
                                                          report: report,
                                                        ),
                                                  ),
                                                );
                                              },
                                              style: OutlinedButton.styleFrom(
                                                side: BorderSide(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                      .withValues(alpha: 0.5),
                                                  width: 1.5,
                                                ),
                                                backgroundColor: Theme.of(
                                                  context,
                                                ).colorScheme.surface,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 12,
                                                    ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                              ),
                                              child: const Text(
                                                'Edit Metrics →',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 0.3,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                                if (report.biomarkers.isEmpty &&
                                    report.category != 'prescription' &&
                                    !report.reportTypes.any(
                                      (t) => t.toLowerCase().contains(
                                        'prescription',
                                      ),
                                    )) ...[
                                  const SizedBox(height: 20),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (report.files.isNotEmpty &&
                                            AiAccessService.biomarkerMode !=
                                                AiFeatureMode.disabled) ...[
                                          Builder(
                                            builder: (context) {
                                              final quota = ref
                                                  .watch(labAiQuotaProvider)
                                                  .value;
                                              final isExhausted =
                                                  quota != null &&
                                                  (quota.dailyLimit <= 0 ||
                                                      quota.remaining <= 0);
                                              final isDark =
                                                  theme.brightness ==
                                                  Brightness.dark;
                                              final coral = isDark
                                                  ? const Color(0xFFE56B6F)
                                                  : const Color(0xFFD1434B);

                                              return Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  InkWell(
                                                    onTap: () => _extractAI(
                                                      context,
                                                      report,
                                                      quota,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          14,
                                                        ),
                                                    child: Container(
                                                      width: double.infinity,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            vertical: 13,
                                                            horizontal: 14,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        gradient: isExhausted
                                                            ? null
                                                            : AppTheme.primaryGradient(
                                                                context,
                                                              ),
                                                        color: isExhausted
                                                            ? theme
                                                                  .colorScheme
                                                                  .onSurface
                                                                  .withValues(
                                                                    alpha: isDark
                                                                        ? 0.08
                                                                        : 0.06,
                                                                  )
                                                            : null,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              14,
                                                            ),
                                                        border: isExhausted
                                                            ? Border.all(
                                                                color: coral
                                                                    .withValues(
                                                                      alpha:
                                                                          0.28,
                                                                    ),
                                                              )
                                                            : null,
                                                      ),
                                                      child: Row(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          Icon(
                                                            isExhausted
                                                                ? Icons
                                                                      .schedule_rounded
                                                                : Icons
                                                                      .auto_awesome_rounded,
                                                            color: isExhausted
                                                                ? coral
                                                                : theme
                                                                      .colorScheme
                                                                      .onPrimary,
                                                            size: 18,
                                                          ),
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              isExhausted
                                                                  ? (quota.dailyLimit <=
                                                                            0
                                                                        ? 'AI Extraction Paused'
                                                                        : 'Daily AI Limit Reached (0/${quota.dailyLimit})')
                                                                  : 'Extract Data with AI',
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                color: isExhausted
                                                                    ? coral
                                                                    : theme
                                                                          .colorScheme
                                                                          .onPrimary,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontSize: 14,
                                                                letterSpacing:
                                                                    0.2,
                                                              ),
                                                            ),
                                                          ),
                                                          if (!isExhausted &&
                                                              quota != null) ...[
                                                            const SizedBox(
                                                              width: 8,
                                                            ),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        7,
                                                                    vertical: 2,
                                                                  ),
                                                              decoration: BoxDecoration(
                                                                color: theme
                                                                    .colorScheme
                                                                    .onPrimary
                                                                    .withValues(
                                                                      alpha:
                                                                          0.18,
                                                                    ),
                                                                borderRadius:
                                                                    BorderRadius.circular(
                                                                      100,
                                                                    ),
                                                              ),
                                                              child: Text(
                                                                '${quota.remaining}/${quota.dailyLimit}',
                                                                style: TextStyle(
                                                                  color: theme
                                                                      .colorScheme
                                                                      .onPrimary,
                                                                  fontSize: 11,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  if (isExhausted &&
                                                      quota.dailyLimit > 0)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                            top: 6,
                                                          ),
                                                      child: Text(
                                                        'Resets at midnight IST · You can still add metrics manually below.',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: theme
                                                            .textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                              color: theme
                                                                  .colorScheme
                                                                  .onSurfaceVariant,
                                                              fontSize: 11,
                                                            ),
                                                      ),
                                                    ),
                                                ],
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                        SizedBox(
                                          width: double.infinity,
                                          child: OutlinedButton(
                                            onPressed: () {
                                              Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (ctx) =>
                                                      ReportDetailScreen(
                                                        report: report,
                                                        autoExtract: false,
                                                      ),
                                                ),
                                              );
                                            },
                                            style: OutlinedButton.styleFrom(
                                              side: BorderSide(
                                                color: theme.colorScheme.primary
                                                    .withValues(alpha: 0.5),
                                                width: 1.5,
                                              ),
                                              backgroundColor:
                                                  theme.colorScheme.surface,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 12,
                                                  ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: Text(
                                              'Add Metrics Manually →',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 0.3,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                        if (report.notes != null && report.notes!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 20,
                              right: 20,
                              top: 16,
                            ),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: theme.dividerColor.withValues(
                                    alpha: 0.3,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.notes_rounded,
                                        size: 14,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Notes',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color: theme.colorScheme.primary,
                                            ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    report.notes!,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.7),
                                      fontWeight: FontWeight.w300,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (MedicalVaultRepository.addedByNames[report.id] !=
                            null)
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 20,
                              right: 20,
                              top: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.person_outline_rounded,
                                  size: 13,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.72),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Added by ${MedicalVaultRepository.addedByNames[report.id]}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.78),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (showEditMenu &&
                        !ref.watch(isActiveVaultReadOnlyProvider))
                      Positioned(
                        top: -16,
                        right: 16,
                        child: PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          padding: EdgeInsets.zero,
                          onSelected: (value) async {
                            if (value == 'extract') {
                              _extractAI(
                                context,
                                report,
                                ref.read(labAiQuotaProvider).value,
                              );
                            } else if (value == 'edit') {
                              EditReportOverlay.show(context, report);
                            } else if (value == 'delete') {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Delete Report'),
                                  content: const Text(
                                    'Are you sure you want to permanently delete this report and its files?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text(
                                        'Delete',
                                        style: TextStyle(color: Colors.red),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                try {
                                  await ref
                                      .read(medicalRecordsProvider.notifier)
                                      .deleteReport(report.id);
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          e.toString().replaceFirst(
                                            'Exception: ',
                                            '',
                                          ),
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                }
                              }
                            }
                          },
                          itemBuilder: (context) {
                            final isPrescription =
                                report.category == 'prescription' ||
                                report.reportTypes.any(
                                  (t) =>
                                      t.toLowerCase().contains('prescription'),
                                );
                            final quota = ref.read(labAiQuotaProvider).value;
                            final isExhausted =
                                quota != null &&
                                (quota.dailyLimit <= 0 || quota.remaining <= 0);
                            final coral =
                                theme.brightness == Brightness.dark
                                ? const Color(0xFFE56B6F)
                                : const Color(0xFFD1434B);
                            return [
                              if (!isPrescription &&
                                  AiAccessService.biomarkerMode !=
                                      AiFeatureMode.disabled)
                                PopupMenuItem(
                                  value: 'extract',
                                  child: Row(
                                    children: [
                                      Icon(
                                        isExhausted
                                            ? Icons.schedule_rounded
                                            : Icons.auto_awesome_rounded,
                                        color: isExhausted
                                            ? coral
                                            : theme.colorScheme.primary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        AiAccessService.biomarkerMode ==
                                                AiFeatureMode.paid
                                            ? 'Extract Data with AI • PRO'
                                            : isExhausted
                                            ? 'AI Limit Reached (0/${quota.dailyLimit})'
                                            : (quota != null
                                                  ? 'Extract with AI (${quota.remaining}/${quota.dailyLimit} left)'
                                                  : 'Extract Data with AI'),
                                        style: TextStyle(
                                          color: isExhausted
                                              ? coral
                                              : theme.colorScheme.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit Tags & Date'),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                            ];
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportTimelinePainter extends CustomPainter {
  final TimelinePosition position;
  final Color color;
  final Color dotColor;

  _ReportTimelinePainter({
    required this.position,
    required this.color,
    required this.dotColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final lineGlowPaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.4)
      ..strokeWidth = 4.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);

    final glowPaint = Paint()
      ..color = dotColor.withValues(alpha: 0.15)
      ..style = PaintingStyle.fill;

    final centerX = size.width / 2;
    // Dot is placed 24 pixels from the top of this widget
    final dotY = 24.0;

    // Draw the glow circle for the icon
    canvas.drawCircle(Offset(centerX, dotY), 16, glowPaint);

    // Draw the report icon
    final textPainter = TextPainter(textDirection: ui.TextDirection.ltr);
    textPainter.text = TextSpan(
      text: String.fromCharCode(Icons.description_rounded.codePoint),
      style: TextStyle(
        fontSize: 16.0,
        fontFamily: Icons.description_rounded.fontFamily,
        package: Icons.description_rounded.fontPackage,
        color: dotColor,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        centerX - (textPainter.width / 2),
        dotY - (textPainter.height / 2),
      ),
    );

    // Draw lines based on position
    bool drawTop = false;
    bool drawBottom = false;

    // User requested: The line should always go to the end of the card, even for standalone/end nodes
    // and disconnect between dates (handled by outer padding).
    switch (position) {
      case TimelinePosition.standalone:
        drawBottom = true;
        break;
      case TimelinePosition.start:
        drawBottom = true;
        break;
      case TimelinePosition.middle:
        drawTop = true;
        drawBottom = true;
        break;
      case TimelinePosition.end:
        drawTop = true;
        drawBottom = true;
        break;
    }

    if (drawTop) {
      canvas.drawLine(
        Offset(centerX, 0),
        Offset(centerX, dotY - 14),
        lineGlowPaint,
      );
      canvas.drawLine(Offset(centerX, 0), Offset(centerX, dotY - 14), paint);
    }
    if (drawBottom) {
      canvas.drawLine(
        Offset(centerX, dotY + 14),
        Offset(centerX, size.height),
        lineGlowPaint,
      );
      canvas.drawLine(
        Offset(centerX, dotY + 14),
        Offset(centerX, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ReportTimelinePainter oldDelegate) {
    return oldDelegate.position != position ||
        oldDelegate.color != color ||
        oldDelegate.dotColor != dotColor;
  }
}
