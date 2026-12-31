import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:healing_milestones/core/network/api_client.dart';

import '../models/medical_vault_models.dart';
import '../models/biomarker_model.dart';
import '../../presentation/providers/vault_access_provider.dart';

part 'medical_vault_repository.g.dart';

class MedicalVaultRepository {
  /// In-memory lookup for caregiver attribution (`recordId -> addedByName`) when
  /// a report was uploaded by an authorized family caregiver.
  static final Map<String, String> addedByNames = {};

  final ApiClient _apiClient;
  final String? vaultOwnerId;
  final Dio _dio =
      Dio(); // For direct Cloudflare upload without API interceptors

  MedicalVaultRepository(this._apiClient, {this.vaultOwnerId});

  Options? get _vaultOptions => vaultOwnerId == null
      ? null
      : Options(headers: {'X-Vault-Owner-Id': vaultOwnerId});

  MedicalRecord _parseRecord(dynamic raw) {
    final map = Map<String, dynamic>.from(raw as Map);
    final record = MedicalRecord.fromJson(map);
    final addedBy = map['addedByName']?.toString().trim();
    if (addedBy != null && addedBy.isNotEmpty) {
      addedByNames[record.id] = addedBy;
    } else {
      addedByNames.remove(record.id);
    }
    return record;
  }

  Future<List<SnapshotTimelineItem>> getMixViewTimeline(
    String viewId, {
    int skip = 0,
    int limit = 20,
  }) async {
    try {
      final response = await _apiClient.dio.get(
        '/api/mix-views/$viewId/timeline',
        queryParameters: {'skip': skip, 'limit': limit},
      );
      return (response.data as List)
          .map((json) => SnapshotTimelineItem.fromJson(json))
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch snapshot timeline: $e');
    }
  }

  Future<List<String>> getUniqueTags() async {
    try {
      final response = await _apiClient.dio.get(
        '/api/reports/tags/unique',
        options: _vaultOptions,
      );
      final List<dynamic> data = response.data;
      return data.cast<String>();
    } catch (e) {
      throw Exception('Error fetching unique tags: $e');
    }
  }

  Future<List<String>> getMedicalRecordIds({
    DateTime? afterDate,
    List<String>? tags,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (afterDate != null) {
        queryParams['after_date'] = afterDate.toIso8601String();
      }
      if (tags != null && tags.isNotEmpty) {
        queryParams['tags'] = tags;
      }

      final response = await _apiClient.dio.get(
        '/api/reports/ids',
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
        options: _vaultOptions,
      );

      final List<dynamic> data = response.data;
      return data.cast<String>();
    } catch (e) {
      throw Exception('Error fetching medical record IDs: $e');
    }
  }

  Future<List<MedicalRecord>> getMedicalRecords({
    int skip = 0,
    int limit = 20,
  }) async {
    final response = await _apiClient.dio.get(
      '/api/reports?skip=$skip&limit=$limit',
      options: _vaultOptions,
    );
    return (response.data as List).map(_parseRecord).toList();
  }

  Future<List<MedicalRecordFile>> uploadFiles(List<PlatformFile> files) async {
    final processedFiles = <File>[];
    final requestFiles = <Map<String, dynamic>>[];

    // 1. Process files (compress images)
    final tempDir = await getTemporaryDirectory();

    for (int i = 0; i < files.length; i++) {
      final pf = files[i];
      final originalFile = File(pf.path!);
      final ext = pf.name.split('.').last.toLowerCase();

      if (['jpg', 'jpeg', 'png'].contains(ext)) {
        final targetPath =
            '${tempDir.path}/compressed_${DateTime.now().millisecondsSinceEpoch}_$i.jpg';
        final compressedFile = await FlutterImageCompress.compressAndGetFile(
          originalFile.absolute.path,
          targetPath,
          minWidth: 1440,
          minHeight: 1440,
          quality: 85,
          format: CompressFormat.jpeg,
        );

        if (compressedFile != null) {
          final fileObj = File(compressedFile.path);
          processedFiles.add(fileObj);

          final originalNameWithoutExt = pf.name.substring(
            0,
            pf.name.lastIndexOf('.'),
          );
          requestFiles.add({
            'fileName': '${originalNameWithoutExt}.jpg',
            'fileType': 'image/jpeg',
          });
        } else {
          processedFiles.add(originalFile);
          requestFiles.add({
            'fileName': pf.name,
            'fileType': _getFileType(pf.name),
          });
        }
      } else {
        processedFiles.add(originalFile);
        requestFiles.add({
          'fileName': pf.name,
          'fileType': _getFileType(pf.name),
        });
      }
    }

    // 2. Get Presigned URLs for all files
    final presignedResponse = await _apiClient.dio.post(
      '/api/reports/upload-urls',
      data: {'files': requestFiles},
      options: _vaultOptions,
    );

    final urlsList = presignedResponse.data['urls'] as List;
    final uploadedFiles = <Map<String, dynamic>>[];

    // 3. Upload directly to Cloudflare R2 concurrently
    await Future.wait(
      urlsList.asMap().entries.map((entry) async {
        final index = entry.key;
        final urlData = entry.value;
        final file = processedFiles[index];

        await _dio.put(
          urlData['uploadUrl'],
          data: file.openRead(),
          options: Options(
            headers: {
              Headers.contentLengthHeader: await file.length(),
              Headers.contentTypeHeader: urlData['fileType'],
            },
          ),
        );

        uploadedFiles.add({
          'url': urlData['fileUrl'],
          'fileType': urlData['fileType'],
          'fileName': requestFiles[index]['fileName'],
        });
      }),
    );

    return uploadedFiles
        .map(
          (f) => MedicalRecordFile(
            url: f['url'],
            fileName: f['fileName'],
            fileType: f['fileType'],
          ),
        )
        .toList();
  }

