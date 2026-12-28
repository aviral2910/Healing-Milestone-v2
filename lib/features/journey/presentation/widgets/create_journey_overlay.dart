import 'dart:ui';
import 'dart:async';
import 'package:flutter/services.dart';
import '../../../../features/posts/data/api_hashtag_repository.dart';
import '../../../../features/posts/data/hashtag_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/providers/journey_providers.dart';
import '../../data/providers/paginated_journey_milestones_provider.dart';
import '../../data/models/journey_models.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../../core/models/user_model.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'visibility_picker_sheet.dart';

class CreateJourneyOverlay extends ConsumerStatefulWidget {
  final JourneyModel? initialJourney;

  const CreateJourneyOverlay({Key? key, this.initialJourney}) : super(key: key);

  static Future<void> show(BuildContext context, {JourneyModel? journey}) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (context, animation, secondaryAnimation) {
        return CreateJourneyOverlay(initialJourney: journey);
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
  ConsumerState<CreateJourneyOverlay> createState() => _CreateJourneyOverlayState();
}

class _CreateJourneyOverlayState extends ConsumerState<CreateJourneyOverlay> {

String _toTitleCase(String text) {
  if (text.trim().isEmpty) return '';
  return text.trim().split(RegExp(r'\s+')).map((word) {
    if (word.isEmpty) return '';
    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  }).join(' ');
}

