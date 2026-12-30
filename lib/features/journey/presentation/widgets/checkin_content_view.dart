import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/utils/share_utils.dart';
import 'package:healing_milestones/shared/widgets/universal_comments_thread.dart';
import '../../data/models/journey_models.dart';
import '../../data/providers/journey_providers.dart';
import '../../data/providers/paginated_journey_milestones_provider.dart';
import '../screens/journey_detail_screen.dart';
import 'audio_player_widget.dart';
import 'public_journey_detail_overlay.dart';

/// Guided section template definition for clinical tags (Case Study / Protocol / Research).
class ClinicalTemplateField {
  final String keyLabel;
  final String hint;
  final bool isHighlight;

  const ClinicalTemplateField({
    required this.keyLabel,
    required this.hint,
    this.isHighlight = false,
  });
}

class ClinicalSection {
  final String heading;
  final String body;
  final bool isHighlight;

  const ClinicalSection({
    required this.heading,
    required this.body,
    this.isHighlight = false,
  });
}

const Map<ProfessionalTag, List<ClinicalTemplateField>> kClinicalTemplates = {
  ProfessionalTag.caseStudy: [
    ClinicalTemplateField(
      keyLabel: 'Context',
      hint: 'Patient presentation, symptoms, or background...',
    ),
    ClinicalTemplateField(
      keyLabel: 'Approach',
      hint: 'Evaluation, treatment plan, or intervention used...',
    ),
    ClinicalTemplateField(
      keyLabel: 'Key Takeaway',
      hint: 'Main clinical lesson or outcome worth remembering...',
      isHighlight: true,
    ),
  ],
  ProfessionalTag.protocol: [
    ClinicalTemplateField(
      keyLabel: 'Goal',
      hint: 'Who this routine is for and what it helps with...',
    ),
    ClinicalTemplateField(
      keyLabel: 'Steps',
      hint: 'Clear step-by-step routine, timing, or frequency...',
    ),
    ClinicalTemplateField(
      keyLabel: 'Watch-Outs',
      hint: 'Red flags, precautions, or when to consult a doctor...',
      isHighlight: true,
    ),
  ],
  ProfessionalTag.research: [
    ClinicalTemplateField(
      keyLabel: 'Study / Topic',
      hint: 'What study, trial, or clinical paper this covers...',
    ),
    ClinicalTemplateField(
      keyLabel: 'Key Finding',
      hint: 'Core results or evidence in plain language...',
    ),
    ClinicalTemplateField(
      keyLabel: 'What It Means',
      hint: 'Practical takeaway for patients and caregivers...',
      isHighlight: true,
    ),
  ],
};

bool supportsClinicalTemplate(ProfessionalTag? tag) {
  return tag != null && kClinicalTemplates.containsKey(tag);
}

const Set<String> _knownSectionHeadings = {
  'context',
  'approach',
  'key takeaway',
  'goal',
  'steps',
  'watch-outs',
  'study / topic',
  'key finding',
  'what it means',
};

const Set<String> _highlightHeadings = {
  'key takeaway',
  'watch-outs',
  'what it means',
};

/// Formats filled guided clinical fields into clean, backwards-compatible plain text.
String formatClinicalTemplate(
  List<ClinicalTemplateField> fields,
  List<String> values,
) {
  final buffer = StringBuffer();
  for (int i = 0; i < fields.length && i < values.length; i++) {
    final text = values[i].trim();
    if (text.isEmpty) continue;
    if (buffer.isNotEmpty) buffer.write('\n\n');
    buffer.write('${fields[i].keyLabel}:\n$text');
  }
  return buffer.toString();
}

/// Detects structured clinical sections from plain check-in text (returns empty if free-form).
List<ClinicalSection> parseStructuredCheckIn(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final lines = raw.replaceAll('\r\n', '\n').split('\n');

  final List<ClinicalSection> sections = [];
  String? currentHeading;
  final List<String> currentBodyLines = [];

  void flush() {
    final heading = currentHeading;
    if (heading != null) {
      final body = currentBodyLines.join('\n').trim();
      if (body.isNotEmpty) {
        sections.add(
          ClinicalSection(
            heading: heading,
            body: body,
            isHighlight: _highlightHeadings.contains(heading.toLowerCase()),
          ),
        );
      }
    }
    currentBodyLines.clear();
  }

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();
    String? matchedHeading;
    String? inlineRest;

    final colonIdx = trimmed.indexOf(':');
    if (colonIdx > 0 && colonIdx <= 24) {
      final candidate = trimmed.substring(0, colonIdx).trim();
      if (_knownSectionHeadings.contains(candidate.toLowerCase())) {
        matchedHeading = candidate;
        inlineRest = trimmed.substring(colonIdx + 1).trim();
      }
    }

    if (matchedHeading != null) {
      flush();
      currentHeading = matchedHeading;
      if (inlineRest != null && inlineRest.isNotEmpty) {
        currentBodyLines.add(inlineRest);
      }
    } else if (currentHeading != null) {
      currentBodyLines.add(rawLine);
    }
  }
  flush();

  // Require at least 2 recognized sections to treat as structured
  return sections.length >= 2 ? sections : const [];
}

