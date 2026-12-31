import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../../../core/services/ai_access_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../posts/data/api_hashtag_repository.dart';
import '../../data/repositories/medical_vault_repository.dart';
import '../providers/medical_vault_providers.dart';
import '../providers/vault_access_provider.dart';
import '../screens/report_detail_screen.dart';

class UploadReportOverlay extends ConsumerStatefulWidget {
  const UploadReportOverlay({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const UploadReportOverlay(),
    );
  }

  @override
  ConsumerState<UploadReportOverlay> createState() =>
      _UploadReportOverlayState();
}

class _UploadReportOverlayState extends ConsumerState<UploadReportOverlay> {
  static const List<String> _kQuickReportTags = [
    'CBC',
    'Lipid Profile',
    'Thyroid',
    'Vitamin D',
    'HbA1c',
    'LFT',
    'KFT',
    'Urine',
  ];

  static const List<String> _kQuickPrescriptionTags = [
    'General',
    'Daily Meds',
    'Follow-up',
    'Specialist',
    'Antibiotics',
  ];

  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _customTypeController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  String _category = 'report';
  final List<String> _reportTypes = [];
  List<String> _suggestedTypes = [];
  List<String> _backendTags = [];
  final List<PlatformFile> _selectedFiles = [];
  DateTime _encounterDate = DateTime.now();

  Timer? _debounce;
  bool _isLoadingTags = false;
  bool _isUploading = false;
  bool _showNotesField = false;
  bool _autoExtractWithAi = false;

  @override
  void initState() {
    super.initState();
    _customTypeController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _customTypeController.removeListener(_onInputChanged);
    _notesController.dispose();
    _customTypeController.dispose();
    super.dispose();
  }

