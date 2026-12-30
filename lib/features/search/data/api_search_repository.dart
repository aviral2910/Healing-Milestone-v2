import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/models/user_model.dart';
import '../../../core/models/story_model.dart';
import '../../../core/models/global_search_result.dart';
import '../../../features/journey/data/models/journey_models.dart';

final apiSearchRepositoryProvider = Provider<ApiSearchRepository>((ref) {
  return ApiSearchRepository(apiClient: ref.watch(apiClientProvider));
});

class ApiSearchRepository {
  final ApiClient _apiClient;

  ApiSearchRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  Dio get _dio => _apiClient.dio;

  Future<GlobalSearchResult> globalSearch(String query) async {
    try {
      final response = await _dio.get('/api/search/global?q=$query');
      final data = response.data;
      
      final people = (data['people'] as List<dynamic>?)
          ?.map((e) => UserModel.fromMap(e))
          .toList() ?? [];
          
      final tags = (data['tags'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList() ?? [];
          
      final stories = (data['stories'] as List<dynamic>?)
          ?.map((e) => _mapApiToStoryModel(e))
          .toList() ?? [];

      final journeys = (data['journeys'] as List<dynamic>?)
          ?.map((e) => JourneyModel.fromJson(e))
          .toList() ?? [];

      return GlobalSearchResult(
        people: people,
        tags: tags,
        stories: stories,
        journeys: journeys,
      );
    } catch (e) {
      print('Error in global search: $e');
      return GlobalSearchResult(people: [], tags: [], stories: [], journeys: []);
    }
  }


  Future<List<UserModel>> searchPeople(String query, {int skip = 0, int limit = 20}) async {
    try {
      final response = await _dio.get('/api/search/people?q=$query&skip=$skip&limit=$limit');
      final data = response.data as List<dynamic>;
      return data.map((e) => UserModel.fromMap(e)).toList();
    } catch (e) {
      print('Error in searchPeople: $e');
      return [];
    }
  }

  Future<List<StoryModel>> searchStories(String query, {int skip = 0, int limit = 20}) async {
    try {
      final response = await _dio.get('/api/search/stories?q=$query&skip=$skip&limit=$limit');
      final data = response.data as List<dynamic>;
      return data.map((e) => _mapApiToStoryModel(e)).toList();
    } catch (e) {
      print('Error in searchStories: $e');
      return [];
    }
  }

  Future<List<JourneyModel>> searchJourneys(String query, {int skip = 0, int limit = 20}) async {
    try {
      final response = await _dio.get('/api/search/journeys?q=$query&skip=$skip&limit=$limit');
      final data = response.data as List<dynamic>;
      return data.map((e) => JourneyModel.fromJson(e)).toList();
    } catch (e) {
      print('Error in searchJourneys: $e');
      return [];
    }
  }

  StoryModel _mapApiToStoryModel(Map<String, dynamic> json) {
    final author = json['author'] != null
        ? UserModel.fromMap(Map<String, dynamic>.from(json['author'] as Map))
        : null;
    final verificationStatus =
        (json['verificationStatus'] ?? json['verification_status'] ?? 'none')
            .toString();
    final isVerifiedStory =
        json['isVerifiedStory'] == true ||
        json['is_verified_story'] == true ||
        verificationStatus.toLowerCase() == 'verified';
    final isAuthorVerified =
        author?.isVerified == true ||
        json['isAuthorVerified'] == true ||
        json['is_author_verified'] == true;
    final authorRole =
        author?.role ?? parseUserRole(json['authorRole'] ?? json['author_role']);

    return StoryModel(
      storyId: json['id'] ?? '',
      heading: json['heading'] ?? '',
      description: json['description'] ?? '',
      shortDescription: json['shortDescription'] ?? json['short_description'] ?? '',
      mainImage: json['mainImage'] ?? json['main_image'] ?? '',
      authorId: json['authorId'] ?? json['author_id'] ?? '',
      author: author,
      authorRole: authorRole,
      isAuthorVerified: isAuthorVerified,
      publishedAt: (json['publishedAt'] ?? json['published_at']) != null
          ? DateTime.parse(json['publishedAt'] ?? json['published_at'])
          : DateTime.now(),
      qrId: json['qrId'] ?? json['qr_id'] ?? '',
      readingTime: json['readingTime'] ?? json['reading_time'] ?? 5,
      verifierId: json['verifierId'] ?? json['verifier_id'] ?? '',
      type: StoryType.values.firstWhere((e) => e.name == json['type'], orElse: () => StoryType.story),
      imageAssets: List<String>.from(json['imageAssets'] ?? json['image_assets'] ?? []),
      displayAuthorName: json['displayAuthorName'] ?? json['display_author_name'] ?? true,
      isHidden: json['isHidden'] ?? json['is_hidden'] ?? false,
      isVerifiedStory: isVerifiedStory,
      verificationStatus: verificationStatus,
    );
  }
}
