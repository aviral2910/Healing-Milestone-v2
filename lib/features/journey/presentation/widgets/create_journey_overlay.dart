import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/user_model.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../features/posts/data/api_hashtag_repository.dart';
import '../../../../features/posts/data/hashtag_repository.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../auth/data/auth_provider.dart';
import '../../data/models/journey_models.dart';
import '../../data/providers/journey_providers.dart';
import '../../data/providers/paginated_journey_milestones_provider.dart';
import 'visibility_picker_sheet.dart';

class CreateJourneyOverlay extends ConsumerStatefulWidget {
  final JourneyModel? initialJourney;

  const CreateJourneyOverlay({super.key, this.initialJourney});

  static Future<void> show(BuildContext context, {JourneyModel? journey}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CreateJourneyOverlay(initialJourney: journey),
    );
  }

  @override
  ConsumerState<CreateJourneyOverlay> createState() =>
      _CreateJourneyOverlayState();
}

class _CreateJourneyOverlayState extends ConsumerState<CreateJourneyOverlay> {
  static const List<String> _kPersonalStarterTags = [
    'Sleep',
    'Anxiety',
    'Rehab',
    'Recovery',
    'Fitness',
    'Nutrition',
    'Therapy',
    'Mindfulness',
  ];

  static const List<String> _kProStarterTags = [
    'Rehab',
    'Diabetes',
    'Cardiology',
    'Orthopedics',
    'Mental Health',
    'Nutrition',
    'Recovery',
    'Preventive',
  ];