  String _toTitleCase(String text) {
    if (text.trim().isEmpty) return '';
    return text
        .trim()
        .split(RegExp(r'\s+'))
        .map((word) {
          if (word.isEmpty) return '';
          if (word == word.toUpperCase() && word.length <= 5) return word;
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }

  bool get _canOfferAiExtract =>
      _category == 'report' &&
      _selectedFiles.isNotEmpty &&
      AiAccessService.biomarkerMode == AiFeatureMode.free;

  bool get _canSubmit =>
      !_isUploading &&
      (_reportTypes.isNotEmpty || _customTypeController.text.trim().isNotEmpty);

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      _fetchTags(query);
    });
  }

  Future<void> _fetchTags(String query) async {
    if (query.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _suggestedTypes = [];
          _backendTags = [];
          _isLoadingTags = false;
        });
      }
      return;
    }

    setState(() => _isLoadingTags = true);
    try {
      final List<String> tags;
      if (_category == 'prescription') {
        tags = await ref.read(apiHashtagRepositoryProvider).searchHashtags(query);
      } else {
        tags = await ref.read(medicalVaultRepositoryProvider).searchReportTags(query);
      }
      if (mounted) {
        setState(() {
          _backendTags = tags;
          _suggestedTypes = tags.toList();
          if (!tags.any((t) => t.toLowerCase() == query.trim().toLowerCase())) {
            _suggestedTypes.insert(0, _toTitleCase(query.trim()));
          }
          _isLoadingTags = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingTags = false);
    }
  }

  void _toggleQuickTag(String tag) {
    HapticFeedback.selectionClick();
    setState(() {
      final existingIdx = _reportTypes.indexWhere(
        (t) => t.toLowerCase() == tag.toLowerCase(),
      );
      if (existingIdx != -1) {
        _reportTypes.removeAt(existingIdx);
      } else {
        _reportTypes.add(tag);
      }
    });
  }

  void _addCustomType(String value) {
    final custom = _toTitleCase(value);
    if (custom.isEmpty) return;

    final suggestedMatch = _suggestedTypes
        .where((s) => s.toLowerCase() == custom.toLowerCase())
        .toList();
    final typeToAdd = suggestedMatch.isNotEmpty ? suggestedMatch.first : custom;
    final alreadyAdded = _reportTypes.any(
      (t) => t.toLowerCase() == typeToAdd.toLowerCase(),
    );

    setState(() {
      if (!alreadyAdded) {
        _reportTypes.add(typeToAdd);
      }
      _customTypeController.clear();
      _suggestedTypes = [];
      _backendTags = [];
    });
  }

  Future<void> _pickFiles() async {
    HapticFeedback.selectionClick();
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
    );

    if (result.isNotEmpty && mounted) {
      setState(() => _selectedFiles.addAll(result));
    }
  }

  Future<void> _captureFromCamera() async {
    HapticFeedback.selectionClick();
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      final size = await File(picked.path).length();
      setState(() {
        _selectedFiles.add(_CapturedPlatformFile(picked, size));
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open camera: $e')),
        );
      }
    }
  }

  void _removeFile(int index) {
    HapticFeedback.selectionClick();
    setState(() => _selectedFiles.removeAt(index));
  }

  void _showFullScreenPreview(int initialIndex) {
    Navigator.of(context, rootNavigator: false).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.92),
        barrierDismissible: true,
        pageBuilder: (ctx, _, __) {
          final file = _selectedFiles[initialIndex];
          final lower = file.name.toLowerCase();
          final isImage =
              lower.endsWith('.jpg') ||
              lower.endsWith('.jpeg') ||
              lower.endsWith('.png');
          final isPdf = lower.endsWith('.pdf');

          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              children: [
                Positioned.fill(
                  child: isImage && file.path != null
                      ? InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 5.0,
                          child: Center(
                            child: Image.file(
                              File(file.path!),
                              fit: BoxFit.contain,
                            ),
                          ),
                        )
                      : isPdf && file.path != null
                      ? SfPdfViewer.file(
                          File(file.path!),
                          canShowScrollHead: false,
                          canShowScrollStatus: false,
                          pageSpacing: 2,
                        )
                      : Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.insert_drive_file_rounded,
                                size: 72,
                                color: Colors.white.withValues(alpha: 0.55),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                file.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                Positioned(
                  top: MediaQuery.paddingOf(ctx).top + 12,
                  right: 14,
                  child: IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _selectDate() async {
    HapticFeedback.selectionClick();
    final picked = await showDatePicker(
      context: context,
      initialDate: _encounterDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() => _encounterDate = picked);
    }
  }

  String _formatDateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d, yyyy').format(date);
  }

  Future<void> _submit() async {
    if (_customTypeController.text.trim().isNotEmpty) {
      _addCustomType(_customTypeController.text);
    }
    if (_reportTypes.isEmpty || _isUploading) return;

    HapticFeedback.mediumImpact();
    final quota = ref.read(labAiQuotaProvider).value;
    final isAiExhausted =
        quota != null && (quota.dailyLimit <= 0 || quota.remaining <= 0);
    final shouldAutoExtract =
        _canOfferAiExtract && !isAiExhausted && _autoExtractWithAi;
    setState(() => _isUploading = true);

    try {
      final newRecord = await ref
          .read(medicalRecordsProvider.notifier)
          .uploadReport(
            files: _selectedFiles,
            reportTypes: _reportTypes,
            encounterDate: _encounterDate,
            category: _category,
            notes: _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim(),
          );

      if (!mounted) return;
      final nav = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      nav.pop();

      if (shouldAutoExtract) {
        nav.push(
          MaterialPageRoute(
            builder: (_) =>
                ReportDetailScreen(report: newRecord, autoExtract: true),
          ),
        );
      } else {
        messenger.showSnackBar(
          const SnackBar(content: Text('Saved to Medical Vault')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );
    final fieldFill = isDark
        ? theme.scaffoldBackgroundColor.withValues(alpha: 0.65)
        : theme.colorScheme.surfaceContainerLow;

    final quickTags = _category == 'prescription'
        ? _kQuickPrescriptionTags
        : _kQuickReportTags;

    final customOnlyTags = _reportTypes
        .where(
          (t) => !quickTags.any((q) => q.toLowerCase() == t.toLowerCase()),
        )
        .toList();

    final suggestionsToShow = _suggestedTypes
        .where(
          (t) => !_reportTypes.any((s) => s.toLowerCase() == t.toLowerCase()),
        )
        .toList();

    final activeVault = ref.watch(activeVaultContextProvider);
    final quota = ref.watch(labAiQuotaProvider).value;
    final isAiExhausted =
        quota != null && (quota.dailyLimit <= 0 || quota.remaining <= 0);
    final coral = isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B);
    final effectiveAutoExtract =
        _canOfferAiExtract && !isAiExhausted && _autoExtractWithAi;

    final ctaLabel = effectiveAutoExtract
        ? 'Save & Extract with AI'
        : 'Save to Vault';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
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
                // ─── Pinned Drag Handle & Header ───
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
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add to Vault',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                            if (activeVault != null) ...[
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: isDark ? 0.16 : 0.11,
                                  ),
                                  borderRadius: BorderRadius.circular(100),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      size: 12,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Saving to: ${activeVault.vaultTitle}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _isUploading
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 21,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),

                // ─── Scrollable Form Content ───
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Segmented Category Switcher (Report | Prescription)
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: fieldFill,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: hairline),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _UploadCategoryPill(
                                  label: 'Lab Report',
                                  icon: Icons.description_outlined,
                                  selected: _category == 'report',
                                  onTap: () {
                                    if (_category == 'report') return;
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _category = 'report';
                                      _reportTypes.clear();
                                      _suggestedTypes.clear();
                                      _customTypeController.clear();
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: _UploadCategoryPill(
                                  label: 'Prescription',
                                  icon: Icons.medication_outlined,
                                  selected: _category == 'prescription',
                                  onTap: () {
                                    if (_category == 'prescription') return;
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _category = 'prescription';
                                      _reportTypes.clear();
                                      _suggestedTypes.clear();
                                      _customTypeController.clear();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 18),

                        // 2. Attachments FIRST (Files / PDF + Camera — multi-file!)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Attachments',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (_selectedFiles.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _MiniAttachButton(
                                    icon: Icons.attach_file_rounded,
                                    label: 'Files',
                                    onTap: _pickFiles,
                                  ),
                                  const SizedBox(width: 8),
                                  _MiniAttachButton(
                                    icon: Icons.photo_camera_outlined,
                                    label: 'Camera',
                                    onTap: _captureFromCamera,
                                  ),
                                ],
                              )
                            else
                              Text(
                                'Optional',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        if (_selectedFiles.isEmpty)
                          Row(
                            children: [
                              Expanded(
                                child: _AttachSourceTile(
                                  icon: Icons.upload_file_rounded,
                                  title: 'Files / PDF',
                                  subtitle: 'PDF, JPG, PNG',
                                  isDark: isDark,
                                  onTap: _pickFiles,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _AttachSourceTile(
                                  icon: Icons.photo_camera_outlined,
                                  title: 'Camera',
                                  subtitle: 'Snap a photo',
                                  isDark: isDark,
                                  onTap: _captureFromCamera,
                                ),
                              ),
                            ],
                          )
                        else
                          SizedBox(
                            height: 122,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              clipBehavior: Clip.none,
                              itemCount: _selectedFiles.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                final file = _selectedFiles[index];
                                final lower = file.name.toLowerCase();
                                final isImage =
                                    lower.endsWith('.jpg') ||
                                    lower.endsWith('.jpeg') ||
                                    lower.endsWith('.png');
                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: () =>
                                            _showFullScreenPreview(index),
                                        borderRadius: BorderRadius.circular(18),
                                        child: Container(
                                          width: 104,
                                          margin: const EdgeInsets.only(top: 6),
                                          decoration: BoxDecoration(
                                            color: fieldFill,
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                            border: Border.all(color: hairline),
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              17,
                                            ),
                                            child: isImage && file.path != null
                                                ? Image.file(
                                                    File(file.path!),
                                                    fit: BoxFit.cover,
                                                    width: 104,
                                                    height: 116,
                                                  )
                                                : Padding(
                                                    padding:
                                                        const EdgeInsets.all(
                                                          10,
                                                        ),
                                                    child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        Container(
                                                          width: 38,
                                                          height: 38,
                                                          decoration: BoxDecoration(
                                                            color: primary
                                                                .withValues(
                                                                  alpha: isDark
                                                                      ? 0.16
                                                                      : 0.11,
                                                                ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  10,
                                                                ),
                                                          ),
                                                          child: Icon(
                                                            Icons
                                                                .picture_as_pdf_rounded,
                                                            size: 20,
                                                            color: primary,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          height: 8,
                                                        ),
                                                        Text(
                                                          file.name,
                                                          maxLines: 2,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          textAlign:
                                                              TextAlign.center,
                                                          style: theme
                                                              .textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                fontSize: 10.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                height: 1.2,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 0,
                                      right: -6,
                                      child: GestureDetector(
                                        onTap: () => _removeFile(index),
                                        child: Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.surface,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: hairline),
                                          ),
                                          child: Icon(
                                            Icons.close_rounded,
                                            size: 14,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),

                        const SizedBox(height: 20),

                        // 3. Report Types (1-tap starter chips + custom search/add)
                        Text(
                          _category == 'prescription'
                              ? 'Prescription For'
                              : 'Report Type',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ...quickTags.map((tag) {
                              final selected = _reportTypes.any(
                                (t) => t.toLowerCase() == tag.toLowerCase(),
                              );
                              return _SelectableTagChip(
                                label: tag,
                                selected: selected,
                                onTap: () => _toggleQuickTag(tag),
                              );
                            }),
                            ...customOnlyTags.map(
                              (tag) => _SelectableTagChip(
                                label: tag,
                                selected: true,
                                removable: true,
                                onTap: () => _toggleQuickTag(tag),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _customTypeController,
                          textCapitalization: TextCapitalization.words,
                          onChanged: _onSearchChanged,
                          onSubmitted: _addCustomType,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: _category == 'prescription'
                                ? 'Search or add custom tag...'
                                : 'Or add custom type (e.g. MRI, Vitamin B12)...',
                            hintStyle: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                            ),
                            filled: true,
                            fillColor: fieldFill,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: hairline),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: hairline),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: primary.withValues(alpha: 0.7),
                                width: 1.3,
                              ),
                            ),
                            suffixIcon: _isLoadingTags
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : _customTypeController.text.trim().isNotEmpty
                                ? IconButton(
                                    icon: Icon(
                                      Icons.add_circle_rounded,
                                      color: primary,
                                      size: 21,
                                    ),
                                    onPressed: () => _addCustomType(
                                      _customTypeController.text,
                                    ),
                                  )
                                : null,
                          ),
                        ),

                        if (suggestionsToShow.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: Row(
                              children: suggestionsToShow.map((type) {
                                final isSystem = _backendTags.contains(type);
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => _addCustomType(type),
                                      borderRadius: BorderRadius.circular(100),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSystem
                                              ? primary.withValues(
                                                  alpha: isDark ? 0.14 : 0.10,
                                                )
                                              : fieldFill,
                                          borderRadius: BorderRadius.circular(
                                            100,
                                          ),
                                          border: Border.all(
                                            color: isSystem
                                                ? primary.withValues(
                                                    alpha: 0.35,
                                                  )
                                                : hairline,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isSystem
                                                  ? Icons
                                                        .check_circle_outline_rounded
                                                  : Icons.add_rounded,
                                              size: 14,
                                              color: isSystem
                                                  ? primary
                                                  : theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              type,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: isSystem
                                                        ? primary
                                                        : theme
                                                              .colorScheme
                                                              .onSurface,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],

                        const SizedBox(height: 18),

                        // 4. Compact Date Row
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _selectDate,
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: fieldFill,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: hairline),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.calendar_today_rounded,
                                    size: 16,
                                    color: primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    _category == 'prescription'
                                        ? 'Prescription Date'
                                        : 'Report Date',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    _formatDateLabel(_encounterDate),
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.onSurface,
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
                        ),

                        // 5. Optional AI Auto-Extract Switch (OFF by default; locked when quota reached)
                        if (_canOfferAiExtract) ...[
                          const SizedBox(height: 10),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: isAiExhausted
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      final msg = quota.dailyLimit <= 0
                                          ? 'AI lab extraction is temporarily paused.'
                                          : 'Daily AI extraction limit reached (0 of ${quota.dailyLimit} left). Resets at midnight IST — you can still save your report and enter values manually.';
                                      ScaffoldMessenger.of(context)
                                        ..hideCurrentSnackBar()
                                        ..showSnackBar(
                                          SnackBar(content: Text(msg)),
                                        );
                                    }
                                  : null,
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isAiExhausted
                                      ? coral.withValues(
                                          alpha: isDark ? 0.08 : 0.05,
                                        )
                                      : primary.withValues(
                                          alpha: isDark ? 0.08 : 0.05,
                                        ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isAiExhausted
                                        ? coral.withValues(alpha: 0.25)
                                        : primary.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isAiExhausted
                                          ? Icons.schedule_rounded
                                          : Icons.auto_awesome_rounded,
                                      size: 17,
                                      color: isAiExhausted ? coral : primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isAiExhausted
                                                ? 'Daily AI limit reached'
                                                : 'Extract biomarkers with AI',
                                            style: theme.textTheme.labelLarge
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color: isAiExhausted
                                                      ? coral
                                                      : theme
                                                            .colorScheme
                                                            .onSurface,
                                                ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            isAiExhausted
                                                ? (quota.dailyLimit <= 0
                                                      ? 'Temporarily paused · Save & add values manually'
                                                      : '0 of ${quota.dailyLimit} left today · Resets midnight IST')
                                                : (quota != null
                                                      ? '${quota.remaining} of ${quota.dailyLimit} AI extractions left today'
                                                      : 'Auto-read lab values right after saving'),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                  fontSize: 11,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: effectiveAutoExtract,
                                      activeTrackColor: primary.withValues(
                                        alpha: 0.45,
                                      ),
                                      activeThumbColor: primary,
                                      onChanged: isAiExhausted
                                          ? null
                                          : (v) => setState(
                                              () => _autoExtractWithAi = v,
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],

                        // 6. Collapsible Notes
                        const SizedBox(height: 10),
                        if (!_showNotesField)
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _showNotesField = true);
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: fieldFill,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: hairline),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.notes_rounded,
                                      size: 16,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Add a note (optional)',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                    const Spacer(),
                                    Icon(
                                      Icons.add_rounded,
                                      size: 17,
                                      color: primary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        else
                          TextField(
                            controller: _notesController,
                            maxLines: 3,
                            minLines: 2,
                            autofocus: true,
                            style: theme.textTheme.bodyMedium,
                            decoration: InputDecoration(
                              hintText: 'Doctor name, lab notes, symptoms...',
                              hintStyle: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.6),
                              ),
                              filled: true,
                              fillColor: fieldFill,
                              contentPadding: const EdgeInsets.all(14),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: hairline),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: hairline),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(
                                  color: primary.withValues(alpha: 0.7),
                                  width: 1.3,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // ─── Pinned Bottom Warm-Gold Gradient CTA ───
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: hairline)),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(100),
                    child: Ink(
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: _canSubmit
                            ? AppTheme.primaryGradient(context)
                            : null,
                        color: _canSubmit
                            ? null
                            : theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.10 : 0.08,
                              ),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: InkWell(
                        onTap: _canSubmit ? _submit : null,
                        borderRadius: BorderRadius.circular(100),
                        child: Center(
                          child: _isUploading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: AppLoader.small(),
                                )
                              : Text(
                                  ctaLabel,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: _canSubmit
                                        ? theme.colorScheme.onPrimary
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.38),
                                  ),
                                ),
                        ),
                      ),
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

