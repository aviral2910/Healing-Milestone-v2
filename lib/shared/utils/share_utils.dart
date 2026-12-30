import 'package:flutter/material.dart';
import 'package:healing_milestones/core/models/story_model.dart';
import 'package:healing_milestones/features/journey/data/models/journey_models.dart';
import 'package:healing_milestones/features/journey/presentation/widgets/checkin_content_view.dart';
import 'package:healing_milestones/shared/widgets/direct_share_sheet.dart';

String _truncateSnippet(String raw, int maxChars) {
  final compact = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.length <= maxChars) return compact;
  final cut = compact.substring(0, maxChars);
  final lastSpace = cut.lastIndexOf(' ');
  final safeCut = lastSpace > (maxChars * 0.6) ? cut.substring(0, lastSpace) : cut;
  return '${safeCut.trimRight()}…';
}

void showJourneyShareOptions(
  BuildContext context,
  String journeyId,
  String title, {
  bool isMine = false,
  String authorName = "",
}) {
  final cleanTitle = title.trim().isNotEmpty ? title.trim() : 'Healing Journey';
  final cleanAuthor = authorName.trim();
  final shareUrl = 'https://healingmilestones.in/journey/$journeyId';
  final shareText = cleanAuthor.isNotEmpty
      ? 'Healing Journey by $cleanAuthor: "$cleanTitle"'
      : 'Healing Journey: "$cleanTitle"';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      journeyId: journeyId,
      sheetTitle: 'Share Journey',
      previewBadge: 'Journey',
      previewTitle: cleanTitle,
      previewSubtitle: cleanAuthor.isNotEmpty ? 'By $cleanAuthor' : null,
      copyLinkText: '$cleanTitle\n$shareUrl',
      shareUrl: shareUrl,
      shareText: shareText,
      shareSubject: '$cleanTitle · Healing Milestones',
      qrBottomText: 'Scan to view journey',
    ),
  );
}

void showStoryModelShareOptions(BuildContext context, StoryModel story) {
  final heading = story.heading.trim().isNotEmpty
      ? story.heading.trim()
      : 'A Healing Story';
  final String? authorName = !story.displayAuthorName
      ? null
      : (story.author?.displayName.trim().isNotEmpty == true
            ? story.author!.displayName.trim()
            : (story.author?.username?.trim().isNotEmpty == true
                  ? '@${story.author!.username!.trim()}'
                  : null));

  final rawExcerpt = story.shortDescription.trim().isNotEmpty
      ? story.shortDescription.trim()
      : story.description.trim();
  final snippet = rawExcerpt.isNotEmpty ? _truncateSnippet(rawExcerpt, 120) : '';

  final shareUrl = 'https://healingmilestones.in/story/${story.storyId}';
  final headerLine = authorName != null
      ? '"$heading" — by $authorName'
      : '"$heading"';
  final shareText = snippet.isNotEmpty
      ? '$headerLine\n\n$snippet\n\nRead on Healing Milestones'
      : '$headerLine\n\nRead this story on Healing Milestones';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      storyId: story.storyId,
      sheetTitle: 'Share Story',
      previewBadge: 'Story',
      previewTitle: heading,
      previewSubtitle: authorName != null
          ? 'By $authorName'
          : (snippet.isNotEmpty ? snippet : null),
      copyLinkText: '$heading\n$shareUrl',
      shareUrl: shareUrl,
      shareText: shareText,
      shareSubject: '$heading · Healing Milestones',
      qrBottomText: 'Scan to read this story',
    ),
  );
}

void showStoryShareOptions(BuildContext context, String storyId, String content) {
  final heading = _truncateSnippet(content, 80);
  final shareUrl = 'https://healingmilestones.in/story/$storyId';
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      storyId: storyId,
      sheetTitle: 'Share Story',
      previewBadge: 'Story',
      previewTitle: heading.isNotEmpty ? heading : 'A Healing Story',
      copyLinkText: heading.isNotEmpty ? '$heading\n$shareUrl' : shareUrl,
      shareUrl: shareUrl,
      shareText: heading.isNotEmpty
          ? '"$heading"\n\nRead on Healing Milestones'
          : 'Read this healing story on Healing Milestones',
      shareSubject: heading.isNotEmpty
          ? '$heading · Healing Milestones'
          : 'Healing Milestones Story',
      qrBottomText: 'Scan to read this story',
    ),
  );
}