  Future<MedicalRecord> uploadReport({
    required List<PlatformFile> files,
    required List<String> reportTypes,
    required DateTime encounterDate,
    required String category,
    String? notes,
  }) async {
    final uploadedFiles = await uploadFiles(files);

    // 4. Create record in DB
    final response = await _apiClient.dio.post(
      '/api/reports',
      data: {
        'encounterDate': encounterDate.toIso8601String().split('T').first,
        'reportTypes': reportTypes,
        'files': uploadedFiles.map((f) => f.toJson()).toList(),
        'category': category,
        'notes': notes,
      },
      options: _vaultOptions,
    );

    return _parseRecord(response.data);
  }

  Future<MedicalRecord> updateReport({
    required String id,
    required List<String> reportTypes,
    required DateTime encounterDate,
    required List<MedicalRecordFile> files,
    required String category,
    String? notes,
  }) async {
    final response = await _apiClient.dio.put(
      '/api/reports/$id',
      data: {
        'encounterDate': encounterDate.toIso8601String().split('T').first,
        'reportTypes': reportTypes,
        'files': files.map((f) => f.toJson()).toList(),
        'category': category,
        'notes': notes,
      },
      options: _vaultOptions,
    );
    return _parseRecord(response.data);
  }

  Future<void> deleteReport(String id) async {
    try {
      await _apiClient.dio.delete('/api/reports/$id', options: _vaultOptions);
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? e.response?.data['detail']?.toString()
          : null;
      throw Exception(detail ?? 'Could not delete report.');
    }
  }

  // --- Mix Views ---

  Future<List<MixView>> getMixViews() async {
    final response = await _apiClient.dio.get(
      '/api/mix-views',
      options: _vaultOptions,
    );
    return (response.data as List)
        .map((json) => MixView.fromJson(json))
        .toList();
  }

  Future<MixView> createMixView({
    required String name,
    required List<String> journeyIds,
    required List<String> selectedReportIds,
    required int durationHours,
  }) async {
    final response = await _apiClient.dio.post(
      '/api/mix-views',
      data: {
        'name': name,
        'journeyIds': journeyIds,
        'selectedReportIds': selectedReportIds,
        'durationHours': durationHours,
      },
      options: _vaultOptions,
    );
    return MixView.fromJson(response.data);
  }

  Future<MixView> updateMixView({
    required String id,
    required String name,
    required List<String> journeyIds,
    required List<String> selectedReportIds,
    required int durationHours,
  }) async {
    final response = await _apiClient.dio.put(
      '/api/mix-views/$id',
      data: {
        'name': name,
        'journeyIds': journeyIds,
        'selectedReportIds': selectedReportIds,
        'durationHours': durationHours,
      },
      options: _vaultOptions,
    );
    return MixView.fromJson(response.data);
  }

  Future<void> revokeMixView(String id) async {
    await _apiClient.dio.delete('/api/mix-views/$id', options: _vaultOptions);
  }

  String _getFileType(String fileName) {
    if (fileName.toLowerCase().endsWith('.pdf')) return 'application/pdf';
    if (fileName.toLowerCase().endsWith('.png')) return 'image/png';
    if (fileName.toLowerCase().endsWith('.jpg') ||
        fileName.toLowerCase().endsWith('.jpeg'))
      return 'image/jpeg';
    return 'application/octet-stream';
  }

  Future<List<String>> searchReportTags(String query) async {
    final response = await _apiClient.dio.get(
      '/api/reports/tags',
      queryParameters: {'q': query},
    );
    return (response.data as List).map((e) => e.toString()).toList();
  }

