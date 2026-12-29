import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../auth/data/api_user_repository.dart';
import '../../../auth/data/auth_provider.dart';
import 'gratitude_tree.dart';

const int kTreeHistoryDays = 90;
const int _kDecayGraceDays = 3;
const int _kDecayPerDay = 5;
const int _kMinDecayFloor = 20;

/// Sparse watered event stored in Postgres: `(watered_date, gratitude_score)`.
class WateredDayEvent {
  final String wateredDate; // YYYY-MM-DD
  final int gratitudeScore;

  const WateredDayEvent({
    required this.wateredDate,
    required this.gratitudeScore,
  });

  factory WateredDayEvent.fromMap(Map<String, dynamic> map) {
    return WateredDayEvent(
      wateredDate: (map['wateredDate'] ?? map['watered_date'] ?? '') as String,
      gratitudeScore:
          ((map['gratitudeScore'] ?? map['gratitude_score'] ?? 20) as num)
              .toInt(),
    );
  }
}

/// Computed calendar-day snapshot for rendering the 90-day Tree History strip.
class TreeDaySnapshot {
  final String isoDate; // YYYY-MM-DD
  final DateTime date;
  final int? score;
  final TreeHydration hydration;
  final bool watered;
  final bool isToday;
  final bool hasData;
  final bool isUpcoming;

  const TreeDaySnapshot({
    required this.isoDate,
    required this.date,
    required this.score,
    required this.hydration,
    required this.watered,
    required this.isToday,
    required this.hasData,
    this.isUpcoming = false,
  });

  GratitudeTreeStage get stage => GratitudeTreeStage.fromScore(score ?? 20);
}

/// Computes the user's active consecutive watering streak from the 90-day snapshot list.
/// If Today isn't watered yet, counts consecutive days ending Yesterday so the active
/// streak stays encouraging until they water today.
int computeTreeWaterStreak(List<TreeDaySnapshot> items) {
  if (items.isEmpty) return 0;
  int idx = items.length - 1;
  if (!items[idx].watered) {
    idx -= 1;
  }
  int streak = 0;
  while (idx >= 0 && items[idx].watered) {
    streak += 1;
    idx -= 1;
  }
  return streak;
}

