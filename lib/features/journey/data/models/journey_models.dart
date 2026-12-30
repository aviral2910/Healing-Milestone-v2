import 'package:flutter/material.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

enum TimelinePosition {
  @JsonValue('standalone')
  standalone,
  @JsonValue('start')
  start,
  @JsonValue('middle')
  middle,
  @JsonValue('end')
  end;

  static TimelinePosition fromString(String value) {
    return TimelinePosition.values.firstWhere((e) => e.name == value, orElse: () => TimelinePosition.standalone);
  }
}

enum EmotionCategory {
  positive,
  negative, // Note: Rendered as "Challenging" or "Heavy" in UI
  neutral,
}

extension EmotionCategoryExtension on EmotionCategory {
  Color get color {
    switch (this) {
      case EmotionCategory.positive:
        return const Color(0xFF5FA072); // Subtle Sage Green
      case EmotionCategory.negative:
        return const Color(0xFF9B7EBD); // Subtle Muted Purple
      case EmotionCategory.neutral:
        return const Color(0xFF9CA3AF); // Subtle Cool Grey
    }
  }
}

enum EmotionStatus {
  // Positive
  @JsonValue('proud')
  proud,
  @JsonValue('hopeful')
  hopeful,
  @JsonValue('relieved')
  relieved,
  @JsonValue('grateful')
  grateful,
  @JsonValue('determined')
  determined,

  // Negative / Challenging
  @JsonValue('anxious')
  anxious,
  @JsonValue('grieving')
  grieving,
  @JsonValue('exhausted')
  exhausted,
  @JsonValue('frustrated')
  frustrated,
  @JsonValue('overwhelmed')
  overwhelmed,
  @JsonValue('isolated')
  isolated,

  // Neutral
  @JsonValue('neutral')
  neutral,
  @JsonValue('reflective')
  reflective,
  @JsonValue('waiting')
  waiting;

  static EmotionStatus fromString(String value) {
    return EmotionStatus.values.firstWhere((e) => e.name == value, orElse: () => EmotionStatus.neutral);
  }
}

extension EmotionStatusExtension on EmotionStatus {
  EmotionCategory get category {
    switch (this) {
      case EmotionStatus.proud:
      case EmotionStatus.hopeful:
      case EmotionStatus.relieved:
      case EmotionStatus.grateful:
      case EmotionStatus.determined:
        return EmotionCategory.positive;
      case EmotionStatus.anxious:
      case EmotionStatus.grieving:
      case EmotionStatus.exhausted:
      case EmotionStatus.frustrated:
      case EmotionStatus.overwhelmed:
      case EmotionStatus.isolated:
        return EmotionCategory.negative;
      case EmotionStatus.neutral:
      case EmotionStatus.reflective:
      case EmotionStatus.waiting:
        return EmotionCategory.neutral;
    }
  }

  String get displayName {
    switch (this) {
      case EmotionStatus.proud: return 'Proud';
      case EmotionStatus.hopeful: return 'Hopeful';
      case EmotionStatus.relieved: return 'Relieved';
      case EmotionStatus.grateful: return 'Grateful';
      case EmotionStatus.determined: return 'Determined';
      
      case EmotionStatus.anxious: return 'Anxious';
      case EmotionStatus.grieving: return 'Grieving';
      case EmotionStatus.exhausted: return 'Exhausted';
      case EmotionStatus.frustrated: return 'Frustrated';
      case EmotionStatus.overwhelmed: return 'Overwhelmed';
      case EmotionStatus.isolated: return 'Isolated';
      
      case EmotionStatus.neutral: return 'Neutral';
      case EmotionStatus.reflective: return 'Reflective';
      case EmotionStatus.waiting: return 'Waiting';
    }
  }
}

enum MilestoneVisibility {
  @JsonValue('private')
  private,
  @JsonValue('anonymous')
  anonymous,
  @JsonValue('public')
  public;

  static MilestoneVisibility fromString(String value) {
    return MilestoneVisibility.values.firstWhere((e) => e.name == value, orElse: () => MilestoneVisibility.private);
  }
}