  final _titleController = TextEditingController();
  final _categoryController = TextEditingController();
  List<String> _selectedCategories = [];
  List<String> _suggestions = [];
  bool _isSearchingCategories = false;
  Timer? _debounce;
  MilestoneVisibility _visibility = MilestoneVisibility.public;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialJourney != null) {
      _titleController.text = widget.initialJourney!.title;
      _selectedCategories = List.from(widget.initialJourney!.categories);
      _visibility = widget.initialJourney!.visibility;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

    void _onCategoryChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    final cleanQuery = query.toLowerCase().trim();

    if (cleanQuery.isEmpty) {
      setState(() {
        _suggestions = [];
        _isSearchingCategories = false;
      });
      return;
    }

    final trendingAsync = ref.read(trendingHashtagsProvider);
    List<String> localMatches = [];
    if (trendingAsync.hasValue && trendingAsync.value != null) {
      localMatches = trendingAsync.value!
          .where(
            (tag) => tag.startsWith(cleanQuery) && !_selectedCategories.contains(tag),
          )
          .take(4)
          .toList();
    }

    if (localMatches.isNotEmpty) {
      setState(() {
        _suggestions = localMatches;
        _isSearchingCategories = false;
      });
      return;
    }

    setState(() => _isSearchingCategories = true);

    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final apiRepo = ref.read(apiHashtagRepositoryProvider);
        final results = await apiRepo.searchHashtags(cleanQuery);
        
        if (mounted) {
          setState(() {
            _suggestions = results.where((tag) => !_selectedCategories.contains(tag)).toList();
            _isSearchingCategories = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isSearchingCategories = false);
        }
      }
    });
  }

  void _addCategory(String query) {
    final cleanQuery = query.toLowerCase().trim();
    if (cleanQuery.isNotEmpty && !_selectedCategories.contains(cleanQuery) && _selectedCategories.length < 3) {
      setState(() {
        _selectedCategories.add(cleanQuery);
        _categoryController.clear();
        _suggestions = [];
        _isSearchingCategories = false;
      });
    } else {
        _categoryController.clear();
        setState(() {
            _suggestions = [];
        });
    }
  }

  JourneyType _selectedType = JourneyType.personal;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isDoctor = user?.role == UserRole.healthcareProfessional || user?.role == UserRole.organization;
    final Color authorityColor = const Color(0xFF00B4D8);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isEditing = widget.initialJourney != null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // Full screen glassmorphism background
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
            child: Container(
              color: theme.scaffoldBackgroundColor.withValues(alpha: 0.75),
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
                                isEditing ? 'Edit Folder' : 'New Folder',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 60),

                        // Title
                        Text(
                          isEditing ? 'Update Journey' : 'New Journey',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 40),

                        // Journey Title Input
                        Text(
                          'Journey Name',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _titleController,
                          onChanged: (_) => setState(() {}),
                          maxLength: 25,
                          autofocus:
                              !isEditing, // Focus instantly so they find it
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: 'e.g. Mental Health Reset',
                            hintStyle: TextStyle(
                              fontWeight: FontWeight.normal,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.5),
                            ),
                            counterStyle: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.5,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: theme.colorScheme.primary,
                                width: 1,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 18,
                            ),
                            filled: true,
                            fillColor: theme.colorScheme.surface,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Category Input
                        Text(
                          'Category (Optional)',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Selected Tags Chips
                        if (_selectedCategories.isNotEmpty) ...[
                          Wrap(
                            spacing: 8.0,
                            runSpacing: 8.0,
                            children: _selectedCategories.map((tag) {
                              return Chip(
                                label: Text(
                                  '#$tag',
                                  style: TextStyle(
                                    color: theme.colorScheme.primary.computeLuminance() > 0.25 ? Colors.black : Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                backgroundColor: theme.primaryColor,
                                deleteIconColor: theme.colorScheme.primary.computeLuminance() > 0.25 ? Colors.black : Colors.white,
                                onDeleted: () {
                                  setState(() {
                                    _selectedCategories.remove(tag);
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                        ],
                        
                        // Tag Input
                        if (_selectedCategories.length < 3)
                          TextField(
                            controller: _categoryController,
                            textCapitalization: TextCapitalization.words,
                            style: theme.textTheme.bodyLarge,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s]')),
                            ],
                            decoration: InputDecoration(
                              hintText: _selectedCategories.isEmpty ? 'Search or add category' : 'Add another category',
                              hintStyle: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                              ),
                              prefixText: '# ',
                              prefixStyle: TextStyle(
                                color: theme.primaryColor,
                                fontWeight: FontWeight.bold,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: theme.dividerColor.withValues(alpha: 0.5)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: theme.dividerColor.withValues(alpha: 0.5)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: theme.colorScheme.primary, width: 1),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                              filled: true,
                              fillColor: theme.colorScheme.surface,
                              suffixIcon: _isSearchingCategories
                                  ? const Padding(
                                      padding: EdgeInsets.all(12.0),
                                      child: SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: AppLoader.small(),
                                      ),
                                    )
                                  : null,
                            ),
                            onChanged: _onCategoryChanged,
                            onSubmitted: _addCategory,
                          ),
                          
                        // Suggestions Dropdown
                        if (_suggestions.isNotEmpty && _selectedCategories.length < 3)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: theme.cardColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: theme.dividerColor),
                            ),
                            child: Column(
                              children: _suggestions.map((suggestion) {
                                return Material(
                                  color: Colors.transparent,
                                  child: ListTile(
                                    dense: true,
                                    title: Text(
                                      '#$suggestion',
                                      style: TextStyle(color: theme.colorScheme.onSurface),
                                    ),
                                    onTap: () {
                                      _addCategory(suggestion);
                                    },
                                  ),
                                );
                              }).toList(),
                            ),
                          ),


                        const SizedBox(height: 24),
                        Text(
                          'Visibility',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () async {
                              FocusScope.of(context).unfocus();
                              final picked = await showVisibilityPickerSheet(
                                context,
                                current: _visibility,
                                isJourney: true,
                                isProMode: isDoctor,
                              );
                              if (picked != null && mounted) {
                                setState(() => _visibility = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: theme.dividerColor.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    visibilityIcon(_visibility),
                                    size: 20,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          visibilityLabel(_visibility),
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          visibilitySubtitle(
                                            _visibility,
                                            isJourney: true,
                                            isProMode: isDoctor,
                                          ),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                                fontSize: 12,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Change',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color:
                                                    theme.colorScheme.primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(width: 2),
                                        Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 16,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 60),

                        // Submit Button
                        SizedBox(
                          width: double.infinity,
                          child: Consumer(
                            builder: (context, ref, child) {
                              final canSubmit = !_isSubmitting &&
                                  _titleController.text.trim().isNotEmpty;
                              return FilledButton(
                                onPressed: !canSubmit
                                    ? null
                                    : () async {
                                        if (_titleController.text
                                            .trim()
                                            .isEmpty)
                                          return;

                                        setState(() => _isSubmitting = true);
                                        try {
                                          final repo = ref.read(
                                            journeyRepositoryProvider,
                                          );
                                          if (isEditing) {
                                            await repo.updateJourney(
                                              widget.initialJourney!.id,
                                              _titleController.text.trim(),
                                              _selectedCategories.isEmpty ? ['General'] : _selectedCategories,
                                              _visibility,
                                            );
                                          } else {
                                            await repo.createJourney(
                                              _titleController.text.trim(),
                                              _selectedCategories.isEmpty ? ['General'] : _selectedCategories,
                                              _visibility,
                                            );
                                          }
                                          ref.invalidate(myJourneysProvider);
                                          ref.invalidate(
                                            paginatedJourneyMilestonesProvider,
                                          );
                                          ref.invalidate(recommendedMilestonesProvider);
      ref.invalidate(followingMilestonesProvider);
                                          ref.invalidate(
                                            myFloatingMilestonesProvider,
                                          );
                                          if (context.mounted) {
                                            Navigator.of(context).pop();
                                          }
                                        } catch (e) {
                                          setState(() => _isSubmitting = false);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Failed to save journey: $e',
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                style: FilledButton.styleFrom(
                                  backgroundColor: theme.colorScheme.primary,
                                  foregroundColor: theme.colorScheme.onPrimary,
                                  disabledBackgroundColor: theme
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: isDark ? 0.12 : 0.10),
                                  disabledForegroundColor: theme
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.36),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 20,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  elevation: canSubmit ? 8 : 0,
                                  shadowColor: theme.colorScheme.primary
                                      .withValues(alpha: 0.35),
                                ),
                                child: _isSubmitting
                                    ? const SizedBox(
                                        height: 24,
                                        width: 24,
                                        child: const AppLoader.small(),
                                      )
                                    : Text(
                                        isEditing
                                            ? 'Save Changes'
                                            : 'Create Journey',
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                              );
                            },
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
