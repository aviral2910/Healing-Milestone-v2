import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/uat_dummy_data.dart';
import '../../../../main.dart';
import '../providers/drafts_provider.dart';
import '../providers/post_creation_state.dart';

class PostManualScreen extends StatefulHookConsumerWidget {
  const PostManualScreen({super.key});

  @override
  ConsumerState<PostManualScreen> createState() => _PostManualScreenState();
}

class _PostManualScreenState extends ConsumerState<PostManualScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  bool _isSavingDraft = false;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    final state = ref.read(postCreationControllerProvider);
    _titleController.text = state.title;
    _contentController.text = state.content;

    _titleController.addListener(_saveToState);
    _contentController.addListener(_saveToState);
  }

  @override
  void dispose() {
    _titleController.removeListener(_saveToState);
    _contentController.removeListener(_saveToState);
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _saveToState() {
    final notifier = ref.read(postCreationControllerProvider.notifier);
    notifier.updateTitle(_titleController.text);
    notifier.updateContent(_contentController.text);
  }

  Future<void> _saveDraftNow({bool exitAfter = false}) async {
    if (_isSavingDraft) return;
    _saveToState();
    final notifier = ref.read(postCreationControllerProvider.notifier);
    if (!notifier.hasDraftableContent) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Write a title or story first to save a draft.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isSavingDraft = true);
    final saved = await notifier.saveDraftManually();
    if (!mounted) return;
    setState(() => _isSavingDraft = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Saved to Drafts'
              : 'Could not save draft right now. Please try again.',
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );

    if (saved && exitAfter) {
      notifier.reset();
      _popNow();
    }
  }

  void _popNow() {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.canPop()) {
        context.pop();
      }
    });
  }

  Future<void> _handleBack() async {
    _saveToState();
    final state = ref.read(postCreationControllerProvider);
    final notifier = ref.read(postCreationControllerProvider.notifier);
    final savedDrafts = ref.read(draftsProvider);

    if (state.isEditing || !notifier.hasUnsavedDraftChanges(savedDrafts)) {
      _popNow();
      return;
    }

    FocusScope.of(context).unfocus();
    final action = await _showLeaveDraftSheet(
      isExistingDraft: state.draftId != null,
    );

    if (!mounted || action == null || action == 'keep') return;

    if (action == 'save') {
      await _saveDraftNow(exitAfter: true);
    } else if (action == 'discard') {
      HapticFeedback.selectionClick();
      notifier.reset();
      _popNow();
    }
  }

  Future<String?> _showLeaveDraftSheet({required bool isExistingDraft}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.11 : 0.08,
    );

    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: hairline)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.drafts_outlined,
                        size: 20,
                        color: primary,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isExistingDraft
                                ? 'Save changes to draft?'
                                : 'Save as draft?',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Resume anytime from New Post or My Drafts.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // Primary: Save Draft (warm-gold gradient pill)
                Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(100),
                  child: Ink(
                    height: 50,
                    decoration: BoxDecoration(
                      gradient: AppTheme.primaryGradient(ctx),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: InkWell(
                      onTap: () => Navigator.of(ctx).pop('save'),
                      borderRadius: BorderRadius.circular(100),
                      child: Center(
                        child: Text(
                          isExistingDraft ? 'Update Draft' : 'Save Draft',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Secondary: Discard (subtle coral pill)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => Navigator.of(ctx).pop('discard'),
                    borderRadius: BorderRadius.circular(100),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: coral.withValues(alpha: isDark ? 0.11 : 0.08),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: coral.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          isExistingDraft ? 'Discard Changes' : 'Discard Post',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: coral,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),

                // Tertiary: Keep Writing
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop('keep'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurfaceVariant,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text(
                    'Keep Writing',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.storyTheme(context);
    final isDark = theme.brightness == Brightness.dark;
    final state = ref.watch(postCreationControllerProvider);
    final isEditing = state.isEditing;
    final isDraft = !isEditing && state.draftId != null;
    final hasAnyText =
        _titleController.text.trim().isNotEmpty ||
        _contentController.text.trim().isNotEmpty;
    final isReadyToProceed = _contentController.text.trim().isNotEmpty;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBack();
      },
      child: Theme(
        data: theme,
        child: Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            centerTitle: true,
            leading: IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 20,
                color: theme.colorScheme.onSurface,
              ),
              onPressed: _handleBack,
            ),
            title: Text(
              isEditing
                  ? 'Edit Post'
                  : isDraft
                  ? 'Edit Draft'
                  : 'New Post',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            actions: [
              // Dummy data button in UAT mode
              if (ref.watch(uatModeProvider))
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: PopupMenuButton<Map<String, dynamic>>(
                    icon: Icon(
                      Icons.auto_fix_high,
                      color: theme.colorScheme.primary.computeLuminance() > 0.25
                          ? Colors.black
                          : Colors.white,
                    ),
                    tooltip: 'Populate Dummy Post',
                    onSelected: (selected) {
                      _titleController.text = selected['title'] as String;
                      _contentController.text = selected['content'] as String;
                      _saveToState();
                      setState(() {});
                    },
                    itemBuilder: (BuildContext context) {
                      return UatDummyData.getAllPosts().map((post) {
                        final content = post['content'] as String;
                        final wordCount = content.isEmpty
                            ? 0
                            : content.split(RegExp(r'\s+')).length;
                        var time = (wordCount / 200).ceil();
                        if (time < 1) time = 1;

                        return PopupMenuItem<Map<String, dynamic>>(
                          value: post,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                post['title'] as String,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Icon(
                                    Icons.timer_outlined,
                                    size: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$time min read',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
              if (!isEditing && hasAnyText)
                IconButton(
                  tooltip: 'Save Draft',
                  onPressed: _isSavingDraft ? null : () => _saveDraftNow(),
                  icon: _isSavingDraft
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.colorScheme.primary,
                          ),
                        )
                      : Icon(
                          Icons.save_outlined,
                          size: 21,
                          color: theme.colorScheme.primary,
                        ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: Center(
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(100),
                    child: Ink(
                      decoration: BoxDecoration(
                        gradient: isReadyToProceed
                            ? AppTheme.primaryGradient(context)
                            : null,
                        color: isReadyToProceed
                            ? null
                            : theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.10 : 0.08,
                              ),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: InkWell(
                        onTap: isReadyToProceed
                            ? () {
                                HapticFeedback.selectionClick();
                                _saveToState();
                                context.push(AppRoutes.createPostSettings);
                              }
                            : null,
                        borderRadius: BorderRadius.circular(100),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                          child: Text(
                            'Next',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: isReadyToProceed
                                  ? theme.colorScheme.onPrimary
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.36,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(child: _buildManualEditor(theme)),
        ),
      ),
    );
  }

  Widget _buildManualEditor(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
      child: Column(
        children: [
          TextField(
            controller: _titleController,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              hintText: 'Give your milestone a title',
              hintStyle: theme.textTheme.headlineMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                fontWeight: FontWeight.bold,
              ),
              border: InputBorder.none,
            ),
            onChanged: (_) {
              setState(() {});
            },
          ),
          const SizedBox(height: 8),
          Container(
            height: 1,
            color: theme.dividerColor.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: TextField(
              controller: _contentController,
              maxLines: null,
              expands: true,
              style: theme.textTheme.bodyLarge?.copyWith(
                height: 1.6,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.9),
                fontSize: 18,
              ),
              decoration: InputDecoration(
                hintText:
                    'Share your journey...\n\nWhat happened? How did you feel? What did you learn?',
                hintStyle: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                  height: 1.6,
                  fontSize: 18,
                ),
                border: InputBorder.none,
              ),
              onChanged: (_) {
                setState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }
}