enum JourneyType {
  @JsonValue('personal') personal,
  @JsonValue('guided_protocol') guidedProtocol,
  @JsonValue('research_trial') researchTrial,
  @JsonValue('case_study') caseStudy;

  static JourneyType fromString(String value) {
    return JourneyType.values.firstWhere((e) => e.name == value || e.toString().split('.').last == value, orElse: () => JourneyType.personal);
  }
}

enum ProfessionalTag {
  @JsonValue('health_tip') healthTip,
  @JsonValue('protocol') protocol,
  @JsonValue('research') research,
  @JsonValue('case_study') caseStudy,
  @JsonValue('findings') findings,
  @JsonValue('announcement') announcement;

  static ProfessionalTag? fromString(String? value) {
    if (value == null || value.isEmpty) return null;
    final normalized = value.trim().toLowerCase();
    for (final tag in ProfessionalTag.values) {
      if (tag.apiValue == normalized || tag.name.toLowerCase() == normalized) {
        return tag;
      }
    }
    return ProfessionalTag.healthTip;
  }

  String get apiValue {
    switch (this) {
      case ProfessionalTag.healthTip: return 'health_tip';
      case ProfessionalTag.protocol: return 'protocol';
      case ProfessionalTag.research: return 'research';
      case ProfessionalTag.caseStudy: return 'case_study';
      case ProfessionalTag.findings: return 'findings';
      case ProfessionalTag.announcement: return 'announcement';
    }
  }

  String get displayName {
    switch (this) {
      case ProfessionalTag.healthTip: return 'Health Tip';
      case ProfessionalTag.protocol: return 'Protocol';
      case ProfessionalTag.research: return 'Research';
      case ProfessionalTag.caseStudy: return 'Case Study';
      case ProfessionalTag.findings: return 'Findings';
      case ProfessionalTag.announcement: return 'Announcement';
    }
  }
}

enum JourneyStatus {
  @JsonValue('active')
  active,
  @JsonValue('completed')
  completed,
  @JsonValue('archived')
  archived;

  static JourneyStatus fromString(String value) {
    return JourneyStatus.values.firstWhere((e) => e.name == value, orElse: () => JourneyStatus.active);
  }
}

class JourneyModel {
  final String id;
  final String userId;
  final String title;
  final List<String> categories;
  final MilestoneVisibility visibility;
  final bool isActive;
  final JourneyType type;
  final JourneyStatus status;
  final DateTime createdAt;
  final bool isFollowing;
  final bool areCommentsEnabled;
  final int commentCount;
  final String? authorUid;
  final String? authorName;
  final String? authorAvatar;
  final String? authorRole;
  final String? authorTitle;
  final bool authorIsVerified;

  JourneyModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.categories,
    this.visibility = MilestoneVisibility.public,
    this.isActive = true,
    this.type = JourneyType.personal,
    this.status = JourneyStatus.active,
    required this.createdAt,
    this.isFollowing = false,
    this.areCommentsEnabled = false,
    this.commentCount = 0,
    this.authorUid,
    this.authorName,
    this.authorAvatar,
    this.authorRole,
    this.authorTitle,
    this.authorIsVerified = false,
  });

  factory JourneyModel.fromJson(Map<String, dynamic> json) {
    return JourneyModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      title: json['title'] as String,
            categories: (json['categories'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? 
                  (json['category'] != null ? [json['category'].toString()] : []),
      visibility: MilestoneVisibility.fromString(json['visibility'] as String? ?? 'public'),
      type: JourneyType.fromString(json['type'] as String? ?? 'personal'),
      isActive: json['is_active'] as bool? ?? true,
      status: JourneyStatus.fromString(json['status'] as String? ?? 'active'),
      createdAt: DateTime.parse(((json['created_at'] as String).endsWith('Z') || (json['created_at'] as String).contains(RegExp(r'[+-]\d{2}:\d{2}$'))) ? (json['created_at'] as String) : '${json['created_at']}Z').toLocal(),
      isFollowing: json['is_following'] as bool? ?? false,
      areCommentsEnabled: json['are_comments_enabled'] as bool? ?? false,
      commentCount: json['comment_count'] as int? ?? 0,
      authorUid: json['author_uid'] as String?,
      authorName: json['author_name'] as String?,
      authorAvatar: json['author_avatar'] as String?,
      authorRole: (json['author_role'] ?? json['authorRole']) as String?,
      authorTitle: (json['author_title'] ?? json['authorTitle']) as String?,
      authorIsVerified:
          (json['author_is_verified'] ?? json['authorIsVerified']) as bool? ??
          false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'categories': categories,
      'type': type.name,
      'visibility': visibility.name,
      'is_active': isActive,
      'status': status.name,
      'created_at': createdAt.toIso8601String(),
      'is_following': isFollowing,
    };
  }
}

