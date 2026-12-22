import 'package:dio/dio.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:healing_milestones/core/network/api_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ai_story_service.g.dart';

class AiStoryService {
  final ApiClient _apiClient;

  AiStoryService(this._apiClient);

  Future<Map<String, String>> generateStoryFromAnswers({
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

    try {
      final res = await _apiClient.dio.post(
        '/api/stories/ai-draft',
        data: {
          'contextInfo': contextInfo,
          'struggle': struggle,
          'turningPoint': turningPoint,
          'hope': hope,
          if (remotePrompt != null) 'systemPrompt': remotePrompt,
        },
        options: Options(receiveTimeout: const Duration(seconds: 60)),
      );
      final data = res.data;
      if (data is Map) {
        return {
          'title': (data['title'] ?? '').toString(),
          'content': (data['content'] ?? '').toString().isNotEmpty
              ? data['content'].toString()
              : 'Unable to generate story content at this time.',
        };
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
