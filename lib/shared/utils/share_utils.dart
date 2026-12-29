import 'package:flutter/material.dart';
import 'package:healing_milestones/features/journey/data/models/journey_models.dart';
import 'package:healing_milestones/features/journey/presentation/widgets/checkin_content_view.dart';
import 'package:healing_milestones/shared/widgets/direct_share_sheet.dart';

void showJourneyShareOptions(
  BuildContext context,
  String journeyId,
  String title, {
  bool isMine = false,
  String authorName = "",
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      journeyId: journeyId,
      sheetTitle: 'Share Journey',
      previewBadge: 'Journey',
      previewTitle: title,
      previewSubtitle: authorName.isNotEmpty ? 'By $authorName' : null,
      shareUrl: 'https://healingmilestones.in/journey/$journeyId',
      shareText: authorName.isNotEmpty
          ? 'Check out this journey by $authorName: $title'
          : 'Check out this journey: $title',
      qrBottomText: 'Scan to view journey',
    ),
  );
}

void showStoryShareOptions(BuildContext context, String storyId, String content) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      storyId: storyId,
      sheetTitle: 'Share Story',
      previewBadge: 'Story',
      previewTitle: content,
      shareUrl: 'https://healingmilestones.in/story/$storyId',
      shareText: 'Check out this story: $content',
      qrBottomText: 'Scan to view story',
    ),
  );
}

void showProfileShareOptions(BuildContext context, String profileId) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      profileId: profileId,
      sheetTitle: 'Share Profile',
      previewBadge: 'Profile',
      previewTitle: 'Healing Milestones Profile',
      shareUrl: 'https://healingmilestones.in/user/$profileId',
      shareText: 'Check out this profile on Healing Milestones!',
      qrBottomText: 'Scan to view profile',
    ),
  );
}

void showShareOptions(BuildContext context, String storyId) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      storyId: storyId,
      sheetTitle: 'Share Story',
      shareUrl: 'https://healingmilestones.in/story/$storyId',
      shareText: 'Check out this post!',
      qrBottomText: 'Scan to view post',
    ),
  );
}

/// Builds a self-contained snapshot map matching `JourneyMilestoneModel.fromJson`
/// so shared Check-Ins & Case Studies render as compact tappable cards in Chat Room
/// and open the full `CheckInReaderSheet` on tap.
Map<String, dynamic> buildCheckInShareSnapshot(
  JourneyMilestoneModel milestone,
) {
  final bool isAnonymous = milestone.visibility == MilestoneVisibility.anonymous;
  return {
    'id': milestone.id,
    'user_id': isAnonymous ? '' : milestone.userId,
    if (milestone.journeyId != null) 'journey_id': milestone.journeyId,
    if (milestone.journeyTitle != null) 'journey_title': milestone.journeyTitle,
    if (milestone.journeyCategories != null)
      'journey_categories': milestone.journeyCategories,
    'timeline_position': milestone.timelinePosition.name,
    if (milestone.emotionStatus != null)
      'emotion_status': milestone.emotionStatus!.name,
    if (milestone.professionalTag != null)
      'professional_tag': milestone.professionalTag!.apiValue,
    if (milestone.content != null) 'content': milestone.content,
    if (milestone.mediaUrl != null) 'media_url': milestone.mediaUrl,
    if (milestone.audioUrl != null) 'audio_url': milestone.audioUrl,
    'visibility': milestone.visibility.name,
    'created_at': milestone.createdAt.toUtc().toIso8601String(),
    if (!isAnonymous && milestone.authorName != null)
      'author_name': milestone.authorName,
    if (!isAnonymous && milestone.authorAvatar != null)
      'author_avatar': milestone.authorAvatar,
    if (!isAnonymous && milestone.authorUsername != null)
      'author_username': milestone.authorUsername,
    if (!isAnonymous && milestone.authorUid != null)
      'author_uid': milestone.authorUid,
    if (!isAnonymous && milestone.authorRole != null)
      'author_role': milestone.authorRole,
    if (!isAnonymous && milestone.authorTitle != null)
      'author_title': milestone.authorTitle,
    'author_is_verified': !isAnonymous && milestone.authorIsVerified,
    'are_comments_enabled': milestone.areCommentsEnabled,
    'comment_count': milestone.commentCount,
    'reaction_count': milestone.reactionCount,
    'reaction_counts': milestone.reactionCounts,
  };
}

