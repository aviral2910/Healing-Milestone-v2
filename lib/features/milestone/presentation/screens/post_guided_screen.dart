import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/services/ai_access_service.dart';
import 'package:healing_milestones/core/theme/theme_provider.dart';
import 'package:healing_milestones/features/posts/data/ai_story_service.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../providers/post_creation_state.dart';

class PostGuidedScreen extends StatefulHookConsumerWidget {
  final Map<String, dynamic>? prefillData;
  const PostGuidedScreen({Key? key, this.prefillData}) : super(key: key);

  @override
  ConsumerState<PostGuidedScreen> createState() => _PostGuidedScreenState();
}

class _PostGuidedScreenState extends ConsumerState<PostGuidedScreen> {
  static const _localCacheKey = 'hm_ai_story_assistant_draft_v1';

  // Mode: 0 = Guided Questions, 1 = Refine My Story
  int _activeTab = 0;

  // Guided mode controllers
  final TextEditingController _contextController = TextEditingController();
  final TextEditingController _struggleController = TextEditingController();
  final TextEditingController _turningPointController = TextEditingController();
  final TextEditingController _hopeController = TextEditingController();

  // Refine mode controllers
  final TextEditingController _refineTitleController = TextEditingController();
  final TextEditingController _refineDraftController = TextEditingController();
  String _refineStyle = 'grammar'; // grammar | heartfelt | concise

  final ScrollController _scrollController = ScrollController();
  bool _isGenerating = false;
  bool _loadingQuota = true;
  AiStoryQuota? _quota;
  Timer? _autoSaveTimer;