  static const int _kMaxCategories = 3;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _categoryController = TextEditingController();
  final List<String> _selectedCategories = [];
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
      for (final raw in widget.initialJourney!.categories) {
        final clean = _normalizeTag(raw);
        if (clean.isNotEmpty &&
            clean != 'general' &&
            !_selectedCategories.contains(clean) &&
            _selectedCategories.length < _kMaxCategories) {
          _selectedCategories.add(clean);
        }
      }
      _visibility = widget.initialJourney!.visibility;
    }
    _titleController.addListener(_onFieldChanged);
    _categoryController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _titleController.removeListener(_onFieldChanged);
    _categoryController.removeListener(_onFieldChanged);
    _titleController.dispose();
    _categoryController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  String _normalizeTag(String raw) {
    return raw
        .replaceAll('#', '')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
  }

  String _formatTagLabel(String tag) {
    if (tag.isEmpty) return '';
    return tag
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  void _onCategoryChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    final cleanQuery = _normalizeTag(query);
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
          .map(_normalizeTag)
          .where(
            (tag) =>
                tag.contains(cleanQuery) && !_selectedCategories.contains(tag),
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

    _debounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final apiRepo = ref.read(apiHashtagRepositoryProvider);
        final results = await apiRepo.searchHashtags(cleanQuery);
        if (!mounted) return;
        setState(() {
          _suggestions = results
              .map(_normalizeTag)
              .where(
                (tag) => tag.isNotEmpty && !_selectedCategories.contains(tag),
              )
              .take(5)
              .toList();
          _isSearchingCategories = false;
        });
      } catch (_) {
        if (mounted) {
          setState(() => _isSearchingCategories = false);
        }
      }
    });
  }

  void _toggleStarterTag(String label) {
    HapticFeedback.selectionClick();
    final slug = _normalizeTag(label);
    setState(() {
      if (_selectedCategories.contains(slug)) {
        _selectedCategories.remove(slug);
      } else if (_selectedCategories.length < _kMaxCategories) {
        _selectedCategories.add(slug);
      }
    });
  }

  void _addCategory(String raw) {
    final clean = _normalizeTag(raw);
    if (clean.isEmpty) {
      _categoryController.clear();
      setState(() => _suggestions = []);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selectedCategories.contains(clean) &&
          _selectedCategories.length < _kMaxCategories) {
        _selectedCategories.add(clean);
      }
      _categoryController.clear();
      _suggestions = [];
      _isSearchingCategories = false;
    });
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty || _isSubmitting) return;

    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();

    // Auto-commit any custom category typed into the field so nothing is silently lost.
    final finalCategories = List<String>.from(_selectedCategories);
    final pendingTag = _normalizeTag(_categoryController.text);
    if (pendingTag.isNotEmpty &&
        !finalCategories.contains(pendingTag) &&
        finalCategories.length < _kMaxCategories) {
      finalCategories.add(pendingTag);
    }
    if (finalCategories.isEmpty) {
      finalCategories.add('general');
    }

    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(journeyRepositoryProvider);
      if (widget.initialJourney != null) {
        await repo.updateJourney(
          widget.initialJourney!.id,
          title,
          finalCategories,
          _visibility,
        );
      } else {
        await repo.createJourney(title, finalCategories, _visibility);
      }

      ref.invalidate(myJourneysProvider);
      ref.invalidate(paginatedJourneyMilestonesProvider);
      ref.invalidate(recommendedMilestonesProvider);
      ref.invalidate(followingMilestonesProvider);
      ref.invalidate(myFloatingMilestonesProvider);

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to save journey: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isDoctor =
        user?.role == UserRole.healthcareProfessional ||
        user?.role == UserRole.organization;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final isEditing = widget.initialJourney != null;

    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );
    final fieldFill = isDark
        ? theme.scaffoldBackgroundColor.withValues(alpha: 0.65)
        : theme.colorScheme.surfaceContainerLow;

    final starterTags = isDoctor ? _kProStarterTags : _kPersonalStarterTags;
    final starterSlugs = starterTags.map(_normalizeTag).toSet();
    final customSelected = _selectedCategories
        .where((tag) => !starterSlugs.contains(tag))
        .toList();

    final bool canSubmit =
        !_isSubmitting && _titleController.text.trim().isNotEmpty;
    final bool atCategoryLimit = _selectedCategories.length >= _kMaxCategories;

    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = (screenHeight - keyboardInset).clamp(
      280.0,
      screenHeight * 0.88,
    );

    final String headerTitle = isEditing
        ? (isDoctor ? 'Edit Care Program' : 'Edit Journey')
        : (isDoctor ? 'New Care Program' : 'Start a Journey');
    final String headerSubtitle = isDoctor
        ? 'Organize recovery tracks, guides, or case series'
        : 'Group check-ins around one healing goal';
    final String ctaLabel = isEditing
        ? 'Save Changes'
        : (isDoctor ? 'Create Program' : 'Create Journey');

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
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
                  padding: const EdgeInsets.fromLTRB(22, 14, 12, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerTitle,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              headerSubtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _isSubmitting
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
                    padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Journey / Program Name
                        Text(
                          isDoctor ? 'Program Name' : 'Journey Name',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 7),
                        TextField(
                          controller: _titleController,
                          maxLength: 50,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            hintText: isDoctor
                                ? 'e.g. Post-Op Knee Recovery, Diabetes Care'
                                : 'e.g. Mental Health Reset, Knee Rehab',
                            hintStyle: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.5),
                            ),
                            counterStyle: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                              fontSize: 11,
                            ),
                            filled: true,
                            fillColor: fieldFill,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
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
                                color: primary.withValues(alpha: 0.75),
                                width: 1.4,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // 2. Categories (1-tap starter chips + custom add)
                        Row(
                          children: [
                            Text(
                              'Categories',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _selectedCategories.isEmpty
                                  ? 'Optional · up to $_kMaxCategories'
                                  : '${_selectedCategories.length}/$_kMaxCategories selected',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: _selectedCategories.isNotEmpty
                                    ? primary
                                    : theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.7),
                                fontWeight: FontWeight.w600,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ...starterTags.map((label) {
                              final slug = _normalizeTag(label);
                              final selected = _selectedCategories.contains(
                                slug,
                              );
                              final disabled = !selected && atCategoryLimit;
                              return _CategoryChipPill(
                                label: label,
                                selected: selected,
                                disabled: disabled,
                                isDark: isDark,
                                onTap: () => _toggleStarterTag(label),
                              );
                            }),
                            ...customSelected.map((slug) {
                              return _CategoryChipPill(
                                label: '#${_formatTagLabel(slug)}',
                                selected: true,
                                removable: true,
                                isDark: isDark,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(
                                    () => _selectedCategories.remove(slug),
                                  );
                                },
                              );
                            }),
                          ],
                        ),

                        if (!atCategoryLimit) ...[
                          const SizedBox(height: 11),
                          TextField(
                            controller: _categoryController,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.done,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[a-zA-Z0-9\s]'),
                              ),
                            ],
                            onChanged: _onCategoryChanged,
                            onSubmitted: _addCategory,
                            decoration: InputDecoration(
                              hintText: 'Or type a custom category...',
                              hintStyle: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.55),
                                fontSize: 13.5,
                              ),
                              prefixText: '# ',
                              prefixStyle: theme.textTheme.bodyMedium?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w700,
                              ),
                              filled: true,
                              fillColor: fieldFill,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: hairline),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: hairline),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: primary.withValues(alpha: 0.75),
                                  width: 1.3,
                                ),
                              ),
                              suffixIcon: _isSearchingCategories
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: AppLoader.small(),
                                      ),
                                    )
                                  : _categoryController.text.trim().isNotEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: TextButton(
                                        onPressed: () => _addCategory(
                                          _categoryController.text,
                                        ),
                                        style: TextButton.styleFrom(
                                          foregroundColor: primary,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: const Text(
                                          '+ Add',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                          if (_suggestions.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(top: 6),
                              decoration: BoxDecoration(
                                color: fieldFill,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: hairline),
                              ),
                              child: Column(
                                children: _suggestions.map((suggestion) {
                                  return InkWell(
                                    onTap: () => _addCategory(suggestion),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            '#',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: primary,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              _formatTagLabel(suggestion),
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                          Icon(
                                            Icons.add_rounded,
                                            size: 16,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                        ],

                        const SizedBox(height: 18),

                        // 3. Visibility Selector (reuses VisibilityPickerSheet)
                        Text(
                          'Visibility',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () async {
                              HapticFeedback.selectionClick();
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
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: fieldFill,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: hairline),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: primary.withValues(
                                        alpha: isDark ? 0.14 : 0.10,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      visibilityIcon(_visibility),
                                      size: 18,
                                      color: primary,
                                    ),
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
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          visibilitySubtitle(
                                            _visibility,
                                            isJourney: true,
                                            isProMode: isDoctor,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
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
                                      color: primary.withValues(
                                        alpha: isDark ? 0.14 : 0.10,
                                      ),
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Change',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: primary,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 11.5,
                                              ),
                                        ),
                                        const SizedBox(width: 2),
                                        Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 15,
                                          color: primary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ─── Pinned Warm-Gold Gradient Pill CTA ───
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: hairline)),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(100),
                    child: Ink(
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: canSubmit
                            ? AppTheme.primaryGradient(context)
                            : null,
                        color: canSubmit
                            ? null
                            : theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.10 : 0.08,
                              ),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: InkWell(
                        onTap: canSubmit ? _submit : null,
                        borderRadius: BorderRadius.circular(100),
                        child: Center(
                          child: _isSubmitting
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
                                    color: canSubmit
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

class _CategoryChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final bool disabled;
  final bool removable;
  final bool isDark;
  final VoidCallback onTap;

  const _CategoryChipPill({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
    this.disabled = false,
    this.removable = false,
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
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? primary.withValues(alpha: isDark ? 0.18 : 0.12)
                : isDark
                ? theme.scaffoldBackgroundColor.withValues(alpha: 0.6)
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
                  color: selected
                      ? primary
                      : disabled
                      ? theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.35,
                        )
                      : theme.colorScheme.onSurface.withValues(alpha: 0.85),
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
              if (removable) ...[
                const SizedBox(width: 5),
                Icon(Icons.close_rounded, size: 14, color: primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
