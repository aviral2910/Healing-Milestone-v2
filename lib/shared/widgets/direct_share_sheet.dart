import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shimmer/shimmer.dart';

import 'package:healing_milestones/core/models/user_model.dart';
import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/chat/data/models/chat_models.dart';
import 'package:healing_milestones/features/chat/presentation/providers/chat_providers.dart';
import 'package:healing_milestones/features/chat/presentation/screens/chat_room_screen.dart';
import 'package:healing_milestones/features/health_snapshot/presentation/screens/qr_scan_screen.dart';
import 'package:healing_milestones/features/search/data/api_search_repository.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/qr_share_preview.dart';

class DirectShareSheet extends ConsumerStatefulWidget {
  final String? storyId;
  final String? journeyId;
  final String? profileId;
  final Map<String, dynamic>? sharedCheckIn;
  final String? sheetTitle;
  final String? previewBadge;
  final String? previewTitle;
  final String? previewSubtitle;
  final String? copyableText;
  final String? copyLinkText;
  final String? shareSubject;
  final String? headerNotice;
  final String shareUrl;
  final String shareText;
  final String qrBottomText;

  const DirectShareSheet({
    super.key,
    this.storyId,
    this.journeyId,
    this.profileId,
    this.sharedCheckIn,
    this.sheetTitle,
    this.previewBadge,
    this.previewTitle,
    this.previewSubtitle,
    this.copyableText,
    this.copyLinkText,
    this.shareSubject,
    this.headerNotice,
    required this.shareUrl,
    required this.shareText,
    required this.qrBottomText,
  });

  @override
  ConsumerState<DirectShareSheet> createState() => _DirectShareSheetState();
}

