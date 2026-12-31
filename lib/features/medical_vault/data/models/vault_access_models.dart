import '../../../../core/models/user_model.dart';

class VaultUserSummary {
  final String id;
  final String displayName;
  final String? username;
  final String? profilePicture;
  final bool isVerified;
  final UserRole role;

  const VaultUserSummary({
    required this.id,
    required this.displayName,
    this.username,
    this.profilePicture,
    this.isVerified = false,
    this.role = UserRole.member,
  });

  factory VaultUserSummary.fromJson(Map<String, dynamic> json) {
    return VaultUserSummary(
      id: json['id']?.toString() ?? '',
      displayName: (json['displayName']?.toString().trim().isNotEmpty ?? false)
          ? json['displayName'].toString().trim()
          : (json['username']?.toString() ?? 'Member'),
      username: json['username']?.toString(),
      profilePicture: json['profilePicture']?.toString(),
      isVerified: json['isVerified'] == true,
      role: parseUserRole(json['role']),
    );
  }
}

class VaultAccessGrant {
  final String id;
  final String ownerId;
  final String granteeId;
  final VaultUserSummary? owner;
  final VaultUserSummary? grantee;
  final String permission; // 'read' | 'edit'
  final String? pendingPermission;
  final String status; // 'pending_request' | 'pending_grant' | 'active' | ...
  final String? relationshipLabel;
  final DateTime? approvedAt;
  final DateTime? lastAccessedAt;
  final DateTime? createdAt;

  const VaultAccessGrant({
    required this.id,
    required this.ownerId,
    required this.granteeId,
    this.owner,
    this.grantee,
    required this.permission,
    this.pendingPermission,
    required this.status,
    this.relationshipLabel,
    this.approvedAt,
    this.lastAccessedAt,
    this.createdAt,
  });

  bool get isEdit => permission == 'edit';
  bool get isUpgradePending =>
      status == 'active' && pendingPermission == 'edit';
  String get targetPermission => isUpgradePending ? 'edit' : permission;

  String get ownerShortLabel {
    final rel = relationshipLabel?.trim();
    if (rel != null && rel.isNotEmpty) return rel;
    final name = owner?.displayName.trim() ?? '';
    if (name.isEmpty) return 'Family';
    return name.split(RegExp(r'\s+')).first;
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s)?.toLocal();
  }

  factory VaultAccessGrant.fromJson(Map<String, dynamic> json) {
    return VaultAccessGrant(
      id: json['id']?.toString() ?? '',
      ownerId: json['ownerId']?.toString() ?? '',
      granteeId: json['granteeId']?.toString() ?? '',
      owner: json['owner'] is Map
          ? VaultUserSummary.fromJson(
              Map<String, dynamic>.from(json['owner'] as Map),
            )
          : null,
      grantee: json['grantee'] is Map
          ? VaultUserSummary.fromJson(
              Map<String, dynamic>.from(json['grantee'] as Map),
            )
          : null,
      permission: json['permission']?.toString() ?? 'read',
      pendingPermission: json['pendingPermission']?.toString(),
      status: json['status']?.toString() ?? 'pending_request',
      relationshipLabel: json['relationshipLabel']?.toString(),
      approvedAt: _parseDate(json['approvedAt']),
      lastAccessedAt: _parseDate(json['lastAccessedAt']),
      createdAt: _parseDate(json['createdAt']),
    );
  }
}

class VaultAccessSummary {
  final List<VaultAccessGrant> pendingIncoming;
  final List<VaultAccessGrant> pendingOwnerGrants;
  final List<VaultAccessGrant> sharedByMe;
  final List<VaultAccessGrant> accessibleVaults;
  final List<VaultAccessGrant> outgoingRequests;
  final int pendingCount;

  const VaultAccessSummary({
    this.pendingIncoming = const [],
    this.pendingOwnerGrants = const [],
    this.sharedByMe = const [],
    this.accessibleVaults = const [],
    this.outgoingRequests = const [],
    this.pendingCount = 0,
  });

  factory VaultAccessSummary.empty() => const VaultAccessSummary();