void showProfileShareOptions(
  BuildContext context,
  String profileId, {
  String? displayName,
}) {
  final cleanName = displayName?.trim();
  final title = (cleanName != null && cleanName.isNotEmpty)
      ? cleanName
      : 'Healing Milestones Profile';
  final shareUrl = 'https://healingmilestones.in/user/$profileId';
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      profileId: profileId,
      sheetTitle: 'Share Profile',
      previewBadge: 'Profile',
      previewTitle: title,
      copyLinkText: cleanName != null && cleanName.isNotEmpty
          ? '$cleanName on Healing Milestones\n$shareUrl'
          : shareUrl,
      shareUrl: shareUrl,
      shareText: cleanName != null && cleanName.isNotEmpty
          ? 'Check out $cleanName on Healing Milestones'
          : 'Check out this profile on Healing Milestones',
      shareSubject: '$title · Healing Milestones',
      qrBottomText: 'Scan to view profile',
    ),
  );
}

void showShareOptions(
  BuildContext context,
  String storyId, {
  StoryModel? story,
  String? title,
}) {
  if (story != null) {
    showStoryModelShareOptions(context, story);
    return;
  }
  final cleanTitle = title?.trim() ?? '';
  final shareUrl = 'https://healingmilestones.in/story/$storyId';
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DirectShareSheet(
      storyId: storyId,
      sheetTitle: 'Share Story',
      previewBadge: 'Story',
      previewTitle: cleanTitle.isNotEmpty ? cleanTitle : 'Healing Story',
      copyLinkText: cleanTitle.isNotEmpty ? '$cleanTitle\n$shareUrl' : shareUrl,
      shareUrl: shareUrl,
      shareText: cleanTitle.isNotEmpty
          ? '"$cleanTitle"\n\nRead on Healing Milestones'
          : 'Read this healing story on Healing Milestones',
      shareSubject: cleanTitle.isNotEmpty
          ? '$cleanTitle · Healing Milestones'
          : 'Healing Milestones Story',
      qrBottomText: 'Scan to read this story',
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

/// Builds a concise, readable teaser for external sharing (never dumps the
/// entire check-in or case study body).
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
    final String teaserSource = sections.isNotEmpty
        ? '${sections.first.heading}: ${sections.first.body}'
        : rawContent;
    final teaser = _truncateSnippet(teaserSource, 140);
    if (teaser.isNotEmpty) {
      buf.writeln();
      buf.writeln();
      buf.write('"$teaser"');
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
/// a crisp teaser + link externally (never dumps the full wall of text).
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

  final String teaserText = buildCheckInShareText(milestone);
  final String label = milestone.professionalTag != null
      ? milestone.professionalTag!.displayName
      : 'Check-In';

  final String rawContent = (milestone.content ?? '').trim();
  final sections = parseStructuredCheckIn(rawContent);
  final String previewSnippet = sections.isNotEmpty
      ? _truncateSnippet('${sections.first.heading}: ${sections.first.body}', 120)
      : (rawContent.isNotEmpty
            ? _truncateSnippet(rawContent, 120)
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

  final String contextHeader =
      milestone.journeyTitle?.trim().isNotEmpty == true
      ? milestone.journeyTitle!.trim()
      : (authorLabel != null ? '$label · $authorLabel' : label);

  final String externalShareText = shareUrl.isNotEmpty
      ? '$teaserText\n\nRead on Healing Milestones'
      : teaserText;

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
      previewTitle: contextHeader,
      previewSubtitle: previewSnippet.isNotEmpty
          ? previewSnippet
          : (authorLabel != null ? 'By $authorLabel' : null),
      copyableText: isPrivate ? teaserText : null,
      copyLinkText: shareUrl.isNotEmpty ? '$contextHeader\n$shareUrl' : null,
      shareUrl: shareUrl,
      shareText: externalShareText,
      shareSubject: '$contextHeader · Healing Milestones',
      qrBottomText: qrBottomText,
      headerNotice: isPrivate
          ? 'This entry is Private — no public link will be included.'
          : null,
    ),
  );
}
