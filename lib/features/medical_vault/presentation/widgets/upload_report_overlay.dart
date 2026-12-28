import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';

import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import '../providers/medical_vault_providers.dart';
import '../providers/trends_provider.dart';

import '../../data/repositories/medical_vault_repository.dart';
import '../../../posts/data/api_hashtag_repository.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

class UploadReportOverlay extends ConsumerStatefulWidget {
  const UploadReportOverlay({super.key});

  static Future<void> show(BuildContext context) {
    return showGeneralDialog(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.transparent, // Using BackdropFilter instead
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (context, animation, secondaryAnimation) {
        return const UploadReportOverlay();
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: SlideTransition(
            position:
                Tween<Offset>(
                  begin: const Offset(0, 0.05),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          ),
        );
      },
    );
  }

  @override
  ConsumerState<UploadReportOverlay> createState() =>
      _UploadReportOverlayState();
}

class _UploadReportOverlayState extends ConsumerState<UploadReportOverlay> {
  String _toTitleCase(String text) {
    if (text.trim().isEmpty) return '';
    return text
        .trim()
        .split(RegExp(r'\s+'))
        .map((word) {
          if (word.isEmpty) return '';
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }

  String _category = 'report';
  final TextEditingController _notesController = TextEditingController();

  final _customTypeController = TextEditingController();
  List<String> _reportTypes = [];
  List<String> _suggestedTypes = [];
  List<String> _backendTags = [];
  Timer? _debounce;
  bool _isLoadingTags = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _notesController.dispose();
    _customTypeController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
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
      List<String> tags;
      if (_category == 'prescription') {
        final repo = ref.read(apiHashtagRepositoryProvider);
        tags = await repo.searchHashtags(query);
      } else {
        final repo = ref.read(medicalVaultRepositoryProvider);
        tags = await repo.searchReportTags(query);
      }
      if (mounted) {
        setState(() {
          _backendTags = tags;
          _suggestedTypes = tags.toList();
          if (!tags.any((t) => t.toLowerCase() == query.trim().toLowerCase())) {
            _suggestedTypes.insert(0, query.trim());
          }
          _isLoadingTags = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingTags = false);
    }
  }

  DateTime _encounterDate = DateTime.now();
  List<PlatformFile> _selectedFiles = [];
  bool _isUploading = false;

  void _addCustomType(String value) {
    final custom = _toTitleCase(value);
    if (custom.isEmpty) return;

    // Check if it matches a suggested type case-insensitively
    final suggestedMatch = _suggestedTypes
        .where((s) => s.toLowerCase() == custom.toLowerCase())
        .toList();
    final typeToAdd = suggestedMatch.isNotEmpty ? suggestedMatch.first : custom;

    // Check if we already have it in the selected list
    final alreadyAdded = _reportTypes.any(
      (t) => t.toLowerCase() == typeToAdd.toLowerCase(),
    );

    setState(() {
      if (!alreadyAdded) {
        _reportTypes.add(typeToAdd);
      }
      _customTypeController.clear();
    });
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
    );

    if (result.isNotEmpty) {
      setState(() {
        _selectedFiles.addAll(result);
      });
    }
  }

  void _showFullScreenGallery(int initialIndex) {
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
                      final file = _selectedFiles[initialIndex];
                      final isImage =
                          file.name.toLowerCase().endsWith('.jpg') ||
                          file.name.toLowerCase().endsWith('.jpeg') ||
                          file.name.toLowerCase().endsWith('.png');
                      if (isImage && file.path != null) {
                        return InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 5.0,
                          panEnabled: true,
                          scaleEnabled: true,
                          child: Center(
                            child: Image.file(
                              File(file.path!),
                              fit: BoxFit.contain,
                            ),
                          ),
                        );
                      }
                      if (file.path != null &&
                          file.name.toLowerCase().endsWith('.pdf')) {
                        return SfPdfViewer.file(
                          File(file.path!),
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
                              file.name,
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

  void _removeFile(int index) {
    setState(() {
      _selectedFiles.removeAt(index);
    });
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _encounterDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _encounterDate = picked;
      });
    }
  }