  Future<LabAiQuota?> fetchLabAiQuota() async {
    try {
      final response = await _apiClient.dio.get('/api/reports/ai-quota');
      if (response.statusCode == 200 && response.data is Map) {
        return LabAiQuota.fromJson(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  Future<List<BiomarkerModel>> extractBiomarkers(List<String> fileUrls) async {
    try {
      final response = await _apiClient.dio.post(
        '/api/reports/extract',
        data: {'fileUrls': fileUrls},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data;
        return data.map((json) => BiomarkerModel.fromJson(json)).toList();
      }
      throw Exception('Failed to extract biomarkers: ${response.statusCode}');
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final detail = e.response?.data is Map
          ? (e.response?.data['detail']?.toString())
          : null;
      if (statusCode == 429 || statusCode == 503 || statusCode == 402) {
        throw LabAiQuotaException(
          detail ??
              'Daily AI lab extraction limit reached. Resets at midnight IST.',
          statusCode: statusCode,
        );
      }
      throw Exception(detail ?? 'Extraction error: ${e.message}');
    } catch (e) {
      throw Exception('Extraction error: $e');
    }
  }

  Future<List<BiomarkerModel>> saveBiomarkers(
    String recordId,
    List<BiomarkerModel> biomarkers,
  ) async {
    try {
      final response = await _apiClient.dio.post(
        '/api/reports/$recordId/biomarkers',
        data: biomarkers.map((b) => b.toJson()).toList(),
        options: _vaultOptions,
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data;
        return data.map((json) => BiomarkerModel.fromJson(json)).toList();
      }
      throw Exception('Failed to save biomarkers: ${response.statusCode}');
    } catch (e) {
      throw Exception('Save error: $e');
    }
  }

  Future<void> deleteBiomarker(String biomarkerId) async {
    try {
      await _apiClient.dio.delete(
        '/api/reports/biomarkers/$biomarkerId',
        options: _vaultOptions,
      );
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? e.response?.data['detail']?.toString()
          : null;
      throw Exception(detail ?? 'Delete error: ${e.message}');
    } catch (e) {
      throw Exception('Delete error: $e');
    }
  }

  Future<BiomarkerModel> updateBiomarker(
    String biomarkerId,
    Map<String, dynamic> updates,
  ) async {
    try {
      final response = await _apiClient.dio.patch(
        '/api/reports/biomarkers/$biomarkerId',
        data: updates,
        options: _vaultOptions,
      );
      if (response.statusCode == 200) {
        return BiomarkerModel.fromJson(response.data);
      }
      throw Exception('Failed to update biomarker');
    } catch (e) {
      throw Exception('Update error: $e');
    }
  }

  Future<List<BiomarkerModel>> extractAndSaveBiomarkers(
    String recordId,
    List<String> fileUrls,
  ) async {
    final extracted = await extractBiomarkers(fileUrls);
    if (extracted.isEmpty) return [];
    return await saveBiomarkers(recordId, extracted);
  }

  Future<List<BiomarkerTrendModel>> getBiomarkerTrends() async {
    try {
      final response = await _apiClient.dio.get(
        '/api/reports/biomarkers/trends',
        options: _vaultOptions,
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data;
        return data.map((json) => BiomarkerTrendModel.fromJson(json)).toList();
      }
      throw Exception('Failed to load trends: ${response.statusCode}');
    } catch (e) {
      throw Exception('Load trends error: $e');
    }
  }

  Future<List<BiomarkerTemplate>> searchBiomarkerDictionary(
    String query,
  ) async {
    try {
      final response = await _apiClient.dio.get(
        '/api/biomarker-dictionary/search',
        queryParameters: {'q': query, 'limit': 20},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data;
        return data.map((json) => BiomarkerTemplate.fromJson(json)).toList();
      }
      return [];
    } catch (e) {
      return []; // Fail silently for autocomplete
    }
  }
}

@riverpod
MedicalVaultRepository medicalVaultRepository(Ref ref) {
  final activeVault = ref.watch(activeVaultContextProvider);
  return MedicalVaultRepository(
    ref.watch(apiClientProvider),
    vaultOwnerId: activeVault?.ownerUserId,
  );
}

class LabAiQuota {
  final int usedToday;
  final int dailyLimit;
  final int remaining;
  final String? resetsAt;

  const LabAiQuota({
    required this.usedToday,
    required this.dailyLimit,
    required this.remaining,
    this.resetsAt,
  });

  factory LabAiQuota.fromJson(Map<dynamic, dynamic> json) {
    final limit = (json['dailyLimit'] as num?)?.toInt() ?? 5;
    final used = (json['usedToday'] as num?)?.toInt() ?? 0;
    final rem = (json['remaining'] as num?)?.toInt() ?? (limit - used);
    return LabAiQuota(
      usedToday: used,
      dailyLimit: limit,
      remaining: rem < 0 ? 0 : rem,
      resetsAt: json['resetsAt']?.toString(),
    );
  }
}

class LabAiQuotaException implements Exception {
  final String message;
  final int? statusCode;
  const LabAiQuotaException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

final labAiQuotaProvider = FutureProvider.autoDispose<LabAiQuota?>((ref) {
  return ref.watch(medicalVaultRepositoryProvider).fetchLabAiQuota();
});

class BiomarkerTemplate {
  final String? id;
  final String name;
  final String? unit;

  BiomarkerTemplate({this.id, required this.name, this.unit});

  factory BiomarkerTemplate.fromJson(Map<String, dynamic> json) {
    return BiomarkerTemplate(
      id: json['id'] as String?,
      name: json['name'] as String,
      unit: json['unit'] as String?,
    );
  }
}
