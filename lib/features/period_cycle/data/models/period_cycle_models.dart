import 'package:intl/intl.dart';

class PeriodCycleSettingsModel {
  final bool isEnabled;
  final int defaultCycleLength;
  final int defaultPeriodLength;

  const PeriodCycleSettingsModel({
    this.isEnabled = false,
    this.defaultCycleLength = 28,
    this.defaultPeriodLength = 5,
  });

  factory PeriodCycleSettingsModel.fromJson(Map<String, dynamic> json) {
    return PeriodCycleSettingsModel(
      isEnabled: json['isEnabled'] == true,
      defaultCycleLength: (json['defaultCycleLength'] as num?)?.toInt() ?? 28,
      defaultPeriodLength: (json['defaultPeriodLength'] as num?)?.toInt() ?? 5,
    );
  }

  PeriodCycleSettingsModel copyWith({
    bool? isEnabled,
    int? defaultCycleLength,
    int? defaultPeriodLength,
  }) {
    return PeriodCycleSettingsModel(
      isEnabled: isEnabled ?? this.isEnabled,
      defaultCycleLength: defaultCycleLength ?? this.defaultCycleLength,
      defaultPeriodLength: defaultPeriodLength ?? this.defaultPeriodLength,
    );
  }
}

class PeriodCyclePredictionsModel {
  final int averageCycleLength;
  final int averagePeriodLength;
  final int? currentCycleDay;
  final bool isCurrentlyOnPeriod;
  final String? activeCycleId;
  final DateTime? nextPeriodStartDate;
  final DateTime? nextPeriodEndDate;
  final int? daysUntilNextPeriod;

  const PeriodCyclePredictionsModel({
    this.averageCycleLength = 28,
    this.averagePeriodLength = 5,
    this.currentCycleDay,
    this.isCurrentlyOnPeriod = false,
    this.activeCycleId,
    this.nextPeriodStartDate,
    this.nextPeriodEndDate,
    this.daysUntilNextPeriod,
  });

  factory PeriodCyclePredictionsModel.fromJson(Map<String, dynamic> json) {
    return PeriodCyclePredictionsModel(
      averageCycleLength: (json['averageCycleLength'] as num?)?.toInt() ?? 28,
      averagePeriodLength: (json['averagePeriodLength'] as num?)?.toInt() ?? 5,
      currentCycleDay: (json['currentCycleDay'] as num?)?.toInt(),
      isCurrentlyOnPeriod: json['isCurrentlyOnPeriod'] == true,
      activeCycleId: json['activeCycleId'] as String?,
      nextPeriodStartDate: _parseDate(json['nextPeriodStartDate']),
      nextPeriodEndDate: _parseDate(json['nextPeriodEndDate']),
      daysUntilNextPeriod: (json['daysUntilNextPeriod'] as num?)?.toInt(),
    );
  }
}

class PeriodCycleRecord {
  final String id;
  final DateTime startDate;
  final DateTime? endDate;
  final int? periodLengthDays;
  final String? notes;

  const PeriodCycleRecord({
    required this.id,
    required this.startDate,
    this.endDate,
    this.periodLengthDays,
    this.notes,
  });

  factory PeriodCycleRecord.fromJson(Map<String, dynamic> json) {
    return PeriodCycleRecord(
      id: json['id'] as String,
      startDate: _parseDate(json['startDate']) ?? DateTime.now(),
      endDate: _parseDate(json['endDate']),
      periodLengthDays: (json['periodLengthDays'] as num?)?.toInt(),
      notes: json['notes'] as String?,
    );
  }

  bool containsDate(DateTime day, int defaultPeriodLength) {
    final target = DateTime(day.year, day.month, day.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final effectiveEnd = endDate != null
        ? DateTime(endDate!.year, endDate!.month, endDate!.day)
        : start.add(Duration(days: defaultPeriodLength - 1));
    return !target.isBefore(start) && !target.isAfter(effectiveEnd);
  }
}

class PeriodDailyLogRecord {
  final String id;
  final DateTime logDate;
  final String flowIntensity; // none, spotting, light, medium, heavy
  final List<String> symptoms;
  final String? mood;
  final String? notes;

  const PeriodDailyLogRecord({
    required this.id,
    required this.logDate,
    this.flowIntensity = 'none',
    this.symptoms = const [],
    this.mood,
    this.notes,
  });

