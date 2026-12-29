import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:healing_milestones/features/journey/presentation/widgets/audio_player_widget.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../../core/models/user_model.dart';
import '../../../../main.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../posts/data/story_providers.dart';
import '../../data/models/journey_models.dart';
import '../../data/providers/journey_providers.dart';
import '../../data/providers/paginated_journey_milestones_provider.dart';
import '../widgets/tree_history_strip.dart';
import 'checkin_content_view.dart';
import 'visibility_picker_sheet.dart';

class LogMilestoneOverlay extends ConsumerStatefulWidget {
  final String? initialJourneyId;
  final JourneyMilestoneModel? initialMilestone;

  const LogMilestoneOverlay({
    super.key,
    this.initialJourneyId,
    this.initialMilestone,
  });

  static Future<void> show(
    BuildContext context, {
    String? journeyId,
    JourneyMilestoneModel? milestone,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (context, animation, secondaryAnimation) {
        return LogMilestoneOverlay(
          initialJourneyId: journeyId,
          initialMilestone: milestone,
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  ConsumerState<LogMilestoneOverlay> createState() =>
      _LogMilestoneOverlayState();
}

class _LogMilestoneOverlayState extends ConsumerState<LogMilestoneOverlay> {
  int _step = 0; // 0 = Mood / Update Type ritual picker, 1 = Reflection composer
  bool _stepForward = true;
  bool _usePersonalMode = false; // Allows Doctors to optionally log personal mood

  EmotionCategory _selectedCategory = EmotionCategory.positive;
  EmotionStatus? _selectedEmotion;
  ProfessionalTag? _selectedTag;
  MilestoneVisibility _selectedVisibility = MilestoneVisibility.public;
  bool _areCommentsEnabled = false;
  String? _selectedJourneyId;
  String? _selectedJourneyTitle;
  MilestoneVisibility? _selectedJourneyVisibility;

  final TextEditingController _contentController = TextEditingController();
  final List<TextEditingController> _templateControllers = List.generate(
    3,
    (_) => TextEditingController(),
  );
  bool _useClinicalTemplate = false;
  bool _userOptedFreeWrite = false;
  final FocusNode _noteFocusNode = FocusNode();
  bool _isSubmitting = false;

  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  String? _audioPath;
  Timer? _advanceTimer;

  bool get _isEditing => widget.initialMilestone != null;

  @override
  void initState() {
    super.initState();
    _selectedJourneyId =
        widget.initialJourneyId ?? widget.initialMilestone?.journeyId;
    _selectedJourneyTitle = widget.initialMilestone?.journeyTitle;

    if (widget.initialMilestone != null) {
      final m = widget.initialMilestone!;
      _selectedEmotion = m.emotionStatus;
      if (m.emotionStatus != null) {
        _selectedCategory = m.emotionStatus!.category;
      }
      _selectedTag = m.professionalTag;
      if (m.emotionStatus != null && m.professionalTag == null) {
        _usePersonalMode = true;
      }
      _selectedVisibility = m.visibility;
      _areCommentsEnabled = m.areCommentsEnabled;
      if (m.content != null) {
        _contentController.text = m.content!;
        if (supportsClinicalTemplate(m.professionalTag) &&
            parseStructuredCheckIn(m.content).isNotEmpty) {
          _useClinicalTemplate = true;
          _loadContentIntoTemplate(m.professionalTag!);
        }
      }
      if (m.audioUrl != null && m.audioUrl!.isNotEmpty) {
        _audioPath = m.audioUrl;
      }
      _step = 1;
    } else {
      _selectedVisibility = MilestoneVisibility.public;
      _step = 0;
    }
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _contentController.dispose();
    for (final c in _templateControllers) {
      c.dispose();
    }
    _noteFocusNode.dispose();
    _audioRecorder.dispose();
    super.dispose();
  }

  void _syncTemplateToContent() {
    final tag = _selectedTag;
    if (tag == null) return;
    final fields = kClinicalTemplates[tag];
    if (fields == null) return;
    _contentController.text = formatClinicalTemplate(
      fields,
      _templateControllers.map((c) => c.text).toList(),
    );
  }

  void _loadContentIntoTemplate(ProfessionalTag tag) {
    final fields = kClinicalTemplates[tag];
    if (fields == null) return;
    for (final c in _templateControllers) {
      c.clear();
    }
    final raw = _contentController.text.trim();
    if (raw.isEmpty) return;

    final parsed = parseStructuredCheckIn(raw);
    if (parsed.isNotEmpty) {
      for (int i = 0; i < fields.length && i < _templateControllers.length; i++) {
        final match = parsed.where(
          (s) => s.heading.toLowerCase() == fields[i].keyLabel.toLowerCase(),
        );
        if (match.isNotEmpty) {
          _templateControllers[i].text = match.first.body;
        }
      }
      // Fallback: if parsed from a different tag's template, preserve bodies positionally
      if (_templateControllers.every((c) => c.text.isEmpty)) {
        for (int i = 0; i < parsed.length && i < _templateControllers.length; i++) {
          _templateControllers[i].text = parsed[i].body;
        }
      }
    } else {
      // Carry any already-written freeform draft into the first field so nothing is lost
      _templateControllers[0].text = raw;
    }
  }

  void _toggleClinicalTemplate(ProfessionalTag tag) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_useClinicalTemplate) {
        _syncTemplateToContent();
        _useClinicalTemplate = false;
        _userOptedFreeWrite = true;
      } else {
        _loadContentIntoTemplate(tag);
        _useClinicalTemplate = true;
        _userOptedFreeWrite = false;
        _syncTemplateToContent();
      }
    });
  }