class _DirectShareSheetState extends ConsumerState<DirectShareSheet> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  Timer? _searchDebounce;
  int _searchRequestId = 0;

  String _searchQuery = '';
  bool _isSearchingRemote = false;
  List<UserModel> _remoteResults = const [];

  final Set<String> _selectedUserIds = {};
  final Map<String, String> _selectedFirstNames = {};
  bool _isSending = false;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String get _resolvedTitle {
    if (widget.sheetTitle != null && widget.sheetTitle!.isNotEmpty) {
      return widget.sheetTitle!;
    }
    if (widget.sharedCheckIn != null) return 'Share Check-In';
    if (widget.journeyId != null) return 'Share Journey';
    if (widget.storyId != null) return 'Share Story';
    if (widget.profileId != null) return 'Share Profile';
    return 'Share';
  }

  void _onSearchChanged(String raw) {
    final cleaned = raw.trim();
    _searchDebounce?.cancel();

    setState(() {
      _searchQuery = cleaned;
      if (cleaned.isEmpty) {
        _isSearchingRemote = false;
        _remoteResults = const [];
      } else {
        _isSearchingRemote = true;
      }
    });

    if (cleaned.isEmpty) return;

    final int requestId = ++_searchRequestId;
    _searchDebounce = Timer(const Duration(milliseconds: 260), () async {
      try {
        final results = await ref
            .read(apiSearchRepositoryProvider)
            .searchPeople(cleaned, skip: 0, limit: 24);
        if (!mounted || requestId != _searchRequestId) return;
        setState(() {
          _remoteResults = results;
          _isSearchingRemote = false;
        });
      } catch (_) {
        if (!mounted || requestId != _searchRequestId) return;
        setState(() {
          _remoteResults = const [];
          _isSearchingRemote = false;
        });
      }
    });
  }

  Future<void> _sendToSelected(
    List<ChatRoom> rooms,
    UserModel? currentUser,
  ) async {
    if (_selectedUserIds.isEmpty || _isSending) return;

    setState(() => _isSending = true);

    try {
      final repo = ref.read(chatRepositoryProvider);
      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      if (currentUid == null) return;

      final followingSet = (currentUser?.followingList ?? const <String>[])
          .toSet();
      final followersSet = (currentUser?.followersList ?? const <String>[])
          .toSet();

      final optionalNote = _noteController.text.trim();
      final targets = _selectedUserIds.toList();
      String? singleTargetRoomId;
      String singleTargetRoomType = 'peer';

      for (final targetUserId in targets) {
        String? roomId;
        String roomType = 'peer';
        for (final r in rooms) {
          if (r.participants.contains(targetUserId) &&
              r.participants.contains(currentUid)) {
            roomId = r.id;
            roomType = r.type;
            break;
          }
        }
        final isMutual =
            followingSet.contains(targetUserId) &&
            followersSet.contains(targetUserId);
        roomId ??= await repo.requestChat(targetUserId, isMutual: isMutual);

        await repo.sendMessage(
          roomId: roomId,
          senderId: currentUid,
          text: optionalNote.isNotEmpty ? optionalNote : null,
          sharedJourneyId: widget.sharedCheckIn == null
              ? widget.journeyId
              : null,
          sharedStoryId: widget.storyId,
          sharedProfileId: widget.profileId,
          sharedCheckIn: widget.sharedCheckIn,
        );

        if (targets.length == 1) {
          singleTargetRoomId = roomId;
          singleTargetRoomType = roomType;
        }
      }

      if (!mounted) return;
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);

      // Close the share sheet first
      navigator.pop();

      if (targets.length == 1 && singleTargetRoomId != null) {
        final roomToOpen = singleTargetRoomId;
        // Open the conversation directly so the user lands right on the shared card
        navigator.push(
          MaterialPageRoute(
            builder: (_) => ChatRoomScreen(
              roomId: roomToOpen,
              roomType: singleTargetRoomType,
            ),
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Sent to ${targets.length} chats'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to share: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _toggleSelection(String userId, String firstName) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedUserIds.contains(userId)) {
        _selectedUserIds.remove(userId);
        _selectedFirstNames.remove(userId);
      } else {
        _selectedUserIds.add(userId);
        _selectedFirstNames[userId] = firstName;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeChatsAsync = ref.watch(activeChatsProvider);
    final currentUser = ref.watch(currentUserProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final bool isKeyboardOpen = viewInsets.bottom > 0;
    final maxSheetHeight = (screenHeight - viewInsets.bottom - 28).clamp(
      220.0,
      screenHeight * 0.82,
    );
    final double minContactsHeight = isKeyboardOpen ? 68.0 : 164.0;

    final List<ChatRoom> validRooms = currentUser == null
        ? const []
        : (activeChatsAsync.value ?? const <ChatRoom>[])
              .where(
                (r) =>
                    r.participants.contains(currentUser.userId) &&
                    r.participants.length > 1 &&
                    r.type != 'support',
              )
              .toList();

    // Recent chat partner IDs (in recency order)
    final List<String> recentPartnerIds = [];
    for (final room in validRooms) {
      final otherId = room.participants.firstWhere(
        (id) => id != currentUser?.userId,
        orElse: () => '',
      );
      if (otherId.isNotEmpty && !recentPartnerIds.contains(otherId)) {
        recentPartnerIds.add(otherId);
      }
    }

    final followingSet = (currentUser?.followingList ?? const <String>[])
        .toSet();
    final followersSet = (currentUser?.followersList ?? const <String>[])
        .toSet();

    // Default suggested IDs: recent chats first, then followed people (up to 16)
    final List<String> suggestedUserIds = [...recentPartnerIds];
    if (currentUser != null) {
      for (final followedId in currentUser.followingList) {
        if (followedId == currentUser.userId) continue;
        if (!suggestedUserIds.contains(followedId)) {
          suggestedUserIds.add(followedId);
        }
        if (suggestedUserIds.length >= 16) break;
      }
    }

    final bool hasPreview =
        (widget.previewTitle?.trim().isNotEmpty ?? false) ||
        (widget.previewSubtitle?.trim().isNotEmpty ?? false);
    final bool isSearching = _searchQuery.isNotEmpty;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.14 : 0.08,
                ),
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // --- DRAG HANDLE ---
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // --- COHESIVE HEADER (Title left, Close right) ---
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _resolvedTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 17.5,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 21,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),

                // --- COMPACT PREVIEW CARD (collapses softly when keyboard/search is active) ---
                if (hasPreview && !isSearching && !isKeyboardOpen)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: isDark ? 0.045 : 0.035,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: isDark ? 0.10 : 0.08,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.previewBadge != null &&
                              widget.previewBadge!.isNotEmpty) ...[
                            Text(
                              widget.previewBadge!.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 3),
                          ],
                          if (widget.previewTitle != null &&
                              widget.previewTitle!.trim().isNotEmpty)
                            Text(
                              widget.previewTitle!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          if (widget.previewSubtitle != null &&
                              widget.previewSubtitle!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.previewSubtitle!.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                // --- OPTIONAL PRIVATE NOTICE ---
                if (widget.headerNotice != null &&
                    widget.headerNotice!.isNotEmpty &&
                    !isSearching &&
                    !isKeyboardOpen)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.12 : 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.headerNotice!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // --- INSTAGRAM-STYLE GLOBAL PEOPLE SEARCH BAR (Always available when signed in) ---
                if (currentUser != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Container(
                      height: 42,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: isDark ? 0.05 : 0.04,
                        ),
                        borderRadius: BorderRadius.circular(21),
                        border: Border.all(
                          color: isSearching
                              ? primary.withValues(alpha: 0.45)
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: isDark ? 0.10 : 0.08,
                                ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 14),
                          Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: isSearching
                                ? primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 14,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Search people or @username...',
                                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: 14,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.7),
                                ),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              onChanged: _onSearchChanged,
                            ),
                          ),
                          if (isSearching)
                            IconButton(
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                              icon: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                            )
                          else
                            const SizedBox(width: 12),
                        ],
                      ),
                    ),
                  ),

                // --- CONTACTS PICKER: Grid by default, Ranked Global People List when searching ---
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minContactsHeight),
                    child: currentUser == null
                        ? Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 12,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.forum_outlined,
                                    size: 26,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.7),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Sign in to send directly in Healing Milestones chat.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : isSearching
                        ? _RankedSearchResultsList(
                            query: _searchQuery,
                            currentUserId: currentUser.userId,
                            recentPartnerIds: recentPartnerIds.toSet(),
                            followingSet: followingSet,
                            followersSet: followersSet,
                            remoteResults: _remoteResults,
                            isSearchingRemote: _isSearchingRemote,
                            suggestedUserIds: suggestedUserIds,
                            selectedUserIds: _selectedUserIds,
                            onToggle: _toggleSelection,
                          )
                        : activeChatsAsync.when(
                            loading: () => _buildContactsShimmer(isDark),
                            error: (_, __) => const SizedBox.shrink(),
                            data: (_) {
                              if (suggestedUserIds.isEmpty) {
                                return Center(
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 28,
                                      vertical: 12,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (!isKeyboardOpen) ...[
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: theme.colorScheme.onSurface
                                                  .withValues(
                                                    alpha: isDark ? 0.06 : 0.05,
                                                  ),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons.person_search_rounded,
                                              size: 21,
                                              color: primary,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                        ],
                                        Text(
                                          'No recent chats yet',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'Search any name or @username above to send in chat, or share using the options below.',
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                                height: 1.35,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }

                              return _SuggestedContactsGrid(
                                userIds: suggestedUserIds,
                                selectedUserIds: _selectedUserIds,
                                onToggle: _toggleSelection,
                              );
                            },
                          ),
                  ),
                ),

                // --- OPTIONAL NOTE + SEND BAR (when 1+ contacts selected) ---
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: _selectedUserIds.isNotEmpty
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: isDark ? 0.05 : 0.04,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: theme.colorScheme.onSurface
                                        .withValues(
                                          alpha: isDark ? 0.11 : 0.09,
                                        ),
                                  ),
                                ),
                                child: TextField(
                                  controller: _noteController,
                                  maxLines: 2,
                                  minLines: 1,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontSize: 14,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Add a note (optional)...',
                                    hintStyle: theme.textTheme.bodyMedium
                                        ?.copyWith(
                                          fontSize: 14,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant
                                              .withValues(alpha: 0.7),
                                        ),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(25),
                                clipBehavior: Clip.antiAlias,
                                child: Ink(
                                  width: double.infinity,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    gradient: AppTheme.primaryGradient(context),
                                    borderRadius: BorderRadius.circular(25),
                                  ),
                                  child: InkWell(
                                    onTap: _isSending
                                        ? null
                                        : () => _sendToSelected(
                                            validRooms,
                                            currentUser,
                                          ),
                                    borderRadius: BorderRadius.circular(25),
                                    child: Center(
                                      child: _isSending
                                          ? SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color:
                                                    theme.colorScheme.onPrimary,
                                              ),
                                            )
                                          : Text(
                                              _selectedUserIds.length == 1
                                                  ? 'Send to ${_selectedFirstNames[_selectedUserIds.first] ?? 'Chat'}'
                                                  : 'Send to ${_selectedUserIds.length} Chats',
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onPrimary,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 15,
                                                    height: 1.2,
                                                  ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),

                // --- BALANCED BOTTOM ACTION DOCK ---
                Divider(
                  height: 1,
                  color: theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.09 : 0.07,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildActionBtn(
                          context: context,
                          icon: Icons.share_outlined,
                          label: 'Share',
                          accent: true,
                          onTap: () {
                            Navigator.pop(context);
                            final payload = widget.shareUrl.isNotEmpty
                                ? '${widget.shareText}\n\n${widget.shareUrl}'
                                : widget.shareText;
                            SharePlus.instance.share(
                              ShareParams(
                                text: payload,
                                subject:
                                    widget.shareSubject ?? 'Healing Milestones',
                              ),
                            );
                          },
                        ),
                        if (widget.copyableText != null &&
                            widget.copyableText!.isNotEmpty)
                          _buildActionBtn(
                            context: context,
                            icon: Icons.copy_rounded,
                            label: 'Copy Text',
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(text: widget.copyableText!),
                              );
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Copied to clipboard'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                          ),
                        if (widget.shareUrl.isNotEmpty)
                          _buildActionBtn(
                            context: context,
                            icon: Icons.link_rounded,
                            label: 'Copy Link',
                            onTap: () {
                              final textToCopy =
                                  (widget.copyLinkText?.trim().isNotEmpty ==
                                      true)
                                  ? widget.copyLinkText!.trim()
                                  : widget.shareUrl;
                              Clipboard.setData(
                                ClipboardData(text: textToCopy),
                              );
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Link copied to clipboard'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                          ),
                        if (widget.shareUrl.isNotEmpty)
                          _buildActionBtn(
                            context: context,
                            icon: Icons.qr_code_2_rounded,
                            label: 'QR Code',
                            onTap: () {
                              Navigator.pop(context);
                              showGeneralDialog(
                                context: context,
                                barrierDismissible: true,
                                barrierLabel: 'Dismiss',
                                barrierColor: Colors.black.withValues(
                                  alpha: 0.9,
                                ),
                                transitionDuration: const Duration(
                                  milliseconds: 300,
                                ),
                                pageBuilder:
                                    (context, animation, secondaryAnimation) {
                                      return QrSharePreview(
                                        id:
                                            widget.storyId ??
                                            widget.journeyId ??
                                            widget.profileId ??
                                            (widget.sharedCheckIn?['id']
                                                as String?) ??
                                            'share',
                                        shareUrl: widget.shareUrl,
                                        shareText: widget.shareText,
                                        qrBottomText: widget.qrBottomText,
                                        badge: widget.previewBadge,
                                        title: widget.previewTitle,
                                        subtitle: widget.previewSubtitle,
                                      );
                                    },
                              );
                            },
                          ),
                        if (widget.journeyId != null ||
                            widget.storyId != null ||
                            widget.profileId != null)
                          _buildActionBtn(
                            context: context,
                            icon: Icons.laptop_mac_rounded,
                            label: 'Web Sync',
                            onTap: () {
                              Navigator.pop(context);
                              String? targetId;
                              String targetType = 'snapshot';

                              if (widget.journeyId != null) {
                                targetId = widget.journeyId;
                                targetType = 'journey';
                              } else if (widget.storyId != null) {
                                targetId = widget.storyId;
                                targetType = 'story';
                              } else if (widget.profileId != null) {
                                targetId = widget.profileId;
                                targetType = 'user';
                              }

                              if (targetId != null) {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (context) => QRScanScreen(
                                      targetId: targetId!,
                                      targetType: targetType,
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContactsShimmer(bool isDark) {
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.white10 : Colors.black12,
      highlightColor: isDark ? Colors.white24 : Colors.black26,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(
            4,
            (_) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 44,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionBtn({
    required BuildContext context,
    required IconData icon,
    required String label,
    bool accent = false,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: 76,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent
                      ? primary.withValues(alpha: isDark ? 0.16 : 0.12)
                      : theme.colorScheme.onSurface.withValues(
                          alpha: isDark ? 0.06 : 0.05,
                        ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent
                        ? primary.withValues(alpha: 0.36)
                        : theme.colorScheme.onSurface.withValues(
                            alpha: isDark ? 0.10 : 0.08,
                          ),
                  ),
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: accent ? primary : theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11.5,
                  color: accent
                      ? primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: accent ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Default Instagram-style 4-column avatar grid showing Recent Chats first,
/// followed by people the user follows.
class _SuggestedContactsGrid extends ConsumerWidget {
  final List<String> userIds;
  final Set<String> selectedUserIds;
  final void Function(String userId, String firstName) onToggle;

  const _SuggestedContactsGrid({
    required this.userIds,
    required this.selectedUserIds,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    final List<UserModel> visibleUsers = [];
    for (final uid in userIds) {
      final user = ref.watch(userByIdProvider(uid)).value;
      if (user != null) visibleUsers.add(user);
    }

    if (visibleUsers.isEmpty) {
      return const SizedBox(height: 12);
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const int perRow = 4;
          const double spacing = 8.0;
          final double itemWidth =
              (constraints.maxWidth - spacing * (perRow - 1)) / perRow;

          return Wrap(
            spacing: spacing,
            runSpacing: 14,
            children: visibleUsers.map((user) {
              final isSelected = selectedUserIds.contains(user.userId);
              final isPro =
                  user.role == UserRole.healthcareProfessional ||
                  user.role == UserRole.organization;
              final firstName = user.displayName.trim().split(' ').first;

              return SizedBox(
                width: itemWidth,
                child: GestureDetector(
                  onTap: () => onToggle(user.userId, firstName),
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.bottomRight,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              shape: isPro
                                  ? BoxShape.rectangle
                                  : BoxShape.circle,
                              borderRadius: isPro
                                  ? BorderRadius.circular(18)
                                  : null,
                              border: Border.all(
                                color: isSelected
                                    ? primary
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: AppAvatar(
                              imageUrl: user.profilePicture,
                              radius: 26,
                              role: user.role,
                              showRing: !isSelected && isPro,
                            ),
                          ),
                          if (isSelected)
                            Positioned(
                              right: -1,
                              bottom: -1,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: theme.colorScheme.surface,
                                    width: 2,
                                  ),
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 12,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              firstName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: isSelected
                                    ? primary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (user.isVerified) ...[
                            const SizedBox(width: 2),
                            UserBadge(
                              role: user.role,
                              isVerified: true,
                              iconSize: 11,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

/// Instagram-style ranked global people search results inside Share Sheet:
/// 1. People you follow (and recent chats) appear first
/// 2. Followers appear next
/// 3. Anyone else on Healing Milestones matching the query appears below
class _RankedSearchResultsList extends ConsumerWidget {
  final String query;
  final String currentUserId;
  final Set<String> recentPartnerIds;
  final Set<String> followingSet;
  final Set<String> followersSet;
  final List<UserModel> remoteResults;
  final bool isSearchingRemote;
  final List<String> suggestedUserIds;
  final Set<String> selectedUserIds;
  final void Function(String userId, String firstName) onToggle;

  const _RankedSearchResultsList({
    required this.query,
    required this.currentUserId,
    required this.recentPartnerIds,
    required this.followingSet,
    required this.followersSet,
    required this.remoteResults,
    required this.isSearchingRemote,
    required this.suggestedUserIds,
    required this.selectedUserIds,
    required this.onToggle,
  });

  int _priorityFor(UserModel user) {
    final isFollowing = followingSet.contains(user.userId);
    final isRecent = recentPartnerIds.contains(user.userId);
    final isFollower = followersSet.contains(user.userId);

    if (isFollowing && isRecent) return 0;
    if (isFollowing) return 1;
    if (isRecent) return 2;
    if (isFollower) return 3;
    return 4;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final q = query.toLowerCase();

    // Merge local matching suggested users (instant!) + global remote results (deduped)
    final Map<String, UserModel> merged = {};

    for (final uid in suggestedUserIds) {
      if (uid == currentUserId) continue;
      final user = ref.watch(userByIdProvider(uid)).value;
      if (user == null) continue;
      final matches =
          user.displayName.toLowerCase().contains(q) ||
          (user.username?.toLowerCase().contains(q) ?? false) ||
          (user.specialty?.toLowerCase().contains(q) ?? false);
      if (matches) merged[user.userId] = user;
    }

    for (final user in remoteResults) {
      if (user.userId == currentUserId) continue;
      merged.putIfAbsent(user.userId, () => user);
    }

    final ranked = merged.values.toList()
      ..sort((a, b) {
        final pa = _priorityFor(a);
        final pb = _priorityFor(b);
        if (pa != pb) return pa.compareTo(pb);
        return a.displayName.toLowerCase().compareTo(
          b.displayName.toLowerCase(),
        );
      });

    if (ranked.isEmpty && isSearchingRemote) {
      return Shimmer.fromColors(
        baseColor: isDark ? Colors.white10 : Colors.black12,
        highlightColor: isDark ? Colors.white24 : Colors.black26,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(
              3,
              (_) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 120,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 80,
                            height: 10,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (ranked.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Text(
            'No people found matching "$query"',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      itemCount: ranked.length + (isSearchingRemote ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == ranked.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: primary,
                ),
              ),
            ),
          );
        }

        final user = ranked[index];
        final isSelected = selectedUserIds.contains(user.userId);
        final isFollowing = followingSet.contains(user.userId);
        final isRecent = recentPartnerIds.contains(user.userId);
        final isPro =
            user.role == UserRole.healthcareProfessional ||
            user.role == UserRole.organization;
        final firstName = user.displayName.trim().split(' ').first;

        final String? secondaryLine =
            (user.role == UserRole.healthcareProfessional &&
                (user.specialty?.trim().isNotEmpty ?? false))
            ? user.specialty!.trim()
            : (user.username != null && user.username!.trim().isNotEmpty
                  ? '@${user.username!.trim()}'
                  : null);

        final String? relationshipLabel = isFollowing
            ? 'Following'
            : (isRecent ? 'Recent chat' : null);

        return InkWell(
          onTap: () => onToggle(user.userId, firstName),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              children: [
                AppAvatar(
                  imageUrl: user.profilePicture,
                  radius: 22,
                  role: user.role,
                  showRing: isPro,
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
                              user.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                          if (user.isVerified) ...[
                            const SizedBox(width: 4),
                            UserBadge(
                              role: user.role,
                              isVerified: user.isVerified,
                              iconSize: 14,
                            ),
                          ],
                        ],
                      ),
                      if (secondaryLine != null || relationshipLabel != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              if (secondaryLine != null)
                                Flexible(
                                  child: Text(
                                    secondaryLine,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              if (secondaryLine != null &&
                                  relationshipLabel != null)
                                Text(
                                  ' · ',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 12.5,
                                  ),
                                ),
                              if (relationshipLabel != null)
                                Text(
                                  relationshipLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? primary : Colors.transparent,
                    border: Border.all(
                      color: isSelected
                          ? primary
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.45,
                            ),
                      width: 1.8,
                    ),
                  ),
                  child: isSelected
                      ? Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: theme.colorScheme.onPrimary,
                        )
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
