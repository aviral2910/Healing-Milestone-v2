import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/awareness_providers.dart';
import '../../data/awareness_readiness.dart';
import '../../data/awareness_strings.dart';
import '../../domain/emergency_guide_model.dart';
import 'cpr_metronome_screen.dart';
import 'emergency_guide_detail_screen.dart';
import 'emergency_readiness_screen.dart';
import 'hands_free_guide_screen.dart';

enum _GuideFilterType { all, critical, category }

class _GuideFilter {
  final _GuideFilterType type;
  final EmergencyCategory? category;

  const _GuideFilter.all()
      : type = _GuideFilterType.all,
        category = null;

  const _GuideFilter.critical()
      : type = _GuideFilterType.critical,
        category = null;

  const _GuideFilter.category(EmergencyCategory this.category)
      : type = _GuideFilterType.category;

  @override
  bool operator ==(Object other) =>
      other is _GuideFilter &&
      other.type == type &&
      other.category == category;

  @override
  int get hashCode => Object.hash(type, category);
}

class HealthAwarenessScreen extends HookConsumerWidget {
  final ScrollController? scrollController;
  final bool isActiveTab;
  final VoidCallback? onSearchTapped;

  const HealthAwarenessScreen({
    super.key,
    this.scrollController,
    this.isActiveTab = true,
    this.onSearchTapped,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useAutomaticKeepAlive();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    final awarenessState = ref.watch(awarenessProvider);
    final contentState = ref.watch(awarenessContentProvider);
    final s = AwarenessStrings(awarenessState.language);
    final isHi = awarenessState.language == AwarenessLanguage.hi;
    final guides = contentState.guidesFor(awarenessState.language);

    final searchController = useTextEditingController();
    final searchQuery = useState('');
    final selectedFilter = useState<_GuideFilter>(const _GuideFilter.all());
    final isSearching = searchQuery.value.trim().isNotEmpty;

    final filteredGuides = guides.where((guide) {
      final q = searchQuery.value.trim().toLowerCase();
      if (q.isNotEmpty) {
        return guide.title.toLowerCase().contains(q) ||
            guide.subtitle.toLowerCase().contains(q) ||
            s.categoryLabel(guide.category).toLowerCase().contains(q);
      }
      switch (selectedFilter.value.type) {
        case _GuideFilterType.all:
          return true;
        case _GuideFilterType.critical:
          return guide.isCritical;
        case _GuideFilterType.category:
          return guide.category == selectedFilter.value.category;
      }
    }).toList();

    final filterOptions = <_GuideFilter>[
      const _GuideFilter.all(),
      const _GuideFilter.critical(),
      ...EmergencyCategory.values.map(_GuideFilter.category),
    ];

    return CustomScrollView(
      key: const PageStorageKey<String>('awareness_scroll_key'),
      controller: scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // 1. Sleek Full-Width Search Bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: TextField(
              controller: searchController,
              onChanged: (v) => searchQuery.value = v,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: s.searchHint,
                hintStyle: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.72),
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 14, right: 8),
                  child: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: primary.withValues(alpha: 0.9),
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                suffixIcon: isSearching
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          searchController.clear();
                          searchQuery.value = '';
                        },
                      )
                    : null,
                filled: true,
                fillColor: theme.colorScheme.surface,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(100),
                  borderSide: BorderSide(color: hairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(100),
                  borderSide: BorderSide(color: hairline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(100),
                  borderSide: BorderSide(color: primary.withValues(alpha: 0.7)),
                ),
              ),
            ),
          ),
        ),

        // 2. Quick Emergency Tools Strip (SOS · CPR Coach)
        if (!isSearching)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: _QuickToolTile(
                      icon: Icons.call_rounded,
                      label: 'SOS ${awarenessState.emergencyNumber}',
                      accentColor: isDark
                          ? const Color(0xFFEF4444)
                          : const Color(0xFFDC2626),
                      emphasized: true,
                      hairline: hairline,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        showEmergencySosSheet(context, ref);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickToolTile(
                      icon: Icons.favorite_rounded,
                      label: s.cprCoach,
                      accentColor: primary,
                      emphasized: false,
                      hairline: hairline,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const CprMetronomeScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

        // 3. Compact Editorial Readiness Strip (keeps guides visible above fold)
        if (!isSearching)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _CompactReadinessStrip(
                language: awarenessState.language,
                completedIds: awarenessState.completedGuideIds,
                totalGuides: guides.length,
                hairline: hairline,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const EmergencyReadinessScreen(),
                    ),
                  );
                },
              ),
            ),
          ),

        // 4. First-Aid Guides Header + Language Toggle (EN | हिं)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, isSearching ? 18 : 20, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          s.firstAidTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          '${filteredGuides.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _LanguagePill(
                  current: awarenessState.language,
                  hairline: hairline,
                  onSelected: (lang) {
                    HapticFeedback.selectionClick();
                    ref.read(awarenessProvider.notifier).setLanguage(lang);
                  },
                ),
              ],
            ),
          ),
        ),

        // 5. Category Filter Chips (hidden while searching)
        if (!isSearching)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: filterOptions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final option = filterOptions[index];
                    final isSelected = selectedFilter.value == option;
                    final isCriticalChip =
                        option.type == _GuideFilterType.critical;
                    final String label = switch (option.type) {
                      _GuideFilterType.all => isHi ? 'सभी' : 'All',
                      _GuideFilterType.critical =>
                        isHi ? 'अति आवश्यक' : 'Critical',
                      _GuideFilterType.category =>
                        s.categoryLabel(option.category!),
                    };
                    final chipAccent = isCriticalChip
                        ? const Color(0xFFE53935)
                        : primary;

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(100),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          selectedFilter.value = option;
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? chipAccent.withValues(
                                    alpha: isDark ? 0.18 : 0.12,
                                  )
                                : theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: isSelected
                                  ? chipAccent.withValues(alpha: 0.55)
                                  : hairline,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isCriticalChip) ...[
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFE53935),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: isSelected
                                      ? chipAccent
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

        // 6. Emergency Guide List
        if (filteredGuides.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
              child: Center(
                child: Text(
                  s.noGuidesFound(searchQuery.value.trim()),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final guide = filteredGuides[index];
                  final isPassed =
                      awarenessState.completedGuideIds.contains(guide.id);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _EmergencyGuideCard(
                      guide: guide,
                      isHi: isHi,
                      categoryLabel: s.categoryLabel(guide.category),
                      isPassed: isPassed,
                      hairline: hairline,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                EmergencyGuideDetailScreen(guide: guide),
                          ),
                        );
                      },
                      onHandsFreeTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => HandsFreeGuideScreen(guide: guide),
                          ),
                        );
                      },
                    ),
                  );
                },
                childCount: filteredGuides.length,
              ),
            ),
          ),

        // 7. Clean Unclipped Guideline Note at Footer
        if (!isSearching)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 100),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.verified_user_outlined,
                      size: 13,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      s.disclaimer,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.65),
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }
}

