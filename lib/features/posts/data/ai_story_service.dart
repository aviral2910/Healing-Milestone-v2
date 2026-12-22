import 'package:dio/dio.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:healing_milestones/core/network/api_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ai_story_service.g.dart';

class AiStoryQuota {
  final int usedToday;
  final int dailyLimit;
  final int remaining;
  final String? resetsAt;

  const AiStoryQuota({
    required this.usedToday,
    required this.dailyLimit,
    required this.remaining,
    this.resetsAt,
  });

  factory AiStoryQuota.fromJson(Map<dynamic, dynamic> json) {
    final limit = (json['dailyLimit'] as num?)?.toInt() ?? 3;
    final used = (json['usedToday'] as num?)?.toInt() ?? 0;
    final rem = (json['remaining'] as num?)?.toInt() ?? (limit - used).clamp(0, limit);
    return AiStoryQuota(
      usedToday: used,
      dailyLimit: limit,
      remaining: rem < 0 ? 0 : rem,
      resetsAt: json['resetsAt']?.toString(),
    );
  }
}

class AiStoryResult {
  final String title;
  final String content;
  final AiStoryQuota? quota;

  const AiStoryResult({
    required this.title,
    required this.content,
    this.quota,
  });
}

class AiStoryService {
  final ApiClient _apiClient;

  AiStoryService(this._apiClient);

  Future<AiStoryQuota?> fetchQuota() async {
    try {
      final res = await _apiClient.dio.get('/api/stories/ai-quota');
      if (res.data is Map) {
        return AiStoryQuota.fromJson(res.data as Map);
      }
    } catch (_) {}
    return null;
  }

  Future<AiStoryResult> generateGuidedStory({
    required String contextInfo,
    required String struggle,
    required String turningPoint,
    required String hope,
  }) async {
    String? remotePrompt;
    try {
      final p = FirebaseRemoteConfig.instance
          .getString('ai_story_system_prompt')
          .trim();
      if (p.isNotEmpty) remotePrompt = p;
    } catch (_) {}

    return _callAiDraft({
      'mode': 'guided',
      'contextInfo': contextInfo,
      'struggle': struggle,
      'turningPoint': turningPoint,
      'hope': hope,
      if (remotePrompt != null) 'systemPrompt': remotePrompt,
    });
  }

  Future<AiStoryResult> refineStoryDraft({
    required String rawDraft,
    String? rawTitle,
    String refineStyle = 'grammar',
  }) async {
    return _callAiDraft({
      'mode': 'refine',
      'rawDraft': rawDraft,
      if (rawTitle != null && rawTitle.trim().isNotEmpty)
        'rawTitle': rawTitle.trim(),
      'refineStyle': refineStyle,
    });
  }

  Future<Map<String, String>> generateStoryFromAnswers({
    required String contextInfo,
    required String struggle,
    required String turningPoint,
    required String hope,
  }) async {
    final result = await generateGuidedStory(
      contextInfo: contextInfo,
      struggle: struggle,
      turningPoint: turningPoint,
      hope: hope,
    );
    return {'title': result.title, 'content': result.content};
  }

  Future<AiStoryResult> _callAiDraft(Map<String, dynamic> body) async {
    try {
      final res = await _apiClient.dio.post(
        '/api/stories/ai-draft',
        data: body,
        options: Options(receiveTimeout: const Duration(seconds: 75)),
      );
      final data = res.data;
      if (data is Map) {
        final quota = data['quota'] is Map
            ? AiStoryQuota.fromJson(data['quota'] as Map)
            : null;
        final content = (data['content'] ?? '').toString();
        return AiStoryResult(
          title: (data['title'] ?? '').toString(),
          content: content.isNotEmpty
              ? content
              : 'Unable to generate story content at this time.',
          quota: quota,
        );
      }
      throw Exception('Unexpected response from Story AI.');
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response?.data['detail']?.toString())
          : null;
      throw Exception(
        detail ?? 'Could not generate story right now. Please try again.',
      );
    }
  }
}

@riverpod
AiStoryService aiStoryService(Ref ref) {
  return AiStoryService(ref.read(apiClientProvider));
}
