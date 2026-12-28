import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/network/api_client.dart';
import '../../features/posts/data/story_providers.dart';
import 'app_avatar.dart';

final moderationServiceProvider = Provider<ModerationService>((ref) {
  return ModerationService(ref.read(apiClientProvider));
});

class ModerationService {
  final ApiClient _apiClient;
  ModerationService(this._apiClient);

  Future<String> reportContent({
    required String targetType,
    required String targetId,
    required String reason,
    String? details,
  }) async {
    final res = await _apiClient.dio.post(
      '/api/moderation/report',
      data: {
        'targetType': targetType,
        'targetId': targetId,
        'reason': reason,
        if (details != null && details.trim().isNotEmpty)
          'details': details.trim(),
      },
    );
    return (res.data?['message'] as String?) ??
        'Report submitted. Thank you for helping keep our community safe.';
  }

  Future<void> blockUser(String targetUid) async {
    await _apiClient.dio.post('/api/moderation/block/$targetUid');
  }

  Future<void> unblockUser(String targetUid) async {
    await _apiClient.dio.delete('/api/moderation/block/$targetUid');
  }

  Future<List<Map<String, dynamic>>> getBlockedUsers() async {
    final res = await _apiClient.dio.get('/api/moderation/blocked');
    final raw = res.data?['items'];
    if (raw is List) {
      return raw.whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  Future<bool> isUserBlocked(String targetUid) async {
    try {
      final res = await _apiClient.dio.get(
        '/api/moderation/block/$targetUid/status',
      );
      return res.data?['isBlocked'] == true;
    } catch (_) {
      return false;
    }
  }
}

const List<String> _kReportReasons = [
  'Spam or misleading',
  'Harassment or bullying',
  'Hate speech or graphic violence',
  'Self-harm or dangerous acts',
  'Inappropriate content',
  'Other',
];

Future<void> showReportContentSheet(
  BuildContext context,
  WidgetRef ref, {
  required String targetType,
  required String targetId,
  required String targetLabel,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ReportContentSheet(
      targetType: targetType,
      targetId: targetId,
      targetLabel: targetLabel,
    ),
  );
}

class _ReportContentSheet extends ConsumerStatefulWidget {
  final String targetType;
  final String targetId;
  final String targetLabel;

  const _ReportContentSheet({
    required this.targetType,
    required this.targetId,
    required this.targetLabel,
  });

  @override
  ConsumerState<_ReportContentSheet> createState() =>
      _ReportContentSheetState();
}

class _ReportContentSheetState extends ConsumerState<_ReportContentSheet> {
  String _selectedReason = _kReportReasons.first;
  final TextEditingController _detailsController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final msg = await ref.read(moderationServiceProvider).reportContent(
            targetType: widget.targetType,
            targetId: widget.targetId,
            reason: _selectedReason,
            details: _detailsController.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not submit report. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Report ${widget.targetLabel}',
                  style: GoogleFonts.outfit(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Select a reason so our moderation team can review this.',
                  style: GoogleFonts.outfit(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _kReportReasons.map((reason) {
                    final selected = _selectedReason == reason;
                    return ChoiceChip(
                      label: Text(
                        reason,
                        style: GoogleFonts.outfit(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: selected,
                      selectedColor: primary.withValues(alpha: 0.2),
                      onSelected: (_) =>
                          setState(() => _selectedReason = reason),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _detailsController,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: InputDecoration(
                    hintText: 'Additional details (optional)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: _submitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: Text(
                    _submitting ? 'Submitting...' : 'Submit Report',
                    style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> confirmAndBlockUser(
  BuildContext context,
  WidgetRef ref, {
  required String targetUserId,
  required String displayName,
  VoidCallback? onBlocked,
}) async {
  final theme = Theme.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Block $displayName?'),
      content: Text(
        'You will no longer see posts or comments from $displayName, and any follow connection will be removed. You can unblock them anytime in Settings.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Block User'),
        ),
      ],
    ),
  );

  if (confirmed != true) return false;
  try {
    await ref.read(moderationServiceProvider).blockUser(targetUserId);
    ref.invalidate(paginatedStoriesProvider);
    onBlocked?.call();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$displayName has been blocked.')),
      );
    }
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not block user right now. Please try again.'),
        ),
      );
    }
    return false;
  }
}

class BlockedUsersScreen extends ConsumerStatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  ConsumerState<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends ConsumerState<BlockedUsersScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await ref.read(moderationServiceProvider).getBlockedUsers();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _unblock(String uid, String name) async {
    try {
      await ref.read(moderationServiceProvider).unblockUser(uid);
      ref.invalidate(paginatedStoriesProvider);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((u) => u['userId'] == uid);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unblocked $name')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not unblock user.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blocked Users'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.block_rounded,
                          size: 42,
                          color: theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No blocked users',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Users you block from stories, comments, profiles, or chats will appear here.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final u = _items[idx];
                      final uid = (u['userId'] ?? '') as String;
                      final name =
                          (u['displayName'] as String?) ?? 'Member';
                      final username = (u['username'] as String?) ?? '';
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: theme.dividerColor),
                        ),
                        child: Row(
                          children: [
                            AppAvatar(
                              imageUrl: u['profilePicture'] as String?,
                              radius: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: GoogleFonts.outfit(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (username.isNotEmpty)
                                    Text(
                                      '@$username',
                                      style: GoogleFonts.outfit(
                                        fontSize: 12,
                                        color: theme
                                            .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            OutlinedButton(
                              onPressed: () => _unblock(uid, name),
                              child: const Text('Unblock'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