class JourneyMilestoneModel {
  final String id;
  final String userId;
  final String? journeyId;
  final String? journeyTitle;
  final List<String>? journeyCategories;
  final TimelinePosition timelinePosition;
  final EmotionStatus? emotionStatus; // Nullable for doctors
  final ProfessionalTag? professionalTag;
  final String? content;
  final bool isReopening;
  final bool isClosure;
  final String? mediaUrl;
  final String? audioUrl;
  final MilestoneVisibility visibility;
  final DateTime createdAt;
  final String? authorName;
  final String? authorAvatar;
  final String? authorUsername;
  final String? authorUid;
  final String? authorRole;
  final String? authorTitle;
  final bool authorIsVerified;
  final bool isMine;
  final int reactionCount;
  final Map<String, int> reactionCounts;
  final String? userReaction;
  final bool isFollowing;
  final bool areCommentsEnabled;
  final int commentCount;

  JourneyMilestoneModel({
    required this.id,
    required this.userId,
    this.journeyId,
    this.journeyTitle,
    this.journeyCategories,
    this.timelinePosition = TimelinePosition.standalone,
    this.emotionStatus,
    this.professionalTag,
    this.content,
    this.isReopening = false,
    this.isClosure = false,
    this.mediaUrl,
    this.audioUrl,
    this.visibility = MilestoneVisibility.private,
    required this.createdAt,
    this.authorName,
    this.authorAvatar,
    this.authorUsername,
    this.authorUid,
    this.authorRole,
    this.authorTitle,
    this.authorIsVerified = false,
    this.isMine = false,
    this.reactionCount = 0,
    this.reactionCounts = const {},
    this.userReaction,
    this.isFollowing = false,
    this.areCommentsEnabled = false,
    this.commentCount = 0,
  });

  factory JourneyMilestoneModel.fromJson(Map<String, dynamic> json) {
    return JourneyMilestoneModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      journeyId: json['journey_id'] as String?,
      journeyTitle: json['journey_title'] as String?,
      journeyCategories: (json['journey_categories'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? (json['journey_category'] != null ? [json['journey_category'].toString()] : null),
      timelinePosition: TimelinePosition.fromString(json['timeline_position'] as String? ?? 'standalone'),
      emotionStatus: json['emotion_status'] != null ? EmotionStatus.fromString(json['emotion_status'] as String) : null,
      professionalTag: ProfessionalTag.fromString(json['professional_tag'] as String?),
      content: json['content'] as String?,
      isReopening: json['is_reopening'] as bool? ?? false,
      isClosure: json['is_closure'] as bool? ?? false,
      mediaUrl: json['media_url'] as String?,
      audioUrl: json['audio_url'] as String?,
      visibility: MilestoneVisibility.fromString(json['visibility'] as String? ?? 'private'),
      createdAt: DateTime.parse(((json['created_at'] as String).endsWith('Z') || (json['created_at'] as String).contains(RegExp(r'[+-]\d{2}:\d{2}$'))) ? (json['created_at'] as String) : '${json['created_at']}Z').toLocal(),
      authorName: json['author_name'] as String?,
      authorAvatar: json['author_avatar'] as String?,
      authorUsername: json['author_username'] as String?,
      authorUid: json['author_uid'] as String?,
      authorRole: (json['author_role'] ?? json['authorRole']) as String?,
      authorTitle: (json['author_title'] ?? json['authorTitle']) as String?,
      authorIsVerified:
          (json['author_is_verified'] ?? json['authorIsVerified']) as bool? ??
          false,
      isMine: json['is_mine'] as bool? ?? false,
      reactionCount: (json['reaction_count'] as num?)?.toInt() ?? 0,
      reactionCounts: json['reaction_counts'] is Map
          ? (json['reaction_counts'] as Map).map(
              (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
            )
          : {},
      userReaction: json['user_reaction'] as String?,
      isFollowing: json['is_following'] as bool? ?? false,
      areCommentsEnabled: json['are_comments_enabled'] as bool? ?? false,
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
    );
  }


  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'journey_id': journeyId,
      'timeline_position': timelinePosition.name,
      'emotion_status': emotionStatus?.name,
      'professional_tag': professionalTag?.apiValue,
      'content': content,
      'is_reopening': isReopening,
      'is_closure': isClosure,
      'media_url': mediaUrl,
      'audio_url': audioUrl,
      'visibility': visibility.name,
      'created_at': createdAt.toIso8601String(),
    };
  }