String _isoDate(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

DateTime? _parseLocalDate(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

TreeHydration _hydrationForGap(int gapDays) {
  if (gapDays <= 1) return TreeHydration.fresh;
  if (gapDays <= _kDecayGraceDays) return TreeHydration.thirsty;
  return TreeHydration.dry;
}

int _decayedScore(int baseScore, int gapDays) {
  final overdue = math.max(0, gapDays - _kDecayGraceDays);
  if (overdue > 0 && baseScore > _kMinDecayFloor) {
    return math.max(_kMinDecayFloor, baseScore - overdue * _kDecayPerDay);
  }
  return baseScore.clamp(0, 100);
}

/// Pure client-side engine: expands ONLY the sparse watered events into a full [days]-day
/// timeline, automatically calculating Fresh (Day 1), Thirsty (Days 2-3 grace), and
/// Dry (Days 4+ with -5/day decay down to floor 20) for every missed day!
List<TreeDaySnapshot> buildTreeHistoryFromWateredEvents({
  required List<WateredDayEvent> wateredDays,
  WateredDayEvent? anchor,
  required int todayScore,
  required TreeHydration todayHydration,
  required bool todayWatered,
  int days = kTreeHistoryDays,
  DateTime? now,
}) {
  final rawNow = now ?? DateTime.now();
  final today = DateTime(rawNow.year, rawNow.month, rawNow.day);
  final startDate = today.subtract(Duration(days: days - 1));

  final Map<String, int> wateredByDate = {
    for (final e in wateredDays) e.wateredDate: e.gratitudeScore.clamp(0, 100),
  };

  int? runningScore;
  DateTime? lastWateredDate;

  if (anchor != null) {
    final anchorDt = _parseLocalDate(anchor.wateredDate);
    if (anchorDt != null && anchorDt.isBefore(startDate)) {
      runningScore = anchor.gratitudeScore.clamp(0, 100);
      lastWateredDate = anchorDt;
    }
  }

  final result = <TreeDaySnapshot>[];
  for (int i = 0; i < days; i++) {
    final day = startDate.add(Duration(days: i));
    final iso = _isoDate(day);
    final isToday = i == days - 1;

    if (isToday) {
      result.add(
        TreeDaySnapshot(
          isoDate: iso,
          date: day,
          score: todayScore.clamp(0, 100),
          hydration: todayHydration,
          watered: todayWatered,
          isToday: true,
          hasData: true,
        ),
      );
      continue;
    }

    final wateredScore = wateredByDate[iso];
    if (wateredScore != null) {
      runningScore = wateredScore;
      lastWateredDate = day;
      result.add(
        TreeDaySnapshot(
          isoDate: iso,
          date: day,
          score: wateredScore,
          hydration: TreeHydration.fresh,
          watered: true,
          isToday: false,
          hasData: true,
        ),
      );
      continue;
    }

    if (runningScore == null || lastWateredDate == null) {
      result.add(
        TreeDaySnapshot(
          isoDate: iso,
          date: day,
          score: null,
          hydration: TreeHydration.fresh,
          watered: false,
          isToday: false,
          hasData: false,
        ),
      );
      continue;
    }

    final gapDays = day.difference(lastWateredDate).inDays;
    result.add(
      TreeDaySnapshot(
        isoDate: iso,
        date: day,
        score: _decayedScore(runningScore, gapDays),
        hydration: _hydrationForGap(gapDays),
        watered: false,
        isToday: false,
        hasData: true,
      ),
    );
  }

  return result;
}

/// Builds a 90-day local fallback list (used if backend hasn't deployed tree-history yet).
List<TreeDaySnapshot> buildLocalFallbackTreeHistory({
  required int todayScore,
  required TreeHydration todayHydration,
  required bool todayWatered,
  int days = kTreeHistoryDays,
  DateTime? now,
}) {
  return buildTreeHistoryFromWateredEvents(
    wateredDays: const [],
    todayScore: todayScore,
    todayHydration: todayHydration,
    todayWatered: todayWatered,
    days: days,
    now: now,
  );
}

/// Realistic 90-day UAT demo timeline generated via the EXACT same sparse-event client engine!
/// Lets you scroll back 3 full months and tap Seed, Sapling, Young, Lush, Budding, Thirsty, Dry & Bloom.
List<TreeDaySnapshot> buildUatDemoTreeHistory({
  required int todayScore,
  required TreeHydration todayHydration,
  required bool todayWatered,
  DateTime? now,
}) {
  final rawNow = now ?? DateTime.now();
  final today = DateTime(rawNow.year, rawNow.month, rawNow.day);

  // Sparse watered events: (daysAgo, scoreAfterWatering)
  // Every gap between watered days automatically renders Fresh (1d), Thirsty (2-3d), or Dry (4+d)!
  const sparsePattern = <(int, int)>[
    // ~80 days ago: planted Seed -> Sapling
    (82, 10),
    (81, 18),
    (80, 25),
    (79, 32),
    (77, 40),
    // Missed 5 days (76..72 -> Thirsty then Dry Sapling/Young!)
    (71, 45),
    (70, 52),
    (68, 60),
    (67, 68),
    // Missed 6 days (66..61 -> Thirsty then Dry Lush!)
    (60, 62),
    (59, 70),
    (58, 78),
    (56, 85),
    (55, 92),
    (54, 100), // First Full Bloom!
    (52, 100),
    (50, 100),
    // Missed 7 days (49..43 -> Thirsty -> Dry mature bare branches!)
    (42, 85),
    (41, 92),
    (40, 100),
    (38, 100),
    (36, 100),
    (34, 100),
    // Missed 6 days (33..28 -> Dry!)
    (27, 90),
    (26, 98),
    (25, 100),
    // Last 3 weeks showcase: Sapling/Young/Thirsty/Dry/Revived/Bloom close to Today
    (21, 55), // dipped cycle for easy recent inspection
    (20, 62),
    (19, 70),
    // Missed 5 days (18..14 -> Thirsty 17-16, Dry 15-14!)
    (13, 68),
    (12, 76),
    (11, 84),
    (9, 92),
    // Missed 5 days (8..4 -> Thirsty 7-6, Dry 5-4 bare mature tree!)
    (3, 88),
    (2, 95),
    (1, 100),
  ];

  final events = sparsePattern
      .map(
        (pair) => WateredDayEvent(
          wateredDate: _isoDate(today.subtract(Duration(days: pair.$1))),
          gratitudeScore: pair.$2,
        ),
      )
      .toList();

  return buildTreeHistoryFromWateredEvents(
    wateredDays: events,
    todayScore: todayScore,
    todayHydration: todayHydration,
    todayWatered: todayWatered,
    days: kTreeHistoryDays,
    now: today,
  );
}

/// Fetches the signed-in user's sparse 90-day watered events and computes the full 90-day strip locally.
final treeHistoryProvider = FutureProvider<List<TreeDaySnapshot>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];

  final todayHydration = TreeHydration.fromString(user.hydrationStatus);
  final repo = ref.read(apiUserRepositoryProvider);
  final raw = await repo.getGratitudeTreeHistory(days: kTreeHistoryDays);

  if (raw == null) {
    return buildLocalFallbackTreeHistory(
      todayScore: user.gratitudeScore,
      todayHydration: todayHydration,
      todayWatered: user.wateredToday,
    );
  }

  final rawDays = raw['wateredDays'];
  final wateredDays = rawDays is List
      ? rawDays
            .whereType<Map>()
            .map((e) => WateredDayEvent.fromMap(Map<String, dynamic>.from(e)))
            .toList()
      : <WateredDayEvent>[];

  final rawAnchor = raw['anchor'];
  final anchor = rawAnchor is Map
      ? WateredDayEvent.fromMap(Map<String, dynamic>.from(rawAnchor))
      : null;

  return buildTreeHistoryFromWateredEvents(
    wateredDays: wateredDays,
    anchor: anchor,
    todayScore: user.gratitudeScore,
    todayHydration: todayHydration,
    todayWatered: user.wateredToday,
    days: kTreeHistoryDays,
  );
});