  static List<VaultAccessGrant> _parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => VaultAccessGrant.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  factory VaultAccessSummary.fromJson(Map<String, dynamic> json) {
    final incoming = _parseList(json['pendingIncoming']);
    final ownerPending = _parseList(json['pendingOwnerGrants']);
    return VaultAccessSummary(
      pendingIncoming: incoming,
      pendingOwnerGrants: ownerPending,
      sharedByMe: _parseList(json['sharedByMe']),
      accessibleVaults: _parseList(json['accessibleVaults']),
      outgoingRequests: _parseList(json['outgoingRequests']),
      pendingCount:
          (json['pendingCount'] as num?)?.toInt() ??
          (incoming.length + ownerPending.length),
    );
  }
}

class VaultOtpChallenge {
  final String grantId;
  final bool requiresOtp;
  final String maskedEmail;
  final int expiresInSeconds;
  final String targetPermission;
  final bool alreadySent;
  final int resendAfterSeconds;
  final VaultAccessGrant? grant;

  const VaultOtpChallenge({
    required this.grantId,
    required this.requiresOtp,
    required this.maskedEmail,
    this.expiresInSeconds = 600,
    this.targetPermission = 'read',
    this.alreadySent = false,
    this.resendAfterSeconds = 30,
    this.grant,
  });

  factory VaultOtpChallenge.fromJson(Map<String, dynamic> json) {
    return VaultOtpChallenge(
      grantId: json['grantId']?.toString() ?? '',
      requiresOtp: json['requiresOtp'] != false,
      maskedEmail: json['maskedEmail']?.toString() ?? 'your registered email',
      expiresInSeconds: (json['expiresInSeconds'] as num?)?.toInt() ?? 600,
      targetPermission: json['targetPermission']?.toString() ?? 'read',
      alreadySent: json['alreadySent'] == true,
      resendAfterSeconds:
          (json['resendAfterSeconds'] as num?)?.toInt() ?? 30,
      grant: json['grant'] is Map
          ? VaultAccessGrant.fromJson(
              Map<String, dynamic>.from(json['grant'] as Map),
            )
          : null,
    );
  }
}

/// Active delegated Medical Vault currently selected in the Vault Switcher.
/// When `activeVaultContextProvider` is `null`, the user is viewing their own vault.
class ActiveVaultContext {
  final String grantId;
  final String ownerUserId;
  final String ownerName;
  final String? ownerUsername;
  final String? ownerAvatar;
  final String? relationshipLabel;
  final String permission; // 'read' | 'edit'

  const ActiveVaultContext({
    required this.grantId,
    required this.ownerUserId,
    required this.ownerName,
    this.ownerUsername,
    this.ownerAvatar,
    this.relationshipLabel,
    required this.permission,
  });

  factory ActiveVaultContext.fromGrant(VaultAccessGrant grant) {
    return ActiveVaultContext(
      grantId: grant.id,
      ownerUserId: grant.ownerId,
      ownerName: grant.owner?.displayName ?? 'Family Member',
      ownerUsername: grant.owner?.username,
      ownerAvatar: grant.owner?.profilePicture,
      relationshipLabel: grant.relationshipLabel,
      permission: grant.permission,
    );
  }

  bool get canEdit => permission == 'edit';
  bool get isReadOnly => !canEdit;

  String get shortLabel {
    final rel = relationshipLabel?.trim();
    if (rel != null && rel.isNotEmpty) return rel;
    final trimmed = ownerName.trim();
    if (trimmed.isEmpty) return 'Family';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String get vaultTitle {
    final label = shortLabel;
    if (label.toLowerCase().endsWith('s')) {
      return "$label' Vault";
    }
    return "$label's Vault";
  }

  String get permissionBadgeLabel => canEdit ? 'Edit Access' : 'View Only';

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ActiveVaultContext &&
            other.grantId == grantId &&
            other.ownerUserId == ownerUserId &&
            other.permission == permission &&
            other.relationshipLabel == relationshipLabel);
  }

  @override
  int get hashCode =>
      Object.hash(grantId, ownerUserId, permission, relationshipLabel);
}