/// Estimates reading time in minutes (returns null for quick posts under ~90 words).
String? estimateReadTimeLabel(String text) {
  final words = text
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .length;
  if (words < 90) return null;
  final mins = (words / 190).ceil().clamp(1, 30);
  return '$mins min read';
}

String _readerActionLabel(JourneyMilestoneModel milestone) {
  switch (milestone.professionalTag) {
    case ProfessionalTag.caseStudy:
      return 'Read full case study';
    case ProfessionalTag.protocol:
      return 'Read full protocol';
    case ProfessionalTag.research:
      return 'Read full research';
    case ProfessionalTag.findings:
      return 'Read full findings';
    default:
      return 'Read full note';
  }
}

/// Smart 3-tier check-in content preview for Feed Cards & Timeline Nodes:
/// - Short (<= 5 lines): displays in full
/// - Medium (6..13 lines & < 520 chars): clamps at 5 lines with smooth inline Read more / Show less
/// - Long (>= 14 lines OR >= 520 chars OR multi-section clinical post): clamps cleanly & opens CheckInReaderSheet
class ExpandableCheckInContent extends StatefulWidget {
  final JourneyMilestoneModel milestone;
  final TextStyle? textStyle;
  final int previewMaxLines;

  const ExpandableCheckInContent({
    super.key,
    required this.milestone,
    this.textStyle,
    this.previewMaxLines = 5,
  });

  @override
  State<ExpandableCheckInContent> createState() =>
      _ExpandableCheckInContentState();
}