  static const _refineStyles = <(String, String, String, IconData)>[
    (
      'grammar',
      'Fix Grammar',
      'Light polish — keeps your exact voice & plain words.',
      Icons.spellcheck_rounded,
    ),
    (
      'heartfelt',
      'Heartfelt Polish',
      'Shapes rough notes into a warm, flowing personal story.',
      Icons.favorite_outline_rounded,
    ),
    (
      'concise',
      'Make Concise',
      'Tightens long drafts while keeping every key detail.',
      Icons.short_text_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.prefillData != null) {
      final data = widget.prefillData!;
      _contextController.text = data['mainStory'] as String? ?? '';
      _struggleController.text = data['theStruggle'] as String? ?? '';
      _turningPointController.text = data['theTurningPoint'] as String? ?? '';
      _hopeController.text = data['theLesson'] as String? ?? '';
    } else {
      _restoreLocalNotes();
    }

    for (final ctrl in [
      _contextController,
      _struggleController,
      _turningPointController,
      _hopeController,
      _refineTitleController,
      _refineDraftController,
    ]) {
      ctrl.addListener(_scheduleLocalAutoSave);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _loadQuota());
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _contextController.dispose();
    _struggleController.dispose();
    _turningPointController.dispose();
    _hopeController.dispose();
    _refineTitleController.dispose();
    _refineDraftController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _restoreLocalNotes() {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final raw = prefs.getString(_localCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      _activeTab = (decoded['tab'] as num?)?.toInt() == 1 ? 1 : 0;
      _contextController.text = (decoded['context'] ?? '').toString();
      _struggleController.text = (decoded['struggle'] ?? '').toString();
      _turningPointController.text = (decoded['turning'] ?? '').toString();
      _hopeController.text = (decoded['hope'] ?? '').toString();
      _refineTitleController.text = (decoded['refineTitle'] ?? '').toString();
      _refineDraftController.text = (decoded['refineDraft'] ?? '').toString();
      final style = (decoded['refineStyle'] ?? 'grammar').toString();
      if (['grammar', 'heartfelt', 'concise'].contains(style)) {
        _refineStyle = style;
      }
    } catch (_) {}
  }

  void _scheduleLocalAutoSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 400), _saveLocalNotes);
    if (mounted) setState(() {});
  }

  Future<void> _saveLocalNotes() async {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(
        _localCacheKey,
        jsonEncode({
          'tab': _activeTab,
          'context': _contextController.text,
          'struggle': _struggleController.text,
          'turning': _turningPointController.text,
          'hope': _hopeController.text,
          'refineTitle': _refineTitleController.text,
          'refineDraft': _refineDraftController.text,
          'refineStyle': _refineStyle,
        }),
      );
    } catch (_) {}
  }

  Future<void> _clearLocalNotes({bool clearFields = false}) async {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.remove(_localCacheKey);
    } catch (_) {}
    if (clearFields && mounted) {
      _contextController.clear();
      _struggleController.clear();
      _turningPointController.clear();
      _hopeController.clear();
      _refineTitleController.clear();
      _refineDraftController.clear();
      setState(() {});
    }
  }

  bool get _hasAnyInput {
    return _contextController.text.trim().isNotEmpty ||
        _struggleController.text.trim().isNotEmpty ||
        _turningPointController.text.trim().isNotEmpty ||
        _hopeController.text.trim().isNotEmpty ||
        _refineTitleController.text.trim().isNotEmpty ||
        _refineDraftController.text.trim().isNotEmpty;
  }

  String _collectCombinedText() {
    if (_activeTab == 1) {
      return _refineDraftController.text.trim();
    }
    final parts = <String>[
      _contextController.text.trim(),
      _struggleController.text.trim(),
      _turningPointController.text.trim(),
      _hopeController.text.trim(),
    ].where((p) => p.isNotEmpty).toList();
    return parts.join('\n\n');
  }

  String _collectCurrentTitle() {
    if (_activeTab == 1) return _refineTitleController.text.trim();
    return '';
  }

  Future<void> _loadQuota() async {
    final quota = await ref.read(aiStoryServiceProvider).fetchQuota();
    if (!mounted) return;
    setState(() {
      _quota = quota;
      _loadingQuota = false;
    });
  }

  Future<void> _saveForTomorrowToDrafts() async {
    await _saveLocalNotes();
    final combined = _collectCombinedText();
    if (combined.isNotEmpty) {
      final notifier = ref.read(postCreationControllerProvider.notifier);
      final title = _collectCurrentTitle();
      if (title.isNotEmpty) notifier.updateTitle(title);
      notifier.updateContent(combined);
      await notifier.saveDraftManually();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Saved to Drafts & kept here for tomorrow after midnight IST!',
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  void _continueInManualEditor() {
    final combined = _collectCombinedText();
    final title = _collectCurrentTitle();
    final notifier = ref.read(postCreationControllerProvider.notifier);
    if (title.isNotEmpty) notifier.updateTitle(title);
    if (combined.isNotEmpty) notifier.updateContent(combined);
    context.pushReplacement(AppRoutes.createPostManual);
  }

  Future<void> _runAiGeneration() async {
    if (_activeTab == 0) {
      if (_contextController.text.trim().isEmpty ||
          _struggleController.text.trim().isEmpty ||
          _turningPointController.text.trim().isEmpty ||
          _hopeController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Please answer all 4 questions to craft your story.',
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
        return;
      }
    } else {
      if (_refineDraftController.text.trim().length < 15) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Please write at least a sentence or two before refining.',
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
        return;
      }
    }

    final storyMode = AiAccessService.storyMode;
    if (storyMode == AiFeatureMode.disabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AiAccessService.pausedMessage)),
      );
      return;
    }
    if (storyMode == AiFeatureMode.paid) {
      await AiAccessService.showUpgradePrompt(
        context,
        featureName: 'AI Story Assistant',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isGenerating = true);

    try {
      final aiService = ref.read(aiStoryServiceProvider);
      final AiStoryResult result;
      if (_activeTab == 0) {
        result = await aiService.generateGuidedStory(
          contextInfo: _contextController.text.trim(),
          struggle: _struggleController.text.trim(),
          turningPoint: _turningPointController.text.trim(),
          hope: _hopeController.text.trim(),
        );
      } else {
        result = await aiService.refineStoryDraft(
          rawDraft: _refineDraftController.text.trim(),
          rawTitle: _refineTitleController.text.trim(),
          refineStyle: _refineStyle,
        );
      }

      if (result.quota != null && mounted) {
        setState(() => _quota = result.quota);
      }

      ref
          .read(postCreationControllerProvider.notifier)
          .updateTitle(result.title);
      ref
          .read(postCreationControllerProvider.notifier)
          .updateContent(result.content);

      await _clearLocalNotes(clearFields: false);

      if (mounted) {
        context.pushReplacement(AppRoutes.createPostManual);
      }
    } catch (e) {
      await _loadQuota();
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final quotaExhausted = _quota != null && _quota!.remaining <= 0;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: theme.colorScheme.onSurface),
          onPressed: () {
            _saveLocalNotes();
            context.pop();
          },
        ),
        title: Text(
          'AI Story Assistant',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          if (_hasAnyInput && !_isGenerating)
            TextButton(
              onPressed: () => _clearLocalNotes(clearFields: true),
              child: Text(
                'Clear',
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: _isGenerating
              ? _buildGeneratingState(theme)
              : ListView(
                  key: const ValueKey('ai_assistant_form'),
                  controller: _scrollController,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                  children: [
                    // 2-Tab Mode Switcher
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Row(
                        children: [
                          _buildModeTab(
                            theme: theme,
                            index: 0,
                            icon: Icons.quiz_outlined,
                            label: 'Guided Questions',
                          ),
                          _buildModeTab(
                            theme: theme,
                            index: 1,
                            icon: Icons.auto_fix_high_rounded,
                            label: 'Refine My Story',
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Subtle Daily Quota Pill
                    _buildQuotaPill(theme, primary),

                    const SizedBox(height: 20),

                    if (_activeTab == 0)
                      ..._buildGuidedFields(theme)
                    else
                      ..._buildRefineFields(theme),

                    const SizedBox(height: 28),

                    // Primary CTA
                    _buildActionArea(theme, quotaExhausted),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildModeTab({
    required ThemeData theme,
    required int index,
    required IconData icon,
    required String label,
  }) {
    final selected = _activeTab == index;
    final primary = theme.colorScheme.primary;
    final onPrimary = primary.computeLuminance() > 0.25
        ? Colors.black
        : Colors.white;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _activeTab = index);
          _saveLocalNotes();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? primary : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? onPrimary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuotaPill(ThemeData theme, Color primary) {
    if (_loadingQuota) {
      return const SizedBox(height: 24);
    }
    final q = _quota;
    if (q == null) return const SizedBox.shrink();

    final isZero = q.remaining <= 0;
    final isLow = q.remaining == 1 && q.dailyLimit > 1;
    final pillColor = isZero
        ? theme.colorScheme.error
        : isLow
            ? const Color(0xFFF59E0B)
            : primary;

    final label = q.dailyLimit <= 0
        ? 'AI Story Assistant is temporarily paused'
        : isZero
            ? '0 of ${q.dailyLimit} AI uses left today · Resets at midnight IST'
            : '${q.remaining} of ${q.dailyLimit} AI uses left today';

    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: pillColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: pillColor.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isZero
                      ? Icons.schedule_rounded
                      : Icons.auto_awesome_rounded,
                  size: 15,
                  color: pillColor,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: pillColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildGuidedFields(ThemeData theme) {
    return [
      Text(
        'Answer 4 simple prompts and we will weave your exact words into a moving story — without inventing details.',
        style: GoogleFonts.lora(
          fontSize: 13.5,
          height: 1.5,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 18),
      _buildCardInput(
        theme: theme,
        controller: _contextController,
        badge: 'MAIN STORY',
        title: 'Background & Context',
        hint:
            'What were you going through? Share the main situation in your own words...',
        icon: Icons.format_quote_rounded,
        minLines: 4,
        maxLines: 8,
        highlighted: true,
      ),
      const SizedBox(height: 14),
      _buildCardInput(
        theme: theme,
        controller: _struggleController,
        badge: '01 · THE STRUGGLE',
        title: 'What was the hardest part?',
        hint: 'e.g. I felt completely overwhelmed and alone...',
        icon: Icons.terrain_rounded,
        minLines: 3,
        maxLines: 6,
      ),
      const SizedBox(height: 14),
      _buildCardInput(
        theme: theme,
        controller: _turningPointController,
        badge: '02 · TURNING POINT',
        title: 'What helped you get through it?',
        hint: 'e.g. A friend checked in, therapy helped, or I decided to...',
        icon: Icons.lightbulb_outline_rounded,
        minLines: 3,
        maxLines: 6,
      ),
      const SizedBox(height: 14),
      _buildCardInput(
        theme: theme,
        controller: _hopeController,
        badge: '03 · THE LESSON',
        title: 'What would you tell yourself looking back?',
        hint: 'e.g. Take it one day at a time, healing isn\'t linear...',
        icon: Icons.volunteer_activism_outlined,
        minLines: 3,
        maxLines: 6,
      ),
    ];
  }

  List<Widget> _buildRefineFields(ThemeData theme) {
    final primary = theme.colorScheme.primary;
    final onPrimary = primary.computeLuminance() > 0.25
        ? Colors.black
        : Colors.white;

    return [
      Text(
        'Write or paste your story in plain everyday language. Choose how lightly or deeply you want AI to polish it — your facts and voice stay yours.',
        style: GoogleFonts.lora(
          fontSize: 13.5,
          height: 1.5,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 16),

      // Style selector chips
      Text(
        'REFINE STYLE',
        style: GoogleFonts.outfit(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _refineStyles.map((item) {
          final id = item.$1;
          final label = item.$2;
          final icon = item.$4;
          final selected = _refineStyle == id;
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              setState(() => _refineStyle = id);
              _saveLocalNotes();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? primary
                    : theme.colorScheme.onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? primary : theme.dividerColor,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color: selected
                        ? onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: GoogleFonts.outfit(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? onPrimary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
      const SizedBox(height: 6),
      Text(
        _refineStyles.firstWhere((s) => s.$1 == _refineStyle).$3,
        style: GoogleFonts.lora(
          fontSize: 12,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),

      const SizedBox(height: 16),
      _buildCardInput(
        theme: theme,
        controller: _refineTitleController,
        badge: 'TITLE (OPTIONAL)',
        title: 'Leave blank to let AI suggest a title',
        hint: 'e.g. How I Finally Learned to Slow Down',
        icon: Icons.title_rounded,
        minLines: 1,
        maxLines: 2,
      ),
      const SizedBox(height: 14),
      _buildCardInput(
        theme: theme,
        controller: _refineDraftController,
        badge: 'YOUR STORY DRAFT',
        title: 'Write in plain language — as long as you want',
        hint:
            'Write freely here without worrying about grammar or structure...',
        icon: Icons.edit_note_rounded,
        minLines: 7,
        maxLines: 16,
        highlighted: true,
      ),
    ];
  }

  Widget _buildCardInput({
    required ThemeData theme,
    required TextEditingController controller,
    required String badge,
    required String title,
    required String hint,
    required IconData icon,
    required int minLines,
    required int maxLines,
    bool highlighted = false,
  }) {
    final primary = theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: highlighted
              ? primary.withValues(alpha: 0.35)
              : theme.dividerColor,
          width: highlighted ? 1.2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: primary),
              const SizedBox(width: 7),
              Text(
                badge,
                style: GoogleFonts.outfit(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            minLines: minLines,
            maxLines: maxLines,
            textCapitalization: TextCapitalization.sentences,
            style: GoogleFonts.lora(fontSize: 14.5, height: 1.55),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: GoogleFonts.lora(
                fontSize: 13.5,
                color: theme.colorScheme.onSurfaceVariant
                    .withValues(alpha: 0.55),
              ),
              filled: true,
              fillColor: theme.colorScheme.onSurface.withValues(alpha: 0.04),
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: primary, width: 1.3),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionArea(ThemeData theme, bool quotaExhausted) {
    final primary = theme.colorScheme.primary;
    final buttonFg = primary.computeLuminance() > 0.25
        ? Colors.black
        : Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 54,
          child: ElevatedButton.icon(
            onPressed: quotaExhausted ? null : _runAiGeneration,
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: buttonFg,
              disabledBackgroundColor:
                  theme.colorScheme.onSurface.withValues(alpha: 0.12),
              disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            icon: Icon(
              quotaExhausted
                  ? Icons.schedule_rounded
                  : _activeTab == 0
                      ? Icons.auto_awesome_rounded
                      : Icons.auto_fix_high_rounded,
              size: 19,
            ),
            label: Text(
              quotaExhausted
                  ? 'Daily AI Limit Reached'
                  : _activeTab == 0
                      ? 'Craft My Story'
                      : 'Refine My Story',
              style: GoogleFonts.outfit(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),

        if (quotaExhausted) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: primary.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Keep your writing safe',
                  style: GoogleFonts.outfit(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your daily AI limit resets at midnight IST. Everything you typed is auto-saved right here so you can try again tomorrow — or keep writing manually now.',
                  style: GoogleFonts.lora(
                    fontSize: 12.5,
                    height: 1.45,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saveForTomorrowToDrafts,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                        label: Text(
                          'Save Draft',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _continueInManualEditor,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        icon: const Icon(Icons.edit_note_rounded, size: 17),
                        label: Text(
                          'Write on Own',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildGeneratingState(ThemeData theme) {
    return Center(
      key: const ValueKey('generating'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                const SizedBox(
                  width: 96,
                  height: 96,
                  child: AppLoader.small(),
                ),
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 36,
                  color: theme.colorScheme.primary,
                ),
              ],
            ),
            const SizedBox(height: 28),
            Text(
              _activeTab == 0
                  ? 'Weaving your journey...'
                  : 'Refining your story...',
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _activeTab == 0
                  ? 'Turning your notes into a warm, authentic story.'
                  : 'Polishing your words while keeping your voice intact.',
              textAlign: TextAlign.center,
              style: GoogleFonts.lora(
                fontSize: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