/// Sleek, full-bleed 90-day scrollable tree memory strip beneath the Gratitude Tree.
/// Auto-scrolls to Today on load; tapping any past date previews how the tree looked on that date.
class TreeHistoryStrip extends StatefulWidget {
  final List<TreeDaySnapshot> items;
  final String selectedIsoDate;
  final ValueChanged<TreeDaySnapshot> onSelectDay;

  const TreeHistoryStrip({
    super.key,
    required this.items,
    required this.selectedIsoDate,
    required this.onSelectDay,
  });

  @override
  State<TreeHistoryStrip> createState() => _TreeHistoryStripState();
}

class _TreeHistoryStripState extends State<TreeHistoryStrip> {
  final ScrollController _scrollController = ScrollController();
  bool _didInitialScroll = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
  }

  @override
  void didUpdateWidget(covariant TreeHistoryStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_didInitialScroll && widget.items.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
    }
  }

  void _scrollToEnd() {
    if (!mounted || !_scrollController.hasClients) return;
    _didInitialScroll = true;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  IconData _iconForSnapshot(TreeDaySnapshot item) {
    if (item.hydration == TreeHydration.dry) {
      return Icons.eco_outlined;
    }
    switch (item.stage) {
      case GratitudeTreeStage.seed:
        return Icons.grain_rounded;
      case GratitudeTreeStage.sapling:
        return Icons.grass_rounded;
      case GratitudeTreeStage.youngTree:
        return Icons.park_outlined;
      case GratitudeTreeStage.lushTree:
        return Icons.park_rounded;
      case GratitudeTreeStage.blossoming:
        return Icons.filter_vintage_outlined;
      case GratitudeTreeStage.fullBloom:
        return Icons.local_florist_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.onSurfaceVariant;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    // Refined botanical semantic palette matching the Gratitude Tree itself
    final Color freshGreen = isDark
        ? const Color(0xFF4ADE80)
        : const Color(0xFF16A34A);
    final Color bloomGold = isDark
        ? const Color(0xFFF6D465)
        : const Color(0xFFCA8A04);
    final Color thirstyOlive = isDark
        ? const Color(0xFFCBB26A)
        : const Color(0xFFA18038);
    final Color dryOchre = isDark
        ? const Color(0xFFD48B54)
        : const Color(0xFFB45E2A);
    final Color waterBlue = isDark
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0284C7);

    Color semanticColorFor(TreeDaySnapshot item) {
      if (item.hydration == TreeHydration.dry) return dryOchre;
      if (item.hydration == TreeHydration.thirsty) return thirstyOlive;
      if (item.stage == GratitudeTreeStage.blossoming ||
          item.stage == GratitudeTreeStage.fullBloom) {
        return bloomGold;
      }
      return freshGreen;
    }

    final dataDaysCount = widget.items.where((d) => d.hasData).length;
    final bool isDayOneMode = dataDaysCount <= 1;

    // On Day 1 (only Today has data), show a clean 7-day forward "This Week" ritual strip
    // starting at Today instead of 6 empty dead past circles.
    final List<TreeDaySnapshot> displayItems;
    if (isDayOneMode) {
      final todayItem = widget.items.last;
      displayItems = [
        todayItem,
        for (int i = 1; i <= 6; i++)
          TreeDaySnapshot(
            isoDate: _isoDate(todayItem.date.add(Duration(days: i))),
            date: todayItem.date.add(Duration(days: i)),
            score: null,
            hydration: TreeHydration.fresh,
            watered: false,
            isToday: false,
            hasData: false,
            isUpcoming: true,
          ),
      ];
    } else {
      displayItems = widget.items;
    }

    Widget buildDayCell(TreeDaySnapshot item, int index, {double? fixedWidth}) {
      final isSelected = item.isoDate == widget.selectedIsoDate;
      final bool isDry = item.hydration == TreeHydration.dry;
      final bool showMonthHint =
          !isDayOneMode && (index == 0 || item.date.day == 1);

      final String topLabel = item.isToday
          ? 'Today'
          : (showMonthHint
                ? DateFormat('MMM').format(item.date)
                : DateFormat('E').format(item.date).substring(0, 3));

      final Color stateColor = semanticColorFor(item);

      final Color circleBg = !item.hasData
          ? (item.isUpcoming
                ? theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.03 : 0.025,
                  )
                : Colors.transparent)
          : stateColor.withValues(
              alpha: isSelected
                  ? (isDark ? 0.24 : 0.16)
                  : (isDark ? 0.13 : 0.09),
            );

      final Color circleBorder = !item.hasData
          ? hairline.withValues(alpha: item.isUpcoming ? 0.65 : 0.45)
          : stateColor.withValues(
              alpha: isSelected ? 0.90 : (isDark ? 0.34 : 0.28),
            );

      final Color iconColor = !item.hasData
          ? muted.withValues(alpha: 0.25)
          : stateColor;

      return GestureDetector(
        onTap: item.hasData
            ? () {
                HapticFeedback.selectionClick();
                widget.onSelectDay(item);
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: fixedWidth,
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
          decoration: BoxDecoration(
            color: isSelected
                ? primary.withValues(alpha: isDark ? 0.11 : 0.07)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? primary.withValues(alpha: isDark ? 0.42 : 0.34)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Top: Weekday / Month / Today + Date number
              Column(
                children: [
                  Text(
                    topLabel,
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: item.isToday || isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: item.isToday || isSelected
                          ? primary
                          : muted.withValues(
                              alpha: item.isUpcoming ? 0.62 : 0.72,
                            ),
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${item.date.day}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      fontWeight: isSelected || item.isToday
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: item.hasData
                          ? theme.colorScheme.onSurface
                          : muted.withValues(
                              alpha: item.isUpcoming ? 0.55 : 0.45,
                            ),
                      height: 1.1,
                    ),
                  ),
                ],
              ),

              // Middle: Colored Botanical Tree State Icon Circle
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: circleBg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: circleBorder,
                    width: isSelected ? 1.4 : 1.0,
                  ),
                ),
                child: !item.hasData
                    ? (item.isUpcoming
                          ? Icon(
                              Icons.water_drop_outlined,
                              size: 13,
                              color: muted.withValues(alpha: 0.28),
                            )
                          : Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: muted.withValues(alpha: 0.28),
                                shape: BoxShape.circle,
                              ),
                            ))
                    : Transform.rotate(
                        angle: isDry ? 0.55 : 0.0,
                        child: Icon(
                          _iconForSnapshot(item),
                          size: 16,
                          color: iconColor,
                        ),
                      ),
              ),

              // Bottom: Aqua Blue Watered Drop vs Quiet Missed Dot
              SizedBox(
                height: 11,
                child: Center(
                  child: !item.hasData
                      ? const SizedBox.shrink()
                      : item.watered
                      ? Icon(
                          Icons.water_drop_rounded,
                          size: 11,
                          color: waterBlue,
                        )
                      : Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: muted.withValues(alpha: 0.40),
                              width: 1,
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (isDayOneMode) {
      return SizedBox(
        height: 86,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (int i = 0; i < displayItems.length; i++) ...[
                Expanded(child: buildDayCell(displayItems[i], i)),
                if (i < displayItems.length - 1) const SizedBox(width: 4),
              ],
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 86,
      child: ListView.separated(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: displayItems.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) =>
            buildDayCell(displayItems[index], index, fixedWidth: 48),
      ),
    );
  }
}