class _ExpandableCheckInContentState extends State<ExpandableCheckInContent> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final content = widget.milestone.content?.trim() ?? '';
    if (content.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final effectiveStyle =
        widget.textStyle ??
        theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurface,
          height: 1.5,
        ) ??
        const TextStyle(fontSize: 14, height: 1.5);

    final sections = parseStructuredCheckIn(content);
    final readTime = estimateReadTimeLabel(content);

    // Structured clinical post preview (Case Study / Protocol / Research)
    if (sections.isNotEmpty) {
      return _buildStructuredPreview(
        context: context,
        theme: theme,
        primary: primary,
        effectiveStyle: effectiveStyle,
        sections: sections,
        readTime: readTime,
      );
    }

    // Compute available text width without LayoutBuilder so this widget works
    // safely inside IntrinsicHeight (used by TimelineNode).
    final double maxWidth = (MediaQuery.sizeOf(context).width - 96).clamp(
      180.0,
      720.0,
    );

    final painter = TextPainter(
      text: TextSpan(text: content, style: effectiveStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);

    final lineCount = painter.computeLineMetrics().length;
    final isOverflowing = lineCount > widget.previewMaxLines;

    // Tier 1: Short — show completely, no clutter
    if (!isOverflowing) {
      return Text(content, style: effectiveStyle);
    }

    // Tier 3: Long — open full Reader Sheet
    final bool isVeryLong =
        lineCount >= 13 ||
        content.length >= 520 ||
        (widget.milestone.professionalTag == ProfessionalTag.caseStudy ||
            widget.milestone.professionalTag == ProfessionalTag.protocol ||
            widget.milestone.professionalTag == ProfessionalTag.research);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: Text(
            content,
            style: effectiveStyle,
            maxLines: (!isVeryLong && _isExpanded)
                ? null
                : widget.previewMaxLines,
            overflow: (!isVeryLong && _isExpanded)
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (isVeryLong)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  CheckInReaderSheet.show(
                    context,
                    milestone: widget.milestone,
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _readerActionLabel(widget.milestone),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: primary,
                      ),
                    ],
                  ),
                ),
              )
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _isExpanded = !_isExpanded);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    _isExpanded ? 'Show less' : 'Read more',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            if (readTime != null) ...[
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      readTime,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildStructuredPreview({
    required BuildContext context,
    required ThemeData theme,
    required Color primary,
    required TextStyle effectiveStyle,
    required List<ClinicalSection> sections,
    required String? readTime,
  }) {
    final first = sections.first;
    final highlight = sections.where((s) => s.isHighlight).firstOrNull;
    final bool hasMoreContent =
        sections.length > 2 ||
        (highlight == null && sections.length > 1) ||
        (widget.milestone.content?.length ?? 0) > 260;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // First section snippet
        Text(
          first.heading.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(
            color: primary,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          first.body,
          style: effectiveStyle,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),

        // Key Takeaway / Highlight teaser (if distinct from first)
        if (highlight != null && highlight != first) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: primary.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  highlight.heading.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    fontSize: 9.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  highlight.body,
                  style: effectiveStyle.copyWith(fontSize: 13.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],

        if (hasMoreContent) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  CheckInReaderSheet.show(
                    context,
                    milestone: widget.milestone,
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _readerActionLabel(widget.milestone),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: primary,
                      ),
                    ],
                  ),
                ),
              ),
              if (readTime != null) ...[
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        readTime,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Calm, publication-grade full Reader Bottom Sheet for long check-ins,
/// standalone check-ins, and structured doctor Case Studies / Protocols / Research.
class CheckInReaderSheet extends ConsumerStatefulWidget {
  final JourneyMilestoneModel milestone;

  const CheckInReaderSheet({super.key, required this.milestone});

  static Future<void> show(
    BuildContext context, {
    required JourneyMilestoneModel milestone,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => CheckInReaderSheet(milestone: milestone),
    );
  }

  @override
  ConsumerState<CheckInReaderSheet> createState() => _CheckInReaderSheetState();
}

class _CheckInReaderSheetState extends ConsumerState<CheckInReaderSheet> {
  late JourneyMilestoneModel _milestone;

  @override
  void initState() {
    super.initState();
    _milestone = widget.milestone;
  }

  Future<void> _toggleReaction(String reactionType) async {
    HapticFeedback.selectionClick();
    final previous = _milestone;
    final updated = _milestone.toggleReactionOptimistically(reactionType);
    setState(() => _milestone = updated);

    // Sync optimistic state across feeds
    ref
        .read(recommendedMilestonesProvider.notifier)
        .updateMilestoneLocally(updated);
    ref
        .read(followingMilestonesProvider.notifier)
        .updateMilestoneLocally(updated);
    ref
        .read(myFloatingMilestonesProvider.notifier)
        .updateMilestoneLocally(updated);
    ref.read(allCheckinsProvider.notifier).updateMilestoneLocally(updated);
    if (_milestone.journeyId != null) {
      ref
          .read(
            paginatedJourneyMilestonesProvider(_milestone.journeyId!).notifier,
          )
          .updateMilestoneLocally(updated);
      ref
          .read(
            paginatedJourneyMilestonesProvider(
              _milestone.journeyId!,
              isPublic: true,
            ).notifier,
          )
          .updateMilestoneLocally(updated);
    }

    try {
      await ref
          .read(journeyRepositoryProvider)
          .reactToMilestone(_milestone.id, reactionType);
    } catch (e) {
      if (mounted) {
        setState(() => _milestone = previous);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to react: $e')));
      }
    }
  }

  void _openLinkedJourney() {
    if (_milestone.journeyId == null) return;
    Navigator.of(context).pop();
    if (_milestone.authorUid != null &&
        _milestone.authorUid == FirebaseAuth.instance.currentUser?.uid) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => JourneyDetailScreen(
            journeyId: _milestone.journeyId!,
            title: _milestone.journeyTitle ?? 'Journey',
            categories: _milestone.journeyCategories,
            visibility: _milestone.visibility,
            isMine: _milestone.isMine,
          ),
        ),
      );
    } else {
      PublicJourneyDetailOverlay.show(
        context,
        journeyId: _milestone.journeyId!,
        title: _milestone.journeyTitle ?? 'Journey',
        categories: _milestone.journeyCategories,
        authorName: _milestone.authorName,
        authorAvatar: _milestone.authorAvatar,
        authorId: _milestone.authorUid ?? _milestone.userId,
        authorRole: _milestone.authorRole,
        authorIsVerified: _milestone.authorIsVerified,
        isMine: _milestone.isMine,
        visibility: _milestone.visibility,
        initialIsFollowing: _milestone.isFollowing,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final content = _milestone.content?.trim() ?? '';
    final sections = parseStructuredCheckIn(content);
    final readTime = estimateReadTimeLabel(content);

    final bool isAnonymous =
        _milestone.visibility == MilestoneVisibility.anonymous;
    final String displayAuthor = isAnonymous
        ? (_milestone.isMine ? 'Anonymous (You)' : 'Anonymous')
        : (_milestone.authorName ?? 'Member');

    final bool hasProTag = _milestone.professionalTag != null;
    final String badgeText = hasProTag
        ? _milestone.professionalTag!.displayName.toUpperCase()
        : (_milestone.emotionStatus?.displayName.toUpperCase() ?? 'CHECK-IN');
    final Color badgeColor = hasProTag
        ? primary
        : (_milestone.emotionStatus?.category.color ?? primary);

    final reactions = const [
      ('love', '❤️'),
      ('support', '🙏'),
      ('strength', '💪'),
      ('spark', '✨'),
    ];

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.22),
              ),
            ),
          ),
          child: Column(
            children: [
              // Drag handle + Top Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.dividerColor.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (isAnonymous) return;
                            final authorId =
                                (_milestone.authorUid?.isNotEmpty == true)
                                ? _milestone.authorUid!
                                : _milestone.userId;
                            if (authorId.isNotEmpty) {
                              Navigator.of(context).pop();
                              context.push(AppRoutes.publicProfile(authorId));
                            }
                          },
                          child: AppAvatar(
                            imageUrl: _milestone.authorAvatar,
                            radius: 20,
                            role: _milestone.authorRole,
                            isAnonymous: isAnonymous,
                            showRing: true,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      displayAuthor,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (_milestone.authorIsVerified &&
                                      !isAnonymous) ...[
                                    const SizedBox(width: 4),
                                    UserBadge(
                                      role: UserBadge.parseRole(
                                        _milestone.authorRole,
                                      ),
                                      isVerified: true,
                                      iconSize: 14,
                                    ),
                                  ],
                                ],
                              ),
                              if (_milestone.authorTitle != null &&
                                  _milestone.authorTitle!.isNotEmpty &&
                                  !isAnonymous)
                                Text(
                                  _milestone.authorTitle!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              Text(
                                DateFormat(
                                  'MMM d, y  ·  h:mm a',
                                ).format(_milestone.createdAt),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            showCheckInShareOptions(context, _milestone);
                          },
                          tooltip: 'Share',
                          icon: Icon(
                            Icons.share_outlined,
                            size: 20,
                            color: primary,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, size: 22),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              Divider(
                height: 1,
                color: theme.dividerColor.withValues(alpha: 0.16),
              ),

              // Scrollable editorial reading body
              Expanded(
                child: ListView(
                  controller: scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
                  children: [
                    // Metadata pills (Tag/Mood + Reading Time + Journey Link)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: hasProTag
                                ? primary
                                : badgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: hasProTag
                                ? null
                                : Border.all(
                                    color: badgeColor.withValues(alpha: 0.3),
                                  ),
                          ),
                          child: Text(
                            badgeText,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: hasProTag
                                  ? theme.colorScheme.onPrimary
                                  : badgeColor,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                        if (readTime != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.06,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  readTime,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (_milestone.journeyTitle != null &&
                            _milestone.journeyId != null)
                          InkWell(
                            onTap: _openLinkedJourney,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.folder_rounded,
                                    size: 12,
                                    color: primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      _milestone.journeyTitle!,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 14,
                                    color: primary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Structured Clinical Sections OR Spacious Full Note
                    if (sections.isNotEmpty)
                      ...sections.map((section) {
                        if (section.isHighlight) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 18),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: primary.withValues(alpha: 0.32),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  section.heading.toUpperCase(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                SelectableText(
                                  section.body,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    height: 1.65,
                                    fontSize: 15.5,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                section.heading.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: primary,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              const SizedBox(height: 6),
                              SelectableText(
                                section.body,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  height: 1.68,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        );
                      })
                    else if (content.isNotEmpty)
                      SelectableText(
                        content,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          height: 1.68,
                          fontSize: 16,
                        ),
                      ),

                    if (_milestone.audioUrl != null &&
                        _milestone.audioUrl!.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      AudioPlayerWidget(audioUrl: _milestone.audioUrl!),
                    ],
                  ],
                ),
              ),

              // Pinned Bottom Reactions & Comments Bar
              Container(
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor.withValues(alpha: 0.7),
                  border: Border(
                    top: BorderSide(
                      color: theme.dividerColor.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: reactions.map((entry) {
                              final key = entry.$1;
                              final emoji = entry.$2;
                              final count = _milestone.reactionCounts[key] ?? 0;
                              final selected = _milestone.userReaction == key;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: InkWell(
                                  onTap: () => _toggleReaction(key),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? primary.withValues(alpha: 0.16)
                                          : theme.colorScheme.surface,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: selected
                                            ? primary.withValues(alpha: 0.55)
                                            : theme.dividerColor.withValues(
                                                alpha: 0.2,
                                              ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          emoji,
                                          style: const TextStyle(fontSize: 14),
                                        ),
                                        if (count > 0) ...[
                                          const SizedBox(width: 5),
                                          Text(
                                            '$count',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: selected
                                                      ? primary
                                                      : theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          showCheckInShareOptions(context, _milestone);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Icon(
                            Icons.share_outlined,
                            size: 16,
                            color: primary,
                          ),
                        ),
                      ),
                      if (_milestone.areCommentsEnabled) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () {
                            showUniversalCommentsBottomSheet(
                              context,
                              targetId: _milestone.id,
                              ownerId: _milestone.userId,
                              threadType: CommentThreadType.journey,
                              journeyId: _milestone.journeyId,
                            );
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: primary.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16,
                                  color: primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _milestone.commentCount > 0
                                      ? '${_milestone.commentCount}'
                                      : 'Comment',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
