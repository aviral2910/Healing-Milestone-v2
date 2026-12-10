import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/period_cycle_models.dart';
import '../../data/repositories/period_cycle_repository.dart';

const String _kPeriodCycleEnabledKey = 'period_cycle_tracker_enabled';

class PeriodCycleEnabledNotifier extends Notifier<bool> {
  @override
  bool build() {
    _hydrateFromPrefs();
    return false;
  }

  Future<void> _hydrateFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getBool(_kPeriodCycleEnabledKey);
      if (cached != null) {
        state = cached;
      }
      // Sync quietly with backend settings
      final summary = await ref.read(periodCycleRepositoryProvider).getSummary();
      state = summary.settings.isEnabled;
      await prefs.setBool(_kPeriodCycleEnabledKey, summary.settings.isEnabled);
    } catch (_) {
      // Keep cached value if offline or unauthenticated
    }
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPeriodCycleEnabledKey, enabled);
      await ref
          .read(periodCycleRepositoryProvider)
          .updateSettings(isEnabled: enabled);
      ref.invalidate(periodCycleSummaryProvider);
    } catch (_) {
      // Revert only if needed; keep optimistic local preference
    }
  }
}

final periodCycleEnabledProvider =
    NotifierProvider<PeriodCycleEnabledNotifier, bool>(
      PeriodCycleEnabledNotifier.new,
    );

class PeriodCycleFocusedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void setMonth(DateTime month) {
    state = DateTime(month.year, month.month, 1);
  }

  void previousMonth() {
    state = DateTime(state.year, state.month - 1, 1);
  }

  void nextMonth() {
    state = DateTime(state.year, state.month + 1, 1);
  }
}

final periodCycleFocusedMonthProvider =
    NotifierProvider<PeriodCycleFocusedMonthNotifier, DateTime>(
      PeriodCycleFocusedMonthNotifier.new,
    );

final periodCycleSummaryProvider = FutureProvider<PeriodCycleSummary>((ref) {
  final repo = ref.watch(periodCycleRepositoryProvider);
  return repo.getSummary();
});