  void _goToStep(int targetStep, {bool focusNote = false}) {
    _advanceTimer?.cancel();
    if (targetStep == 0) {
      _noteFocusNode.unfocus();
    }
    setState(() {
      _stepForward = targetStep >= _step;
      _step = targetStep;
    });
    if (focusNote && targetStep == 1) {
      Future.delayed(const Duration(milliseconds: 280), () {
        if (mounted && _step == 1) {
          _noteFocusNode.requestFocus();
        }
      });
    }
  }

  void _scheduleAdvanceToComposer() {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 160), () {
      if (mounted) {
        _goToStep(1, focusNote: true);
      }
    });
  }

  Future<void> _startRecording() async {
    try {
      if (await _audioRecorder.hasPermission()) {
        final dir = await getTemporaryDirectory();
        final path =
            '${dir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: path,
        );
        HapticFeedback.mediumImpact();
        setState(() {
          _isRecording = true;
          _audioPath = null;
        });
      }
    } catch (e) {
      debugPrint('Error starting record: $e');
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _audioRecorder.stop();
      HapticFeedback.lightImpact();
      setState(() {
        _isRecording = false;
        _audioPath = path;
      });
    } catch (e) {
      debugPrint('Error stopping record: $e');
    }
  }

  void _deleteRecording() {
    HapticFeedback.selectionClick();
    setState(() {
      _audioPath = null;
    });
  }

  IconData _emotionIcon(EmotionStatus status) {
    switch (status) {
      case EmotionStatus.proud:
        return Icons.emoji_events_rounded;
      case EmotionStatus.hopeful:
        return Icons.wb_sunny_rounded;
      case EmotionStatus.relieved:
        return Icons.air_rounded;
      case EmotionStatus.grateful:
        return Icons.favorite_rounded;
      case EmotionStatus.determined:
        return Icons.local_fire_department_rounded;
      case EmotionStatus.anxious:
        return Icons.waves_rounded;
      case EmotionStatus.grieving:
        return Icons.opacity_rounded;
      case EmotionStatus.exhausted:
        return Icons.battery_0_bar_rounded;
      case EmotionStatus.frustrated:
        return Icons.storm_rounded;
      case EmotionStatus.overwhelmed:
        return Icons.tsunami_rounded;
      case EmotionStatus.isolated:
        return Icons.person_off_rounded;
      case EmotionStatus.neutral:
        return Icons.sentiment_neutral_rounded;
      case EmotionStatus.reflective:
        return Icons.lightbulb_rounded;
      case EmotionStatus.waiting:
        return Icons.hourglass_empty_rounded;
    }
  }

  String _emotionCue(EmotionStatus status) {
    switch (status) {
      case EmotionStatus.proud:
        return 'A milestone earned';
      case EmotionStatus.hopeful:
        return 'Seeing light ahead';
      case EmotionStatus.relieved:
        return 'Weight lifted off';
      case EmotionStatus.grateful:
        return 'Appreciating today';
      case EmotionStatus.determined:
        return 'Focused & steady';
      case EmotionStatus.anxious:
        return 'Restless or uneasy';
      case EmotionStatus.grieving:
        return 'Holding a heavy loss';
      case EmotionStatus.exhausted:
        return 'Running low today';
      case EmotionStatus.frustrated:
        return 'Feeling stuck';
      case EmotionStatus.overwhelmed:
        return 'A lot on your plate';
      case EmotionStatus.isolated:
        return 'Feeling alone in this';
      case EmotionStatus.neutral:
        return 'Quiet, steady day';
      case EmotionStatus.reflective:
        return 'Looking inward';
      case EmotionStatus.waiting:
        return 'In between moments';
    }
  }

  String _emotionPrompt(EmotionStatus status) {
    switch (status) {
      case EmotionStatus.proud:
        return 'Celebrate it — what step are you proud of today?';
      case EmotionStatus.hopeful:
        return 'What gave you a spark of hope today?';
      case EmotionStatus.relieved:
        return 'What finally eased up or felt lighter?';
      case EmotionStatus.grateful:
        return 'What small moment or person are you grateful for?';
      case EmotionStatus.determined:
        return 'What are you committing to next on your path?';
      case EmotionStatus.anxious:
        return 'What’s racing through your mind? Let it out here.';
      case EmotionStatus.grieving:
        return 'Take your time — honor whatever you’re feeling right now.';
      case EmotionStatus.exhausted:
        return 'No pressure to write much. How can you be gentle with yourself?';
      case EmotionStatus.frustrated:
        return 'What felt harder than it should have today?';
      case EmotionStatus.overwhelmed:
        return 'Put down one thing that feels heavy right now.';
      case EmotionStatus.isolated:
        return 'Share what you wish someone understood today.';
      case EmotionStatus.neutral:
        return 'Even ordinary days count. What stood out today?';
      case EmotionStatus.reflective:
        return 'What pattern or lesson have you been noticing lately?';
      case EmotionStatus.waiting:
        return 'What are you waiting on, and how are you holding up?';
    }
  }

  List<ProfessionalTag> _orderedTagsForRole(UserRole role) {
    if (role == UserRole.organization) {
      return const [
        ProfessionalTag.announcement,
        ProfessionalTag.healthTip,
        ProfessionalTag.protocol,
        ProfessionalTag.research,
        ProfessionalTag.findings,
        ProfessionalTag.caseStudy,
      ];
    }
    return const [
      ProfessionalTag.healthTip,
      ProfessionalTag.protocol,
      ProfessionalTag.caseStudy,
      ProfessionalTag.findings,
      ProfessionalTag.research,
      ProfessionalTag.announcement,
    ];
  }

  IconData _tagIcon(ProfessionalTag tag, {required bool isOrg}) {
    switch (tag) {
      case ProfessionalTag.healthTip:
        return isOrg
            ? Icons.volunteer_activism_rounded
            : Icons.tips_and_updates_rounded;
      case ProfessionalTag.protocol:
        return isOrg ? Icons.checklist_rounded : Icons.fact_check_rounded;
      case ProfessionalTag.caseStudy:
        return isOrg ? Icons.groups_rounded : Icons.medical_information_rounded;
      case ProfessionalTag.findings:
        return isOrg ? Icons.insights_rounded : Icons.biotech_rounded;
      case ProfessionalTag.research:
        return isOrg ? Icons.menu_book_rounded : Icons.science_rounded;
      case ProfessionalTag.announcement:
        return Icons.campaign_rounded;
    }
  }

  String _tagCue(ProfessionalTag tag, {required bool isOrg}) {
    if (isOrg) {
      switch (tag) {
        case ProfessionalTag.announcement:
          return 'Camps, drives & news';
        case ProfessionalTag.healthTip:
          return 'Community wellness tip';
        case ProfessionalTag.protocol:
          return 'Care & support guide';
        case ProfessionalTag.research:
          return 'Reports & resources';
        case ProfessionalTag.findings:
          return 'Impact & highlights';
        case ProfessionalTag.caseStudy:
          return 'Community spotlight';
      }
    }
    switch (tag) {
      case ProfessionalTag.healthTip:
        return 'Practical daily advice';
      case ProfessionalTag.protocol:
        return 'Goal · Steps · Watch-Outs';
      case ProfessionalTag.caseStudy:
        return 'Context · Approach · Takeaway';
      case ProfessionalTag.findings:
        return 'Observations & outcomes';
      case ProfessionalTag.research:
        return 'Topic · Finding · Takeaway';
      case ProfessionalTag.announcement:
        return 'Sessions & updates';
    }
  }

  String _tagPrompt(ProfessionalTag tag, {required bool isOrg}) {
    if (isOrg) {
      switch (tag) {
        case ProfessionalTag.announcement:
          return 'Share event details, dates, location, or how people can join...';
        case ProfessionalTag.healthTip:
          return 'Share practical preventive or wellness guidance for your community...';
        case ProfessionalTag.protocol:
          return 'Outline clear steps or care resources people can follow...';
        case ProfessionalTag.research:
          return 'Summarize key findings or helpful resources worth reading...';
        case ProfessionalTag.findings:
          return 'Highlight impact numbers, feedback, or community takeaways...';
        case ProfessionalTag.caseStudy:
          return 'Share a real story or milestone from your community...';
      }
    }
    switch (tag) {
      case ProfessionalTag.healthTip:
        return 'Share one clear, actionable tip patients can apply today...';
      case ProfessionalTag.protocol:
        return 'Walk through the routine, frequency, and what to watch for...';
      case ProfessionalTag.caseStudy:
        return 'Share the context, approach, and key clinical takeaway...';
      case ProfessionalTag.findings:
        return 'What new pattern or clinical observation stood out recently?';
      case ProfessionalTag.research:
        return 'Break down a recent study in plain, helpful language...';
      case ProfessionalTag.announcement:
        return 'Share clinic updates, Q&A sessions, or important notices...';
    }
  }

  Future<void> _showVisibilitySheet({required bool isProMode}) async {
    _noteFocusNode.unfocus();
    final picked = await showVisibilityPickerSheet(
      context,
      current: _selectedVisibility,
      allowAnonymous: !isProMode,
      isProMode: isProMode,
    );

    if (picked != null && mounted) {
      setState(() => _selectedVisibility = picked);
    }
  }

  Future<void> _showJourneyPickerSheet(List<JourneyModel> activeJourneys) async {
    _noteFocusNode.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final primary = theme.colorScheme.primary;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.6,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.2),
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                const SizedBox(height: 18),
                Text(
                  'Add to a Journey?',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Keep it standalone or file it inside an active journey.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      _JourneyOptionTile(
                        title: 'Standalone Check-In',
                        subtitle: 'Not linked to a specific journey folder',
                        icon: Icons.auto_awesome_outlined,
                        selected: _selectedJourneyId == null,
                        accent: primary,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedJourneyId = null;
                            _selectedJourneyTitle = null;
                            _selectedJourneyVisibility = null;
                          });
                          Navigator.of(ctx).pop();
                        },
                      ),
                      ...activeJourneys.map((journey) {
                        final selected = _selectedJourneyId == journey.id;
                        return _JourneyOptionTile(
                          title: journey.title,
                          subtitle:
                              'Inherits ${visibilityLabel(journey.visibility)} visibility',
                          icon: Icons.folder_rounded,
                          selected: selected,
                          accent: primary,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedJourneyId = journey.id;
                              _selectedJourneyTitle = journey.title;
                              _selectedJourneyVisibility = journey.visibility;
                            });
                            Navigator.of(ctx).pop();
                          },
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submit({
    required bool isProMode,
    required bool isFloating,
  }) async {
    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(journeyRepositoryProvider);

      String? audioUrl;
      if (_audioPath != null && !_audioPath!.startsWith('http')) {
        final r2 = ref.read(storageRepositoryProvider);
        audioUrl = await r2.uploadAudio(File(_audioPath!));
      } else if (_audioPath != null) {
        audioUrl = _audioPath;
      }

      final trimmedContent = _contentController.text.trim();
      final effectiveVisibility = (isProMode &&
              _selectedVisibility == MilestoneVisibility.anonymous)
          ? MilestoneVisibility.public
          : _selectedVisibility;

      if (_isEditing) {
        if (widget.initialMilestone?.audioUrl != null &&
            audioUrl != widget.initialMilestone!.audioUrl) {
          try {
            ref
                .read(storageRepositoryProvider)
                .deleteImageFromUrl(widget.initialMilestone!.audioUrl!);
          } catch (e) {
            debugPrint('Failed to delete orphaned audio: $e');
          }
        }

        await repo.updateMilestone(
          milestoneId: widget.initialMilestone!.id,
          emotionStatus: isProMode ? null : _selectedEmotion,
          professionalTag: isProMode ? _selectedTag : null,
          audioUrl: audioUrl,
          content: trimmedContent.isEmpty ? null : trimmedContent,
          visibility: isFloating ? effectiveVisibility : null,
          areCommentsEnabled: _areCommentsEnabled,
        );
      } else {
        await repo.createMilestone(
          journeyId: _selectedJourneyId,
          emotionStatus: isProMode ? null : _selectedEmotion,
          professionalTag: isProMode ? _selectedTag : null,
          audioUrl: audioUrl,
          content: trimmedContent.isEmpty ? null : trimmedContent,
          visibility: isFloating
              ? effectiveVisibility
              : (_selectedJourneyVisibility ?? MilestoneVisibility.public),
          areCommentsEnabled: _areCommentsEnabled,
        );
      }

      final targetJourneyId =
          _selectedJourneyId ?? widget.initialMilestone?.journeyId;
      if (targetJourneyId != null) {
        ref.invalidate(paginatedJourneyMilestonesProvider(targetJourneyId));
      } else {
        ref.invalidate(myFloatingMilestonesProvider);
        ref.invalidate(allCheckinsProvider);
      }

      ref.invalidate(recommendedMilestonesProvider);
      ref.invalidate(followingMilestonesProvider);

      if (!_isEditing) {
        ref.read(selectedTreeDateProvider.notifier).state = null;
        ref.read(treeWaterTriggerProvider.notifier).trigger();
        ref.read(authProvider.notifier).refreshUser();
        ref.invalidate(treeHistoryProvider);
      }

      HapticFeedback.mediumImpact();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save check-in: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final role = user?.role ?? UserRole.member;
    final bool isOrg = role == UserRole.organization;
    final bool isHealthcarePro = role == UserRole.healthcareProfessional;
    final bool isProMode = isOrg || (isHealthcarePro && !_usePersonalMode);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    final bool isFloating = _selectedJourneyId == null;
    final bool canPickJourney = !_isEditing && widget.initialJourneyId == null;
    final activeJourneys = canPickJourney
        ? (ref.watch(myJourneysProvider).value ?? const <JourneyModel>[])
              .where((j) => j.status == JourneyStatus.active)
              .toList()
        : const <JourneyModel>[];

    final MilestoneVisibility displayedVisibility = (isProMode &&
            _selectedVisibility == MilestoneVisibility.anonymous)
        ? MilestoneVisibility.public
        : _selectedVisibility;

    final bool watersTreeNow = !_isEditing && !(user?.wateredToday ?? false);

    final String headerBadgeText = _isEditing
        ? (isProMode ? 'Edit Update' : 'Edit Check-In')
        : isOrg
        ? 'Community Update'
        : isProMode
        ? 'Clinical Update'
        : (_selectedJourneyId != null ? 'Journey Step' : 'Daily Check-In');

    final String submitLabel = _isEditing
        ? 'Save Changes'
        : _selectedJourneyId != null
        ? 'Log Step'
        : isOrg
        ? 'Post Update'
        : isProMode
        ? 'Share Update'
        : 'Post Check-In';

    final bool hasSelection =
        isProMode ? _selectedTag != null : _selectedEmotion != null;
    final bool hasContent =
        _contentController.text.trim().isNotEmpty || _audioPath != null;
    final bool canSubmit =
        hasSelection && hasContent && !_isSubmitting && !_isRecording;

    return PopScope(
      canPop: _step == 0 || _isEditing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == 1 && !_isEditing) {
          _goToStep(0);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            // Clean thematic frosted backdrop (no off-theme full-screen color wash)
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  color: theme.scaffoldBackgroundColor.withValues(
                    alpha: isDark ? 0.90 : 0.94,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // --- TOP RITUAL HEADER ---
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _CircleGlassButton(
                              icon: _step == 1
                                  ? Icons.arrow_back_rounded
                                  : Icons.close_rounded,
                              onTap: () {
                                if (_step == 1) {
                                  _goToStep(0);
                                } else {
                                  Navigator.of(context).pop();
                                }
                              },
                            ),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    'STEP ${_step + 1} OF 2',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: primary,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.4,
                                      fontSize: 10,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    headerBadgeText,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_step == 1)
                              _CircleGlassButton(
                                icon: Icons.close_rounded,
                                onTap: () => Navigator.of(context).pop(),
                              )
                            else
                              const SizedBox(width: 44),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // 2-segment thematic progress bar
                        Row(
                          children: [
                            Expanded(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 260),
                                height: 3.5,
                                decoration: BoxDecoration(
                                  color: primary,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 260),
                                height: 3.5,
                                decoration: BoxDecoration(
                                  color: _step >= 1
                                      ? primary
                                      : theme.colorScheme.onSurface.withValues(
                                          alpha: isDark ? 0.14 : 0.12,
                                        ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // --- STEP BODY (Pinned top-left via layoutBuilder so short lists NEVER center-shift!) ---
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (currentChild, previousChildren) {
                        return Stack(
                          alignment: Alignment.topLeft,
                          fit: StackFit.expand,
                          children: [
                            ...previousChildren,
                            if (currentChild != null) currentChild,
                          ],
                        );
                      },
                      transitionBuilder: (child, animation) {
                        final beginX = _stepForward ? 0.06 : -0.06;
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: Offset(beginX, 0),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: _step == 0
                          ? _buildStepOnePicker(
                              key: const ValueKey('step_1'),
                              theme: theme,
                              isDark: isDark,
                              primary: primary,
                              role: role,
                              isOrg: isOrg,
                              isHealthcarePro: isHealthcarePro,
                              isProMode: isProMode,
                              watersTreeNow: watersTreeNow,
                            )
                          : _buildStepTwoComposer(
                              key: const ValueKey('step_2'),
                              theme: theme,
                              isDark: isDark,
                              primary: primary,
                              isOrg: isOrg,
                              isProMode: isProMode,
                              isFloating: isFloating,
                              canPickJourney: canPickJourney,
                              activeJourneys: activeJourneys,
                              displayedVisibility: displayedVisibility,
                              watersTreeNow: watersTreeNow,
                            ),
                    ),
                  ),

                  // --- PINNED BOTTOM CTA ---
                  if (_step == 0 && hasSelection)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => _goToStep(1, focusNote: true),
                          style: FilledButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 17),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Continue to Note',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(width: 8),
                              Icon(Icons.arrow_forward_rounded, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ),

                  if (_step == 1)
                    Container(
                      decoration: BoxDecoration(
                        color: theme.scaffoldBackgroundColor.withValues(
                          alpha: isDark ? 0.92 : 0.96,
                        ),
                        border: Border(
                          top: BorderSide(
                            color: theme.dividerColor.withValues(alpha: 0.14),
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: !canSubmit
                              ? null
                              : () => _submit(
                                  isProMode: isProMode,
                                  isFloating: isFloating,
                                ),
                          style: FilledButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            disabledBackgroundColor: theme.colorScheme.onSurface
                                .withValues(alpha: isDark ? 0.12 : 0.10),
                            disabledForegroundColor: theme.colorScheme.onSurface
                                .withValues(alpha: 0.36),
                            padding: const EdgeInsets.symmetric(vertical: 17),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                            elevation: canSubmit ? 6 : 0,
                            shadowColor: primary.withValues(alpha: 0.35),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: AppLoader.small(),
                                )
                              : Text(
                                  submitLabel,
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepOnePicker({
    required Key key,
    required ThemeData theme,
    required bool isDark,
    required Color primary,
    required UserRole role,
    required bool isOrg,
    required bool isHealthcarePro,
    required bool isProMode,
    required bool watersTreeNow,
  }) {
    final String headline = isOrg
        ? 'What update are you posting?'
        : isProMode
        ? 'What are you sharing today?'
        : _selectedJourneyId != null
        ? 'How is this step feeling?'
        : 'How are you feeling right now?';

    final String subtitle = isOrg
        ? 'Pick a category so your community immediately knows what this update covers.'
        : isProMode
        ? 'Choose an update type so patients and peers know its clinical focus.'
        : 'Tap what fits this moment — we’ll carry it gently into your note.';

    return SingleChildScrollView(
      key: key,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Optional Doctor Clinical / Personal switcher (purely thematic)
          if (isHealthcarePro) ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.18),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeToggleTab(
                      label: 'Clinical Update',
                      icon: Icons.medical_services_outlined,
                      selected: !_usePersonalMode,
                      accent: primary,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _usePersonalMode = false);
                      },
                    ),
                  ),
                  Expanded(
                    child: _ModeToggleTab(
                      label: 'Personal Check-In',
                      icon: Icons.favorite_border_rounded,
                      selected: _usePersonalMode,
                      accent: primary,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _usePersonalMode = true);
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],

          if (watersTreeNow && !isOrg) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.22),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.water_drop_rounded,
                    size: 14,
                    color: primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Waters your Gratitude Tree today',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          Text(
            headline,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 22),

          if (isProMode)
            _buildProfessionalCardGrid(
              theme: theme,
              isDark: isDark,
              role: role,
              isOrg: isOrg,
              primary: primary,
            )
          else ...[
            // 3 Mood Category Pills (thematic active fill, tiny color dot for meaning only)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.18),
                ),
              ),
              child: Row(
                children: [
                  _buildCategorySegment(
                    EmotionCategory.positive,
                    'Uplifting',
                    theme,
                    primary,
                  ),
                  _buildCategorySegment(
                    EmotionCategory.negative,
                    'Challenging',
                    theme,
                    primary,
                  ),
                  _buildCategorySegment(
                    EmotionCategory.neutral,
                    'Neutral',
                    theme,
                    primary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _buildEmotionCardGrid(
              theme: theme,
              isDark: isDark,
              primary: primary,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategorySegment(
    EmotionCategory category,
    String label,
    ThemeData theme,
    Color primary,
  ) {
    final isSelected = _selectedCategory == category;
    final dotColor = category.color;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedCategory = category);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: isSelected
                ? primary.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? primary.withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isSelected
                      ? dotColor
                      : dotColor.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isSelected
                        ? primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmotionCardGrid({
    required ThemeData theme,
    required bool isDark,
    required Color primary,
  }) {
    final emotions = EmotionStatus.values
        .where((e) => e.category == _selectedCategory)
        .toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final cardWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: emotions.map((status) {
            final isSelected = _selectedEmotion == status;
            // Subtle semantic emotion hue ONLY on the icon badge; card stays thematic
            final iconHue = status.category.color;

            return SizedBox(
              width: cardWidth,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedEmotion = status);
                    _scheduleAdvanceToComposer();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primary.withValues(alpha: isDark ? 0.14 : 0.10)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isSelected
                            ? primary
                            : theme.dividerColor.withValues(alpha: 0.18),
                        width: isSelected ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: iconHue.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _emotionIcon(status),
                                size: 20,
                                color: iconHue,
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: primary,
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          status.displayName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _emotionCue(status),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildProfessionalCardGrid({
    required ThemeData theme,
    required bool isDark,
    required UserRole role,
    required bool isOrg,
    required Color primary,
  }) {
    final tags = _orderedTagsForRole(role);

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final cardWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: tags.map((tag) {
            final isSelected = _selectedTag == tag;

            return SizedBox(
              width: cardWidth,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selectedTag = tag;
                      if (!supportsClinicalTemplate(tag)) {
                        if (_useClinicalTemplate) {
                          _syncTemplateToContent();
                          _useClinicalTemplate = false;
                        }
                      } else {
                        // Default to guided template on new Case Study / Protocol / Research
                        // unless the doctor explicitly switched to free-write.
                        final shouldUseTemplate =
                            !_userOptedFreeWrite &&
                            (!_isEditing || _useClinicalTemplate);
                        if (shouldUseTemplate) {
                          _loadContentIntoTemplate(tag);
                          _useClinicalTemplate = true;
                          _syncTemplateToContent();
                        }
                      }
                    });
                    _scheduleAdvanceToComposer();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primary.withValues(alpha: isDark ? 0.14 : 0.10)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isSelected
                            ? primary
                            : theme.dividerColor.withValues(alpha: 0.18),
                        width: isSelected ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: primary.withValues(
                                  alpha: isSelected ? 0.22 : 0.12,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _tagIcon(tag, isOrg: isOrg),
                                size: 20,
                                color: primary,
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: primary,
                              )
                            else if (supportsClinicalTemplate(tag))
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: primary.withValues(
                                    alpha: isDark ? 0.14 : 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Template',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 9.5,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          tag.displayName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _tagCue(tag, isOrg: isOrg),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildStepTwoComposer({
    required Key key,
    required ThemeData theme,
    required bool isDark,
    required Color primary,
    required bool isOrg,
    required bool isProMode,
    required bool isFloating,
    required bool canPickJourney,
    required List<JourneyModel> activeJourneys,
    required MilestoneVisibility displayedVisibility,
    required bool watersTreeNow,
  }) {
    final IconData selectedIcon = isProMode
        ? (_selectedTag != null
              ? _tagIcon(_selectedTag!, isOrg: isOrg)
              : Icons.local_offer_rounded)
        : (_selectedEmotion != null
              ? _emotionIcon(_selectedEmotion!)
              : Icons.favorite_rounded);

    // Subtle emotion hue ONLY on the small icon; pill container stays thematic
    final Color selectedIconColor = isProMode
        ? primary
        : (_selectedEmotion?.category.color ?? primary);

    final String selectedLabel = isProMode
        ? (_selectedTag?.displayName ?? 'Select Update Type')
        : (_selectedEmotion?.displayName ?? 'Select Mood');

    final String contextualPrompt = isProMode
        ? (_selectedTag != null
              ? _tagPrompt(_selectedTag!, isOrg: isOrg)
              : 'Write your update...')
        : (_selectedEmotion != null
              ? _emotionPrompt(_selectedEmotion!)
              : 'Write what’s on your mind...');

    final bool showTemplateOption =
        isProMode && supportsClinicalTemplate(_selectedTag);
    final List<ClinicalTemplateField>? activeTemplateFields =
        (showTemplateOption && _useClinicalTemplate)
        ? kClinicalTemplates[_selectedTag!]
        : null;

    return SingleChildScrollView(
      key: key,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Selected Mood / Tag context pill (tappable to change) + Template / Tree chip
          Row(
            children: [
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _goToStep(0);
                },
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(selectedIcon, size: 17, color: selectedIconColor),
                      const SizedBox(width: 8),
                      Text(
                        selectedLabel,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 16,
                        color: primary,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (showTemplateOption)
                InkWell(
                  onTap: () => _toggleClinicalTemplate(_selectedTag!),
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _useClinicalTemplate
                          ? primary.withValues(alpha: 0.14)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _useClinicalTemplate
                            ? primary.withValues(alpha: 0.5)
                            : theme.dividerColor.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _useClinicalTemplate
                              ? Icons.view_agenda_rounded
                              : Icons.view_agenda_outlined,
                          size: 14,
                          color: _useClinicalTemplate
                              ? primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _useClinicalTemplate ? 'Free write' : 'Use template',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _useClinicalTemplate
                                ? theme.colorScheme.onSurfaceVariant
                                : primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (watersTreeNow && !isOrg)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: theme.dividerColor.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.water_drop_rounded,
                        size: 13,
                        color: primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Waters tree',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Thematic Journal / Update surface with optional Guided Clinical Sections + Voice Note
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.22),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (activeTemplateFields != null) ...[
                  Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Guided ${_selectedTag!.displayName} Template',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Divider(
                    height: 1,
                    color: theme.dividerColor.withValues(alpha: 0.14),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(activeTemplateFields.length, (i) {
                    final field = activeTemplateFields[i];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (i > 0) ...[
                          const SizedBox(height: 12),
                          Divider(
                            height: 1,
                            color: theme.dividerColor.withValues(alpha: 0.14),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          field.keyLabel.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: primary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            fontSize: 10.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _templateControllers[i],
                          focusNode: i == 0 ? _noteFocusNode : null,
                          onChanged: (_) => setState(_syncTemplateToContent),
                          maxLines: 6,
                          minLines: 2,
                          textCapitalization: TextCapitalization.sentences,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            height: 1.5,
                            fontSize: 15.5,
                          ),
                          decoration: InputDecoration(
                            hintText: field.hint,
                            hintMaxLines: 2,
                            hintStyle: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.55),
                              height: 1.45,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    );
                  }),
                ] else
                  TextField(
                    controller: _contentController,
                    focusNode: _noteFocusNode,
                    onChanged: (_) => setState(() {}),
                    maxLines: 9,
                    minLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      height: 1.55,
                      fontSize: 16,
                    ),
                    decoration: InputDecoration(
                      hintText: contextualPrompt,
                      hintMaxLines: 3,
                      hintStyle: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.55,
                        ),
                        height: 1.5,
                        fontSize: 15.5,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: theme.dividerColor.withValues(alpha: 0.16),
                ),
                const SizedBox(height: 10),
                // Inline Voice Note Control (always clearly visible right inside note card)
                if (_isRecording)
                  Row(
                    children: [
                      const Icon(Icons.mic_rounded, color: Colors.red, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Recording voice note...',
                          style: TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _stopRecording,
                        icon: const Icon(Icons.stop_rounded, size: 16),
                        label: const Text('Stop'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (_audioPath != null)
                  Row(
                    children: [
                      Expanded(
                        child: AudioPlayerWidget(
                          audioUrl: _audioPath!,
                          isMini: true,
                        ),
                      ),
                      IconButton(
                        onPressed: _deleteRecording,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: theme.colorScheme.error,
                          size: 20,
                        ),
                        tooltip: 'Remove voice note',
                      ),
                    ],
                  )
                else
                  InkWell(
                    onTap: _startRecording,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.mic_none_rounded, size: 18, color: primary),
                          const SizedBox(width: 8),
                          Text(
                            'Add Voice Note',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // --- VISIBLE POST OPTIONS CARD (Zero hidden horizontal scrolling!) ---
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.18),
              ),
            ),
            child: Column(
              children: [
                // 1. Visibility row
                InkWell(
                  onTap: isFloating
                      ? () => _showVisibilitySheet(isProMode: isProMode)
                      : null,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isFloating
                              ? visibilityIcon(displayedVisibility)
                              : Icons.folder_rounded,
                          size: 20,
                          color: primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Visibility',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                isFloating
                                    ? visibilitySubtitle(
                                        displayedVisibility,
                                        isProMode: isProMode,
                                      )
                                    : _selectedJourneyVisibility != null
                                    ? 'Inherits ${visibilityLabel(_selectedJourneyVisibility!)} from journey'
                                    : 'Follows this journey’s visibility',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isFloating) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  visibilityLabel(displayedVisibility),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: primary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 2. Optional Journey attachment row (for new floating check-ins)
                if (canPickJourney && activeJourneys.isNotEmpty) ...[
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: theme.dividerColor.withValues(alpha: 0.14),
                  ),
                  InkWell(
                    onTap: () => _showJourneyPickerSheet(activeJourneys),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _selectedJourneyId != null
                                ? Icons.folder_rounded
                                : Icons.create_new_folder_outlined,
                            size: 20,
                            color: primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Journey',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _selectedJourneyTitle ??
                                      'Standalone (not in a folder)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: theme.dividerColor.withValues(alpha: 0.14),
                ),

                // 3. Allow Comments row (clearly visible with switch!)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                  child: Row(
                    children: [
                      Icon(
                        _areCommentsEnabled
                            ? Icons.chat_bubble_rounded
                            : Icons.chat_bubble_outline_rounded,
                        size: 20,
                        color: primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Allow Comments',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              isProMode
                                  ? 'Let readers ask questions or reply'
                                  : 'Let others leave support on this check-in',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: _areCommentsEnabled,
                        onChanged: (val) {
                          HapticFeedback.selectionClick();
                          setState(() => _areCommentsEnabled = val);
                        },
                        activeTrackColor: primary.withValues(alpha: 0.45),
                        activeThumbColor: primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleGlassButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleGlassButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.colorScheme.surface,
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: 0.22),
        ),
      ),
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, size: 21),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _ModeToggleTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _ModeToggleTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.45)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? accent : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JourneyOptionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _JourneyOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.12)
                : theme.scaffoldBackgroundColor.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.55)
                  : theme.dividerColor.withValues(alpha: 0.18),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withValues(alpha: 0.18)
                      : theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: selected ? accent : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_rounded, color: accent, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
