import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:healing_milestones/core/network/api_client.dart';
import '../models/period_cycle_models.dart';

class PeriodCycleRepository {
  final ApiClient _apiClient;

  PeriodCycleRepository(this._apiClient);

  Future<PeriodCycleSummary> getSummary({int? year, int? month}) async {
    final query = <String, dynamic>{};
    if (year != null && month != null) {
      query['year'] = year;
      query['month'] = month;
    }
    final response = await _apiClient.dio.get(
      '/api/period-cycle/summary',
      queryParameters: query.isEmpty ? null : query,
    );
    return PeriodCycleSummary.fromJson(response.data as Map<String, dynamic>);
  }

  Future<PeriodCycleSettingsModel> updateSettings({
    bool? isEnabled,
    int? defaultCycleLength,
    int? defaultPeriodLength,
  }) async {
    final body = <String, dynamic>{};
    if (isEnabled != null) body['isEnabled'] = isEnabled;
    if (defaultCycleLength != null) {
      body['defaultCycleLength'] = defaultCycleLength;
    }
    if (defaultPeriodLength != null) {
      body['defaultPeriodLength'] = defaultPeriodLength;
    }
    final response = await _apiClient.dio.patch(
      '/api/period-cycle/settings',
      data: body,
    );
    return PeriodCycleSettingsModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<PeriodCycleRecord> createCycle({
    required DateTime startDate,
    DateTime? endDate,
    String? notes,
  }) async {
    final response = await _apiClient.dio.post(
      '/api/period-cycle/cycles',
      data: {
        'startDate': formatIsoDate(startDate),
        if (endDate != null) 'endDate': formatIsoDate(endDate),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return PeriodCycleRecord.fromJson(response.data as Map<String, dynamic>);
  }

  Future<PeriodCycleRecord> updateCycle({
    required String cycleId,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    String? notes,
  }) async {
    final body = <String, dynamic>{};
    if (startDate != null) body['startDate'] = formatIsoDate(startDate);
    if (endDate != null) body['endDate'] = formatIsoDate(endDate);
    if (clearEndDate) body['clearEndDate'] = true;
    if (notes != null) body['notes'] = notes;

    final response = await _apiClient.dio.patch(
      '/api/period-cycle/cycles/$cycleId',
      data: body,
    );
    return PeriodCycleRecord.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> deleteCycle(String cycleId) async {
    await _apiClient.dio.delete('/api/period-cycle/cycles/$cycleId');
  }

  Future<PeriodDailyLogRecord> upsertDailyLog({
    required DateTime logDate,
    required String flowIntensity,
    required List<String> symptoms,
    String? mood,
    String? notes,
  }) async {
    final dateStr = formatIsoDate(logDate);
    final response = await _apiClient.dio.put(
      '/api/period-cycle/logs/$dateStr',
      data: {
        'flowIntensity': flowIntensity,
        'symptoms': symptoms,
        'mood': mood,
        'notes': notes,
      },
    );
    return PeriodDailyLogRecord.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<void> deleteDailyLog(DateTime logDate) async {
    final dateStr = formatIsoDate(logDate);
    await _apiClient.dio.delete('/api/period-cycle/logs/$dateStr');
  }
}

final periodCycleRepositoryProvider = Provider<PeriodCycleRepository>((ref) {
  return PeriodCycleRepository(ref.watch(apiClientProvider));
});