  JourneyMilestoneModel updateReaction({required String? newReaction, required int newTotalCount, required Map<String, int> newCounts}) {
    return JourneyMilestoneModel(
      id: id,
      userId: userId,
      journeyId: journeyId,
      journeyTitle: journeyTitle,
      journeyCategories: journeyCategories,
      timelinePosition: timelinePosition,
      emotionStatus: emotionStatus,
      professionalTag: professionalTag,
      content: content,
      isReopening: isReopening,
      isClosure: isClosure,
      mediaUrl: mediaUrl,
      audioUrl: audioUrl,
      visibility: visibility,
      createdAt: createdAt,
      reactionCount: newTotalCount,
      reactionCounts: newCounts,
      userReaction: newReaction,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorUid: authorUid,
      authorRole: authorRole,
      authorTitle: authorTitle,
      authorIsVerified: authorIsVerified,
      isFollowing: isFollowing,
      isMine: isMine,
      areCommentsEnabled: areCommentsEnabled,
      commentCount: commentCount,
    );
  }

  JourneyMilestoneModel toggleReactionOptimistically(String reactionLabel) {
    final newCounts = Map<String, int>.from(reactionCounts ?? {});
    String? newReaction = reactionLabel;
    int newTotalCount = reactionCount;

    if (userReaction == reactionLabel) {
      // Removing
      newReaction = null;
      if (newCounts[reactionLabel] != null && newCounts[reactionLabel]! > 0) {
        newCounts[reactionLabel] = newCounts[reactionLabel]! - 1;
      }
      newTotalCount = newTotalCount - 1;
    } else {
      // Adding or changing
      if (userReaction != null) {
        // Removing old
        if (newCounts[userReaction!] != null && newCounts[userReaction!]! > 0) {
          newCounts[userReaction!] = newCounts[userReaction!]! - 1;
        }
        newTotalCount = newTotalCount - 1;
      }
      // Adding new
      newCounts[reactionLabel] = (newCounts[reactionLabel] ?? 0) + 1;
      newTotalCount = newTotalCount + 1;
    }
    
    return updateReaction(newReaction: newReaction, newTotalCount: newTotalCount, newCounts: newCounts);
  }
}

class MilestoneReactionModel {
  final String id;
  final String milestoneId;
  final String senderUserId;
  final String reactionType;
  final DateTime createdAt;

  MilestoneReactionModel({
    required this.id,
    required this.milestoneId,
    required this.senderUserId,
    required this.reactionType,
    required this.createdAt,
  });

  factory MilestoneReactionModel.fromJson(Map<String, dynamic> json) {
    return MilestoneReactionModel(
      id: json['id'] as String,
      milestoneId: json['milestone_id'] as String,
      senderUserId: json['sender_user_id'] as String,
      reactionType: json['reaction_type'] as String,
      createdAt: DateTime.parse(((json['created_at'] as String).endsWith('Z') || (json['created_at'] as String).contains(RegExp(r'[+-]\d{2}:\d{2}$'))) ? (json['created_at'] as String) : '${json['created_at']}Z').toLocal(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'milestone_id': milestoneId,
      'sender_user_id': senderUserId,
      'reaction_type': reactionType,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
