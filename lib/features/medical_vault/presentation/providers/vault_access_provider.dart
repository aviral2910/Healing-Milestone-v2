import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_client.dart';
import '../../../auth/data/auth_provider.dart';
import '../../data/models/vault_access_models.dart';

/// Currently active delegated Medical Vault (`null` = signed-in user's own Medical Vault).
final activeVaultContextProvider = StateProvider<ActiveVaultContext?>(
  (ref) => null,
);

/// Convenience read-only flag for Medical Vault screens & sheets.
final isActiveVaultReadOnlyProvider = Provider<bool>((ref) {
  return ref.watch(activeVaultContextProvider)?.isReadOnly ?? false;
});

/// Per-vault SharedPreferences key so Mom's pinned metrics never overwrite yours.
String pinnedMetricsPrefsKey(String? vaultOwnerId) =>
    vaultOwnerId == null ? 'pinned_metrics' : 'pinned_metrics_$vaultOwnerId';

class VaultAccessException implements Exception {
  final String message;
  final int? statusCode;

  const VaultAccessException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class VaultAccessRepository {
  final ApiClient _apiClient;

  VaultAccessRepository(this._apiClient);

  Never _rethrowFriendly(Object err, String fallback) {
    if (err is DioException) {
      final data = err.response?.data;
      String? detail;
      if (data is Map && data['detail'] != null) {
        detail = data['detail'].toString();
      }
      throw VaultAccessException(
        detail ?? fallback,
        statusCode: err.response?.statusCode,
      );
    }
    throw VaultAccessException(fallback);
  }

  Future<VaultAccessSummary> getSummary() async {
    try {
      final res = await _apiClient.dio.get('/api/vault-access/summary');
      if (res.data is Map) {
        return VaultAccessSummary.fromJson(
          Map<String, dynamic>.from(res.data as Map),
        );
      }
      return VaultAccessSummary.empty();
    } catch (_) {
      // Gracefully keep Medical Vault usable if offline or endpoint not yet live
      return VaultAccessSummary.empty();
    }
  }

  Future<VaultAccessGrant> requestAccess({
    required String ownerUserId,
    required String permission,
    String? relationshipLabel,
  }) async {
    try {
      final res = await _apiClient.dio.post(
        '/api/vault-access/request',
        data: {
          'ownerUserId': ownerUserId,
          'permission': permission,
          if (relationshipLabel != null && relationshipLabel.trim().isNotEmpty)
            'relationshipLabel': relationshipLabel.trim(),
        },
      );
      return VaultAccessGrant.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _rethrowFriendly(e, 'Could not send access request.');
    }
  }

  Future<VaultOtpChallenge> initiateDirectGrant({
    required String granteeUserId,
    required String permission,
    String? relationshipLabel,
  }) async {
    try {
      final res = await _apiClient.dio.post(
        '/api/vault-access/grant',
        data: {
          'granteeUserId': granteeUserId,
          'permission': permission,
          if (relationshipLabel != null && relationshipLabel.trim().isNotEmpty)
            'relationshipLabel': relationshipLabel.trim(),
        },
      );
      return VaultOtpChallenge.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _rethrowFriendly(e, 'Could not start verification.');
    }
  }

  Future<VaultOtpChallenge> sendOtp(
    String grantId, {
    bool forceResend = false,
  }) async {
    try {
      final res = await _apiClient.dio.post(
        '/api/vault-access/$grantId/send-otp',
        queryParameters: forceResend ? {'force_resend': true} : null,
      );
      return VaultOtpChallenge.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _rethrowFriendly(e, 'Could not send verification code.');
    }
  }

  Future<VaultAccessGrant> verifyOtp({
    required String grantId,
    required String otp,
  }) async {
    try {
      final res = await _apiClient.dio.post(
        '/api/vault-access/$grantId/verify-otp',
        data: {'otp': otp},
      );
      return VaultAccessGrant.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _rethrowFriendly(e, 'Verification code could not be verified.');
    }
  }

  Future<VaultOtpChallenge> updatePermission({
    required String grantId,
    String? permission,
    String? relationshipLabel,
  }) async {
    try {
      final res = await _apiClient.dio.patch(
        '/api/vault-access/$grantId/permission',
        data: {
          if (permission != null) 'permission': permission,
          if (relationshipLabel != null)
            'relationshipLabel': relationshipLabel.trim(),
        },
      );
      final map = Map<String, dynamic>.from(res.data as Map);
      return VaultOtpChallenge.fromJson({
        'grantId': map['grantId'] ?? grantId,
        ...map,
      });
    } catch (e) {
      _rethrowFriendly(e, 'Could not update vault access.');
    }
  }

  Future<void> declineRequest(String grantId) async {
    try {
      await _apiClient.dio.post('/api/vault-access/$grantId/decline');
    } catch (e) {
      _rethrowFriendly(e, 'Could not decline request.');
    }
  }

  Future<void> revokeOrCancel(String grantId) async {
    try {
      await _apiClient.dio.delete('/api/vault-access/$grantId');
    } catch (e) {
      _rethrowFriendly(e, 'Could not remove access.');
    }
  }
}

final vaultAccessRepositoryProvider = Provider<VaultAccessRepository>((ref) {
  return VaultAccessRepository(ref.watch(apiClientProvider));
});

final vaultAccessSummaryProvider = FutureProvider<VaultAccessSummary>((
  ref,
) async {
  final currentUid = ref.watch(currentUserProvider.select((u) => u?.userId));
  if (currentUid == null || currentUid.isEmpty) {
    if (ref.read(activeVaultContextProvider) != null) {
      Future.microtask(() {
        ref.read(activeVaultContextProvider.notifier).state = null;
      });
    }
    return VaultAccessSummary.empty();
  }

  final summary = await ref.watch(vaultAccessRepositoryProvider).getSummary();

  // Keep active delegated vault synced (auto-reset if revoked/account switched or update permission if downgraded)
  final current = ref.read(activeVaultContextProvider);
  if (current != null) {
    final match = summary.accessibleVaults
        .where((g) => g.ownerId == current.ownerUserId)
        .firstOrNull;
    if (match == null || current.ownerUserId == currentUid) {
      Future.microtask(() {
        ref.read(activeVaultContextProvider.notifier).state = null;
      });
    } else {
      final updated = ActiveVaultContext.fromGrant(match);
      if (updated != current) {
        Future.microtask(() {
          ref.read(activeVaultContextProvider.notifier).state = updated;
        });
      }
    }
  }

  return summary;
});