  factory PeriodDailyLogRecord.fromJson(Map<String, dynamic> json) {
    final rawSymptoms = json['symptoms'];
    return PeriodDailyLogRecord(
      id: json['id'] as String,
      logDate: _parseDate(json['logDate']) ?? DateTime.now(),
      flowIntensity: (json['flowIntensity'] as String?) ?? 'none',
      symptoms: rawSymptoms is List
          ? rawSymptoms.map((e) => e.toString()).toList()
          : const [],
      mood: json['mood'] as String?,
      notes: json['notes'] as String?,
    );
  }

  bool get hasAnyEntry =>
      flowIntensity != 'none' ||
      symptoms.isNotEmpty ||
      (mood != null && mood!.isNotEmpty) ||
      (notes != null && notes!.trim().isNotEmpty);
}

class PeriodCycleSummary {
  final PeriodCycleSettingsModel settings;
  final PeriodCyclePredictionsModel predictions;
  final List<PeriodCycleRecord> cycles;
  final List<PeriodDailyLogRecord> dailyLogs;

  const PeriodCycleSummary({
    required this.settings,
    required this.predictions,
    required this.cycles,
    required this.dailyLogs,
  });

  factory PeriodCycleSummary.fromJson(Map<String, dynamic> json) {
    final rawCycles = json['cycles'] as List<dynamic>? ?? const [];
    final rawLogs = json['dailyLogs'] as List<dynamic>? ?? const [];
    return PeriodCycleSummary(
      settings: PeriodCycleSettingsModel.fromJson(
        (json['settings'] as Map<String, dynamic>?) ?? const {},
      ),
      predictions: PeriodCyclePredictionsModel.fromJson(
        (json['predictions'] as Map<String, dynamic>?) ?? const {},
      ),
      cycles: rawCycles
          .map((e) => PeriodCycleRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
      dailyLogs: rawLogs
          .map((e) => PeriodDailyLogRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  PeriodDailyLogRecord? logForDate(DateTime day) {
    final key = formatIsoDate(day);
    for (final log in dailyLogs) {
      if (formatIsoDate(log.logDate) == key) return log;
    }
    return null;
  }

  bool isLoggedPeriodDay(DateTime day) {
    for (final c in cycles) {
      if (c.containsDate(day, predictions.averagePeriodLength)) return true;
    }
    return false;
  }

  bool isPredictedPeriodDay(DateTime day) {
    final pStart = predictions.nextPeriodStartDate;
    final pEnd = predictions.nextPeriodEndDate;
    if (pStart == null || pEnd == null) return false;
    final target = DateTime(day.year, day.month, day.day);
    final s = DateTime(pStart.year, pStart.month, pStart.day);
    final e = DateTime(pEnd.year, pEnd.month, pEnd.day);
    return !target.isBefore(s) && !target.isAfter(e);
  }
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  try {
    return DateTime.parse(value.toString());
  } catch (_) {
    return null;
  }
}

String formatIsoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

class PeriodCycleConstants {
  static const List<Map<String, String>> flowOptions = [
    {'id': 'none', 'label': 'None'},
    {'id': 'spotting', 'label': 'Spotting'},
    {'id': 'light', 'label': 'Light'},
    {'id': 'medium', 'label': 'Medium'},
    {'id': 'heavy', 'label': 'Heavy'},
  ];

  static const List<Map<String, String>> symptomOptions = [
    {'id': 'cramps', 'label': 'Cramps'},
    {'id': 'fatigue', 'label': 'Fatigue'},
    {'id': 'headache', 'label': 'Headache'},
    {'id': 'bloating', 'label': 'Bloating'},
    {'id': 'back_pain', 'label': 'Back Pain'},
    {'id': 'mood_swings', 'label': 'Mood Swings'},
    {'id': 'acne', 'label': 'Acne'},
    {'id': 'cravings', 'label': 'Cravings'},
  ];

  static const List<Map<String, String>> moodOptions = [
    {'id': 'calm', 'label': 'Calm'},
    {'id': 'happy', 'label': 'Happy'},
    {'id': 'tired', 'label': 'Tired'},
    {'id': 'irritable', 'label': 'Irritable'},
    {'id': 'anxious', 'label': 'Anxious'},
    {'id': 'low', 'label': 'Low'},
  ];
}