  Future<void> _submit() async {
    if (_customTypeController.text.trim().isNotEmpty) {
      _addCustomType(_customTypeController.text);
    }
    if (_reportTypes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one report type')),
      );
      return;
    }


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

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Uploading report...')));
      }

      // Extraction is now manual via the timeline node menu
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Report uploaded successfully! Use the menu on the report to extract data.',
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Upload failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryGlow = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Full screen glassmorphism background
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
            child: Container(
              color: theme.scaffoldBackgroundColor.withValues(alpha: 0.85),
            ),
          ),

          SafeArea(
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24.0,
                      vertical: 20.0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: theme.colorScheme.surface,
                                border: Border.all(
                                  color: theme.dividerColor.withValues(
                                    alpha: 0.2,
                                  ),
                                ),
                              ),
                              child: IconButton(
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(Icons.close_rounded, size: 24),
                                style: IconButton.styleFrom(
                                  padding: const EdgeInsets.all(12),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    theme.colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    theme.colorScheme.secondary.withValues(
                                      alpha: 0.05,
                                    ),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                border: Border.all(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.2,
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Upload Report',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 32),

                        // Category Selector
                        const SizedBox(height: 32),
                        Text(
                          'Category',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  if (_category != 'report') {
                                    setState(() {
                                      _category = 'report';
                                      _reportTypes.clear();
                                      _suggestedTypes.clear();
                                      _customTypeController.clear();
                                    });
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _category == 'report'
                                        ? primaryGlow.withValues(alpha: 0.15)
                                        : theme.colorScheme.surface,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: _category == 'report'
                                          ? primaryGlow
                                          : theme.dividerColor.withValues(
                                              alpha: 0.3,
                                            ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.description_rounded,
                                        color: _category == 'report'
                                            ? primaryGlow
                                            : theme.hintColor,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Report',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: _category == 'report'
                                              ? primaryGlow
                                              : theme.hintColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  if (_category != 'prescription') {
                                    setState(() {
                                      _category = 'prescription';
                                      _reportTypes.clear();
                                      _suggestedTypes.clear();
                                      _customTypeController.clear();
                                    });
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _category == 'prescription'
                                        ? primaryGlow.withValues(alpha: 0.15)
                                        : theme.colorScheme.surface,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: _category == 'prescription'
                                          ? primaryGlow
                                          : theme.dividerColor.withValues(
                                              alpha: 0.3,
                                            ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.medication_rounded,
                                        color: _category == 'prescription'
                                            ? primaryGlow
                                            : theme.hintColor,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Prescription',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: _category == 'prescription'
                                              ? primaryGlow
                                              : theme.hintColor,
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

                        // Report Types Input
                        Text(
                          _category == 'prescription'
                              ? 'Prescription For'
                              : 'Report Types',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Selected Tags
                        if (_reportTypes.isNotEmpty) ...[
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: Row(
                              children: _reportTypes.asMap().entries.map((
                                entry,
                              ) {
                                final index = entry.key;
                                final type = entry.value;
                                return Padding(
                                  padding: EdgeInsets.only(
                                    right: index == _reportTypes.length - 1
                                        ? 0
                                        : 8.0,
                                  ),
                                  child: Chip(
                                    label: Text(type),
                                    onDeleted: () {
                                      setState(() {
                                        _reportTypes.remove(type);
                                      });
                                    },
                                    backgroundColor: theme.colorScheme.primary
                                        .withValues(alpha: 0.2),
                                    deleteIconColor: theme.colorScheme.primary,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color: theme.colorScheme.primary
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        // Type Input Field
                        TextField(
                          controller: _customTypeController,
                          textCapitalization: TextCapitalization.words,
                          onChanged: _onSearchChanged,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            height: 1.5,
                          ),
                          decoration: InputDecoration(
                            hintText: _category == 'prescription'
                                ? 'Search tags (e.g. Daily Meds, Antibiotics)...'
                                : 'Search tags (e.g. CBC, MRI)...',
                            hintStyle: TextStyle(
                              color: theme.hintColor.withValues(alpha: 0.5),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: BorderSide.none,
                            ),
                            filled: true,
                            fillColor: theme.colorScheme.surface,
                            contentPadding: const EdgeInsets.all(20),
                            suffixIcon: _isLoadingTags
                                ? const Padding(
                                    padding: EdgeInsets.all(12.0),
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : IconButton(
                                    icon: Icon(
                                      Icons.add_circle,
                                      color: theme.colorScheme.primary,
                                    ),
                                    onPressed: () {
                                      _addCustomType(
                                        _customTypeController.text,
                                      );
                                      setState(() {
                                        _suggestedTypes = [];
                                        _backendTags = [];
                                      });
                                    },
                                  ),
                          ),
                          onSubmitted: (val) {
                            _addCustomType(val);
                            setState(() {
                              _suggestedTypes = [];
                              _backendTags = [];
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        // Suggestions horizontally scrollable
                        if (_suggestedTypes
                            .where((t) => !_reportTypes.contains(t))
                            .isNotEmpty)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            clipBehavior: Clip.none,
                            child: Row(
                              children: _suggestedTypes
                                  .where((t) => !_reportTypes.contains(t))
                                  .map((type) {
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        right: 8.0,
                                      ),
                                      child: Builder(
                                        builder: (context) {
                                          final isSystem = _backendTags
                                              .contains(type);
                                          return ActionChip(
                                            avatar: isSystem
                                                ? Icon(
                                                    Icons.check_circle_outline,
                                                    size: 16,
                                                    color: theme
                                                        .colorScheme
                                                        .primary,
                                                  )
                                                : const Icon(
                                                    Icons.add,
                                                    size: 16,
                                                    color: Colors.white,
                                                  ),
                                            label: Text(
                                              type,
                                              style: TextStyle(
                                                color: isSystem
                                                    ? theme.colorScheme.primary
                                                    : Colors.white,
                                                fontWeight: isSystem
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _reportTypes.add(type);
                                                _customTypeController.clear();
                                                _suggestedTypes = [];
                                                _backendTags = [];
                                              });
                                            },
                                            backgroundColor: isSystem
                                                ? theme.colorScheme.primary
                                                      .withValues(alpha: 0.1)
                                                : Colors.white.withValues(
                                                    alpha: 0.05,
                                                  ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              side: BorderSide(
                                                color: isSystem
                                                    ? theme.colorScheme.primary
                                                          .withValues(
                                                            alpha: 0.3,
                                                          )
                                                    : Colors.white.withValues(
                                                        alpha: 0.5,
                                                      ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    );
                                  })
                                  .toList(),
                            ),
                          ),
                        const SizedBox(height: 24),

                        // Report Date
                        Text(
                          _category == 'prescription'
                              ? 'Prescription Date'
                              : 'Report Date',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: _selectDate,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.15,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    Icons.calendar_month_rounded,
                                    color: theme.colorScheme.primary,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Date of Test / Scan',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              color: theme.hintColor.withValues(
                                                alpha: 0.7,
                                              ),
                                              fontWeight: FontWeight.w500,
                                              letterSpacing: 0.3,
                                            ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        DateFormat(
                                          'MMMM d, yyyy',
                                        ).format(_encounterDate),
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.2,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.05),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.edit_calendar_rounded,
                                    color: theme.colorScheme.onSurface,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),

                        // File Selector
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Attachments',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _pickFiles,
                              icon: const Icon(Icons.add_circle_outline),
                              label: const Text(
                                'Add Files',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // File Previews
                        if (_selectedFiles.isEmpty)
                          InkWell(
                            onTap: _pickFiles,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(40),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: theme.dividerColor.withValues(
                                    alpha: 0.3,
                                  ),
                                  style: BorderStyle.solid,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.upload_file_rounded,
                                    size: 48,
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Tap to select files',
                                    style: TextStyle(
                                      color: theme.hintColor.withValues(
                                        alpha: 0.7,
                                      ),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          SizedBox(
                            height: 140,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              clipBehavior: Clip.none,
                              itemCount: _selectedFiles.length,
                              itemBuilder: (context, index) {
                                final file = _selectedFiles[index];
                                final isImage =
                                    file.name.toLowerCase().endsWith('.jpg') ||
                                    file.name.toLowerCase().endsWith('.jpeg') ||
                                    file.name.toLowerCase().endsWith('.png');
                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Container(
                                      width: 110,
                                      margin: const EdgeInsets.only(
                                        right: 16,
                                        top: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: theme.dividerColor.withValues(
                                            alpha: 0.2,
                                          ),
                                        ),
                                        color: theme.colorScheme.surface,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.05,
                                            ),
                                            blurRadius: 10,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(20),
                                        child: isImage && file.path != null
                                            ? InkWell(
                                                onTap: () =>
                                                    _showFullScreenGallery(
                                                      index,
                                                    ),
                                                child: Image.file(
                                                  File(file.path!),
                                                  fit: BoxFit.cover,
                                                ),
                                              )
                                            : InkWell(
                                                onTap: () =>
                                                    _showFullScreenGallery(
                                                      index,
                                                    ),
                                                child: Center(
                                                  child: Icon(
                                                    Icons
                                                        .picture_as_pdf_rounded,
                                                    size: 48,
                                                    color: Colors.redAccent
                                                        .withValues(alpha: 0.8),
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 0,
                                      right: 8,
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: () => _removeFile(index),
                                          customBorder: const CircleBorder(),
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: theme.colorScheme.surface,
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.1),
                                                  blurRadius: 4,
                                                ),
                                              ],
                                            ),
                                            child: Icon(
                                              Icons.close_rounded,
                                              size: 16,
                                              color:
                                                  theme.colorScheme.onSurface,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.2)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline_rounded, size: 20, color: theme.colorScheme.primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Skip attaching files if you just want to create a manual record.',
                                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Notes Field
                        const SizedBox(height: 32),
                        Text(
                          'Notes (Optional)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _notesController,
                          maxLines: 3,
                          style: TextStyle(color: theme.colorScheme.onSurface),
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.all(16),
                            hintText:
                                'Add any additional details or instructions...',
                            hintStyle: TextStyle(color: theme.hintColor),
                            filled: true,
                            fillColor: theme.colorScheme.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.2,
                                ),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: primaryGlow),
                            ),
                          ),
                        ),

                        const SizedBox(height: 48),

                        // Submit Button
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: primaryGlow,
                              foregroundColor: theme.colorScheme.onPrimary,
                              disabledBackgroundColor: theme
                                  .colorScheme
                                  .onSurface
                                  .withValues(
                                    alpha: theme.brightness == Brightness.dark
                                        ? 0.12
                                        : 0.10,
                                  ),
                              disabledForegroundColor: theme
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.36),
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                              elevation: _isUploading ? 0 : 8,
                              shadowColor: primaryGlow.withValues(alpha: 0.35),
                            ),
                            onPressed: _isUploading ? null : _submit,
                            child: _isUploading
                                ? const SizedBox(
                                    height: 24,
                                    width: 24,
                                    child: AppLoader.small(),
                                  )
                                : const Text(
                                    'Save to Vault',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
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