/// Builds a cleanly formatted, readable text payload for external sharing
/// (WhatsApp, OS Share Sheet, Copy Text).
String buildCheckInShareText(JourneyMilestoneModel milestone) {
  final bool isAnonymous = milestone.visibility == MilestoneVisibility.anonymous;
  final String? authorName = (!isAnonymous &&
          milestone.authorName != null &&
          milestone.authorName!.trim().isNotEmpty)
      ? milestone.authorName!.trim()
      : null;

  final String label = milestone.professionalTag != null
      ? milestone.professionalTag!.displayName
      : (milestone.emotionStatus != null
            ? 'Feeling ${milestone.emotionStatus!.displayName}'
            : 'Check-In');

  final String header = authorName != null ? '$label · $authorName' : label;
  final StringBuffer buf = StringBuffer(header);

  if (milestone.journeyTitle != null &&
      milestone.journeyTitle!.trim().isNotEmpty) {
    buf.writeln();
    buf.write('Journey: ${milestone.journeyTitle!.trim()}');
  }

  final rawContent = (milestone.content ?? '').trim();
  if (rawContent.isNotEmpty) {
    final sections = parseStructuredCheckIn(rawContent);
    if (sections.isNotEmpty) {
      for (final section in sections) {
        buf.writeln();
        buf.writeln();
        buf.writeln(section.heading.toUpperCase());
        buf.write(section.body);
      }
    } else {
      buf.writeln();
      buf.writeln();
      buf.write(rawContent);
    }
  } else if (milestone.audioUrl != null && milestone.audioUrl!.isNotEmpty) {
    buf.writeln();
    buf.writeln();
    buf.write('Voice check-in on Healing Milestones');
  }

  return buf.toString();
}

/// Opens the unified share sheet for any Check-In, Case Study, Protocol, Research,
/// Health Tip, or Announcement. Sends as a compact tappable card in-app (DM) and
/// formatted text + real link externally.
void showCheckInShareOptions(
  BuildContext context,
  JourneyMilestoneModel milestone,
) {
  final bool isPrivate = milestone.visibility == MilestoneVisibility.private;
  final bool isAnonymous = milestone.visibility == MilestoneVisibility.anonymous;
  final bool hasJourney =
      milestone.journeyId != null && milestone.journeyId!.isNotEmpty;
  final String authorId = (milestone.authorUid?.isNotEmpty == true)
      ? milestone.authorUid!
      : milestone.userId;

  final String formattedBody = buildCheckInShareText(milestone);
  final String label = milestone.professionalTag != null
      ? milestone.professionalTag!.displayName
      : 'Check-In';

  final String rawContent = (milestone.content ?? '').trim();
  final sections = parseStructuredCheckIn(rawContent);
  final String previewSnippet = sections.isNotEmpty
      ? '${sections.first.heading}: ${sections.first.body}'
      : (rawContent.isNotEmpty
            ? rawContent.replaceAll('\n', ' ')
            : (milestone.audioUrl != null ? 'Voice check-in' : ''));
  final String? authorLabel = isAnonymous
      ? 'Anonymous'
      : (milestone.authorName?.trim().isNotEmpty == true
            ? milestone.authorName!.trim()
            : null);

  final String shareUrl;
  final String qrBottomText;
  if (isPrivate) {
    shareUrl = '';
    qrBottomText = '';
  } else if (hasJourney) {
    shareUrl = 'https://healingmilestones.in/journey/${milestone.journeyId}';
    qrBottomText = 'Scan to view journey on Healing Milestones';
  } else if (!isAnonymous && authorId.isNotEmpty) {
    shareUrl = 'https://healingmilestones.in/user/$authorId';
    qrBottomText = 'Scan to view on Healing Milestones';
  } else {
    shareUrl = 'https://healingmilestones.in/download';
    qrBottomText = 'Scan to explore Healing Milestones';
  }

  final String externalShareText = shareUrl.isNotEmpty
      ? '$formattedBody\n\nShared via Healing Milestones'
      : formattedBody;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      journeyId: (!isPrivate && hasJourney) ? milestone.journeyId : null,
      sharedCheckIn: buildCheckInShareSnapshot(milestone),
      sheetTitle: 'Share $label',
      previewBadge: milestone.professionalTag != null
          ? milestone.professionalTag!.displayName
          : (milestone.emotionStatus?.displayName ?? 'Check-In'),
      previewTitle: authorLabel != null ? 'By $authorLabel' : label,
      previewSubtitle: previewSnippet,
      copyableText: shareUrl.isNotEmpty
          ? '$formattedBody\n\n$shareUrl'
          : formattedBody,
      shareUrl: shareUrl,
      shareText: externalShareText,
      shareSubject: '$label · Healing Milestones',
      qrBottomText: qrBottomText,
      headerNotice: isPrivate
          ? 'This entry is Private — no public link will be included.'
          : null,
    ),
  );
}
