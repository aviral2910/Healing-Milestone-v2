import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:healing_milestones/core/router/app_routes.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/features/milestone/presentation/providers/drafts_provider.dart';
import '../../../../features/milestone/presentation/providers/post_creation_state.dart';

class DraftsScreen extends ConsumerStatefulWidget {
  const DraftsScreen({super.key});

  @override
  ConsumerState<DraftsScreen> createState() => _DraftsScreenState();
}

class _DraftsScreenState extends ConsumerState<DraftsScreen> {
  final Set<String> _selectedIds = {};

  bool get _isSelectionMode => _selectedIds.isNotEmpty;

  void _toggleSelection(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedIds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final coral = isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B);
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );
    final drafts = ref.watch(draftsProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: _isSelectionMode
            ? Text(
                '${_selectedIds.length} Selected',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              )
            : Text(
                'My Drafts',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
        centerTitle: false,
        leading: _isSelectionMode
            ? IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: _clearSelection,
              )
            : IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
        actions: [
          if (_isSelectionMode) ...[
            IconButton(
              icon: const Icon(Icons.select_all_rounded),
              tooltip: 'Select All',
              onPressed: () {
                setState(() {
                  if (_selectedIds.length == drafts.length) {
                    _selectedIds.clear();
                  } else {
                    _selectedIds.addAll(drafts.map((d) => d.id));
                  }
                });
              },
            ),
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: coral),
              tooltip: 'Delete Selected',
              onPressed: () async {
                final confirm = await _confirmDelete(context, multiple: true);
                if (confirm == true) {
                  final idsToDelete = Set<String>.from(_selectedIds);
                  await ref
                      .read(draftsProvider.notifier)
                      .deleteDrafts(idsToDelete);
                  _clearSelection();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Drafts deleted'),
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    );
                  }
                }
              },
            ),
          ],
        ],
      ),
      body: drafts.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.drafts_outlined,
                        size: 28,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No drafts yet',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Save an unfinished story anytime and pick up right where you left off.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(100),
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: AppTheme.primaryGradient(context),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(postCreationControllerProvider.notifier)
                                .reset();
                            context.push(AppRoutes.createPostManual);
                          },
                          borderRadius: BorderRadius.circular(100),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                            child: Text(
                              'Write a Story',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              itemCount: drafts.length,
              itemBuilder: (context, index) {
                final draft = drafts[index];
                final isSelected = _selectedIds.contains(draft.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Dismissible(
                    key: Key(draft.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      decoration: BoxDecoration(
                        color: coral.withValues(alpha: isDark ? 0.20 : 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: coral.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(Icons.delete_outline_rounded, color: coral),
                    ),
                    confirmDismiss: (direction) async {
                      return await _confirmDelete(context);
                    },
                    onDismissed: (_) {
                      ref.read(draftsProvider.notifier).deleteDraft(draft.id);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Draft deleted'),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      );
                    },
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onLongPress: () => _toggleSelection(draft.id),
                        onTap: () {
                          if (_isSelectionMode) {
                            _toggleSelection(draft.id);
                          } else {
                            HapticFeedback.selectionClick();
                            ref
                                .read(postCreationControllerProvider.notifier)
                                .initializeWithDraft(draft);
                            context.push(AppRoutes.createPostManual);
                          }
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelected
                                  ? primary.withValues(alpha: 0.65)
                                  : hairline,
                              width: isSelected ? 1.6 : 1,
                            ),
                          ),
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      draft.title.isNotEmpty
                                          ? draft.title
                                          : 'Untitled Draft',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15.5,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      draft.content.isNotEmpty
                                          ? draft.content
                                          : 'No content yet...',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: 13.5,
                                            height: 1.4,
                                          ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.schedule_rounded,
                                          size: 13,
                                          color: primary,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _formatDate(draft.lastSaved),
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: primary,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        if (draft.tags.isNotEmpty) ...[
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              draft.tags
                                                  .take(2)
                                                  .map((t) => '#$t')
                                                  .join(' '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                    fontSize: 11,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              if (_isSelectionMode)
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.circle_outlined,
                                  color: isSelected
                                      ? primary
                                      : theme.colorScheme.onSurfaceVariant
                                            .withValues(alpha: 0.4),
                                )
                              else
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);
    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        if (difference.inMinutes == 0) {
          return 'Just now';
        }
        return '${difference.inMinutes}m ago';
      }
      return '${difference.inHours}h ago';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    }
    return '${date.day}/${date.month}/${date.year}';
  }

  Future<bool?> _confirmDelete(BuildContext context, {bool multiple = false}) {
    final theme = Theme.of(context);
    final coral = theme.brightness == Brightness.dark
        ? const Color(0xFFE56B6F)
        : const Color(0xFFD1434B);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(multiple ? 'Delete Drafts?' : 'Delete Draft?'),
        content: Text(
          multiple
              ? 'Are you sure you want to delete these ${_selectedIds.length} drafts? This action cannot be undone.'
              : 'Are you sure you want to delete this draft? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Delete', style: TextStyle(color: coral)),
          ),
        ],
      ),
    );
  }
}
