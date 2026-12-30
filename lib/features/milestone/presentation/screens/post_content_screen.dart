import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/models/draft_model.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/services/ai_access_service.dart';
import '../providers/drafts_provider.dart';
import '../providers/post_creation_state.dart';

class PostContentScreen extends StatefulHookConsumerWidget {
  const PostContentScreen({super.key});

  @override
  ConsumerState<PostContentScreen> createState() => _PostContentScreenState();
}

class _PostContentScreenState extends ConsumerState<PostContentScreen> {
  String _formatRelativeTime(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }

  void _openDraft(DraftModel draft) {
    HapticFeedback.selectionClick();
    ref.read(postCreationControllerProvider.notifier).initializeWithDraft(draft);
    context.push(AppRoutes.createPostManual);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final drafts = ref.watch(draftsProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: theme.colorScheme.onSurface),
          onPressed: () {
            ref.read(postCreationControllerProvider.notifier).reset();
            context.pop();
          },
        ),
        title: Text(
          'New Post',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (drafts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      context.push(AppRoutes.drafts);
                    },
                    borderRadius: BorderRadius.circular(100),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.drafts_outlined,
                            size: 14,
                            color: primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Drafts (${drafts.length})',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _buildEntrySelection(theme, isDark, drafts),
      ),
    );
  }

  Widget _buildEntrySelection(
    ThemeData theme,
    bool isDark,
    List<DraftModel> drafts,
  ) {
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 34,
                  color: primary,
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'How would you like to start?',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Choose a path to begin sharing your milestone.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 30),
            if (AiAccessService.storyMode != AiFeatureMode.disabled) ...[
              _buildChoiceCard(
                theme: theme,
                isDark: isDark,
                icon: Icons.auto_awesome_rounded,
                title: AiAccessService.storyMode == AiFeatureMode.paid
                    ? 'AI Story Assistant • PRO'
                    : 'AI Story Assistant',
                subtitle:
                    'Answer simple questions or refine your own rough draft with AI.',
                isHighlighted: true,
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (AiAccessService.storyMode == AiFeatureMode.paid) {
                    AiAccessService.showUpgradePrompt(
                      context,
                      featureName: 'AI Story Assistant',
                    );
                    return;
                  }
                  ref.read(postCreationControllerProvider.notifier).reset();
                  context.push(AppRoutes.createPostGuided);
                },
              ),
              const SizedBox(height: 14),
            ],
            _buildChoiceCard(
              theme: theme,
              isDark: isDark,
              icon: Icons.edit_note_rounded,
              title: 'Write on Your Own',
              subtitle:
                  'Write freely in your own plain language — no questions, no AI.',
              onTap: () {
                HapticFeedback.selectionClick();
                ref.read(postCreationControllerProvider.notifier).reset();
                context.push(AppRoutes.createPostManual);
              },
            ),

            // Continue Saved Drafts section (surfaced right inside New Post)
            if (drafts.isNotEmpty) ...[
              const SizedBox(height: 28),
              Row(
                children: [
                  Text(
                    'CONTINUE A DRAFT',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const Spacer(),
                  if (drafts.length > 2)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        context.push(AppRoutes.drafts);
                      },
                      child: Text(
                        'View all (${drafts.length}) ›',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ...drafts.take(2).map(
                (draft) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _openDraft(draft),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: hairline),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: primary.withValues(
                                  alpha: isDark ? 0.13 : 0.09,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.description_outlined,
                                size: 18,
                                color: primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    draft.title.isNotEmpty
                                        ? draft.title
                                        : 'Untitled Draft',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    draft.content.isNotEmpty
                                        ? draft.content
                                        : 'Saved ${_formatRelativeTime(draft.lastSaved)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _formatRelativeTime(draft.lastSaved),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChoiceCard({
    required ThemeData theme,
    required bool isDark,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isHighlighted = false,
  }) {
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.10 : 0.08,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            border: Border.all(
              color: isHighlighted
                  ? primary.withValues(alpha: isDark ? 0.36 : 0.30)
                  : hairline,
            ),
            borderRadius: BorderRadius.circular(22),
            color: isHighlighted
                ? Color.alphaBlend(
                    primary.withValues(alpha: isDark ? 0.09 : 0.06),
                    theme.colorScheme.surface,
                  )
                : theme.colorScheme.surface,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: isHighlighted
                      ? primary.withValues(alpha: isDark ? 0.18 : 0.14)
                      : theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: isHighlighted
                      ? primary
                      : theme.colorScheme.onSurfaceVariant,
                  size: 23,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isHighlighted
                            ? primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: isHighlighted
                      ? primary
                      : theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.6,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