class _QuickToolTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final bool emphasized;
  final Color hairline;
  final VoidCallback onTap;

  const _QuickToolTile({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.emphasized,
    required this.hairline,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: emphasized
                ? accentColor.withValues(alpha: isDark ? 0.12 : 0.08)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: emphasized
                  ? accentColor.withValues(alpha: 0.55)
                  : hairline,
              width: emphasized ? 1.2 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: accentColor),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: emphasized
                        ? accentColor
                        : theme.colorScheme.onSurface,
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

class _CompactReadinessStrip extends StatelessWidget {
  final AwarenessLanguage language;
  final Set<String> completedIds;
  final int totalGuides;
  final Color hairline;
  final VoidCallback onTap;

  const _CompactReadinessStrip({
    required this.language,
    required this.completedIds,
    required this.totalGuides,
    required this.hairline,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final isHi = language == AwarenessLanguage.hi;
    final completed = completedIds.length;
    final progress = totalGuides > 0 ? completed / totalGuides : 0.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: hairline),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3.8,
                        backgroundColor: hairline,
                        valueColor: AlwaysStoppedAnimation<Color>(primary),
                      ),
                    ),
                    Text(
                      '$completed/$totalGuides',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: primary,
                        fontWeight: FontWeight.w800,
                        fontSize: 10.5,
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
                    Text(
                      isHi ? 'आपातकालीन तैयारी' : 'EMERGENCY READINESS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: primary,
                        letterSpacing: 1.1,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      getReadinessTier(completed, totalGuides, language),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: readinessBadges.map((badge) {
                        final unlocked = badge.isUnlocked(completedIds);
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: unlocked
                                  ? AppTheme.primaryGradient(context)
                                  : null,
                              color: unlocked
                                  ? null
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: isDark ? 0.10 : 0.07,
                                    ),
                              border: Border.all(
                                color: unlocked
                                    ? primary.withValues(alpha: 0.75)
                                    : theme.colorScheme.onSurface.withValues(
                                        alpha: isDark ? 0.24 : 0.18,
                                      ),
                                width: 1.2,
                              ),
                            ),
                            child: Icon(
                              badge.icon,
                              size: 15,
                              color: unlocked
                                  ? theme.colorScheme.onPrimary
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: isDark ? 0.72 : 0.62,
                                    ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant
                    .withValues(alpha: 0.65),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguagePill extends StatelessWidget {
  final AwarenessLanguage current;
  final Color hairline;
  final ValueChanged<AwarenessLanguage> onSelected;

  const _LanguagePill({
    required this.current,
    required this.hairline,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: AwarenessLanguage.values.map((lang) {
          final selected = lang == current;
          return GestureDetector(
            onTap: () => onSelected(lang),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: selected
                    ? primary.withValues(alpha: isDark ? 0.18 : 0.13)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(
                lang.shortLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: selected
                      ? primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _EmergencyGuideCard extends StatelessWidget {
  final EmergencyGuide guide;
  final bool isHi;
  final String categoryLabel;
  final bool isPassed;
  final Color hairline;
  final VoidCallback onTap;
  final VoidCallback onHandsFreeTap;

  const _EmergencyGuideCard({
    required this.guide,
    required this.isHi,
    required this.categoryLabel,
    required this.isPassed,
    required this.hairline,
    required this.onTap,
    required this.onHandsFreeTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final iconAccent = guide.isCritical ? guide.category.accentColor : primary;
    final stepsText = isHi
        ? '${guide.steps.length} चरण · ${guide.estimatedReadMinutes} मिनट'
        : '${guide.steps.length} steps · ${guide.estimatedReadMinutes} min';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: hairline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: iconAccent.withValues(alpha: isDark ? 0.15 : 0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: iconAccent.withValues(alpha: isDark ? 0.28 : 0.22),
                  ),
                ),
                child: Icon(guide.category.icon, color: iconAccent, size: 22),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            categoryLabel.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: iconAccent,
                              letterSpacing: 0.9,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (isPassed) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.verified_rounded,
                            size: 13,
                            color: primary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      guide.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      guide.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          stepsText,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.78),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (guide.hasMetronome) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: primary.withValues(
                                alpha: isDark ? 0.16 : 0.11,
                              ),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              '110 BPM',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: primary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Start Hands-Free Voice Guide',
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor:
                      primary.withValues(alpha: isDark ? 0.14 : 0.10),
                  shape: const CircleBorder(),
                ),
                onPressed: onHandsFreeTap,
                icon: Icon(
                  Icons.volume_up_rounded,
                  size: 18,
                  color: primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