class _UploadCategoryPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _UploadCategoryPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          gradient: selected ? AppTheme.primaryGradient(context) : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachSourceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;
  final VoidCallback onTap;

  const _AttachSourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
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
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: isDark
                ? theme.scaffoldBackgroundColor.withValues(alpha: 0.65)
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: hairline),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 19, color: primary),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11,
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
}

class _MiniAttachButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MiniAttachButton({
    required this.icon,
    required this.label,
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
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: primary),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectableTagChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool removable;
  final VoidCallback onTap;

  const _SelectableTagChip({
    required this.label,
    required this.selected,
    this.removable = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                : isDark
                ? theme.scaffoldBackgroundColor.withValues(alpha: 0.65)
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: selected ? primary.withValues(alpha: 0.55) : hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected ? primary : theme.colorScheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              if (removable) ...[
                const SizedBox(width: 4),
                Icon(Icons.close_rounded, size: 14, color: primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

final class _CapturedPlatformFile extends PlatformFile {
  final XFile _file;
  final int _size;

  _CapturedPlatformFile(this._file, this._size);

  @override
  String get name => _file.name;

  @override
  Uri get uri => Uri.file(_file.path);

  @override
  XFile get xFile => _file;

  @override
  int? lengthSync() => _size;

  @override
  Future<int> length() => _file.length();

  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => _file.openRead();
}
