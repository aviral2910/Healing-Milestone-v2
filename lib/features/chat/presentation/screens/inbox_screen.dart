import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';

import 'package:healing_milestones/core/models/user_model.dart';
import 'package:healing_milestones/core/presentation/widgets/user_badge.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/features/chat/data/models/chat_models.dart';
import 'package:healing_milestones/features/chat/presentation/providers/chat_providers.dart';
import 'package:healing_milestones/features/chat/presentation/screens/chat_room_screen.dart';
import 'package:healing_milestones/shared/widgets/app_avatar.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging &&
          _selectedTab != _tabController.index) {
        setState(() => _selectedTab = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _selectTab(int idx) {
    if (_selectedTab == idx) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedTab = idx);
    _tabController.animateTo(idx);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final activeChats = ref.watch(activeChatsProvider).value ?? const [];
    final pendingRequests =
        ref.watch(pendingRequestsProvider).value ?? const [];
    final pendingCount = pendingRequests.length;
    final bool hasAnyChats =
        activeChats.isNotEmpty || pendingRequests.isNotEmpty;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // --- HEADER ---
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Messages',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        context.push('/search');
                      },
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: isDark ? 0.12 : 0.09,
                            ),
                          ),
                        ),
                        child: Icon(
                          Icons.person_search_rounded,
                          size: 19,
                          color: primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // --- QUICK LOCAL FILTER PILL (only shown when user has conversations) ---
            if (hasAnyChats)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.11 : 0.08,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) =>
                              setState(() => _searchQuery = val.trim()),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14.5,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search messages or people...',
                            hintStyle: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 14.5,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.7),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_searchQuery.isNotEmpty)
                        IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                        )
                      else
                        const SizedBox(width: 12),
                    ],
                  ),
                ),
              ),

            // --- SLEEK SEGMENTED PILL TABS ---
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.10 : 0.08,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _InboxTabPill(
                        label: 'Primary',
                        isSelected: _selectedTab == 0,
                        onTap: () => _selectTab(0),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _InboxTabPill(
                        label: 'Requests',
                        badgeCount: pendingCount,
                        isSelected: _selectedTab == 1,
                        onTap: () => _selectTab(1),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // --- TAB LISTS ---
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _ActiveChatsList(searchQuery: _searchQuery),
                  _PendingRequestsList(searchQuery: _searchQuery),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InboxTabPill extends StatelessWidget {
  final String label;
  final int badgeCount;
  final bool isSelected;
  final VoidCallback onTap;

  const _InboxTabPill({
    required this.label,
    this.badgeCount = 0,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          gradient: isSelected ? AppTheme.primaryGradient(context) : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.onPrimary.withValues(alpha: 0.18)
                      : theme.colorScheme.error,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeCount > 99 ? '99+' : '$badgeCount',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isSelected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onError,
                    fontWeight: FontWeight.w800,
                    fontSize: 10.5,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _formatInboxTime(DateTime time) {
  final local = time.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final msgDay = DateTime(local.year, local.month, local.day);
  final diff = today.difference(msgDay).inDays;

  if (diff == 0) return DateFormat.jm().format(local);
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return DateFormat.E().format(local);
  if (local.year == now.year) return DateFormat('MMM d').format(local);
  return DateFormat('MMM d, yy').format(local);
}

class _ActiveChatsList extends ConsumerWidget {
  final String searchQuery;
  const _ActiveChatsList({required this.searchQuery});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeChatsAsync = ref.watch(activeChatsProvider);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return activeChatsAsync.when(
      data: (chats) {
        if (chats.isEmpty) {
          return RefreshIndicator(
            color: primary,
            backgroundColor: theme.colorScheme.surface,
            onRefresh: () async {
              ref.invalidate(activeChatsProvider);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                SizedBox(height: MediaQuery.sizeOf(context).height * 0.16),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Icon(
                            Icons.forum_outlined,
                            size: 34,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'No conversations yet',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Connect with verified doctors, wellness guides, or fellow members to start a conversation.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            context.push('/search');
                          },
                          icon: const Icon(
                            Icons.person_search_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Find People & Doctors',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          color: primary,
          backgroundColor: theme.colorScheme.surface,
          onRefresh: () async {
            ref.invalidate(activeChatsProvider);
          },
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.only(top: 6, bottom: 28),
            itemCount: chats.length,
            separatorBuilder: (_, __) => Padding(
              padding: const EdgeInsets.only(left: 86, right: 20),
              child: Divider(
                height: 1,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
              ),
            ),
            itemBuilder: (context, index) {
              final chat = chats[index];
              final currentUser = ref.watch(currentUserProvider);
              if (currentUser == null) return const SizedBox.shrink();

              final queryLower = searchQuery.toLowerCase();

              if (chat.type == 'support') {
                if (queryLower.isNotEmpty &&
                    !'healing milestones support'.contains(queryLower) &&
                    !chat.lastMessageText.toLowerCase().contains(queryLower)) {
                  return const SizedBox.shrink();
                }

                final isMine = chat.lastMessageSenderId == currentUser.userId;
                final unread = isMine
                    ? 0
                    : (chat.unreadCount[currentUser.userId] ?? 0);

                return _ChatListTile(
                  title: 'Healing Milestones Support',
                  subtitle: chat.lastMessageText.isEmpty
                      ? 'Tap to message our support team'
                      : (isMine
                            ? 'You: ${chat.lastMessageText}'
                            : chat.lastMessageText),
                  time: chat.lastMessageTime,
                  isUnread: unread > 0,
                  unreadCount: unread,
                  leading: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: AppTheme.primaryGradient(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.support_agent_rounded,
                      color: theme.colorScheme.onPrimary,
                      size: 26,
                    ),
                  ),
                  badge: Icon(
                    Icons.verified_rounded,
                    size: 16,
                    color: primary,
                  ),
                  onTap: () => _navigateToChat(context, chat.id, chat.type),
                );
              }

              final otherUserId = chat.participants.firstWhere(
                (id) => id != currentUser.userId,
                orElse: () => chat.participants.first,
              );
              final otherUserAsync = ref.watch(userByIdProvider(otherUserId));

              return otherUserAsync.when(
                data: (otherUser) {
                  if (otherUser == null) return const SizedBox.shrink();

                  if (queryLower.isNotEmpty) {
                    final haystack =
                        '${otherUser.displayName} ${otherUser.username ?? ''} ${otherUser.specialty ?? ''} ${chat.lastMessageText}'
                            .toLowerCase();
                    if (!haystack.contains(queryLower)) {
                      return const SizedBox.shrink();
                    }
                  }

                  final isSentRequest =
                      chat.status == 'pending' &&
                      chat.initiatorId == currentUser.userId;
                  final isMine = chat.lastMessageSenderId == currentUser.userId;
                  final unread = isMine
                      ? 0
                      : (chat.unreadCount[currentUser.userId] ?? 0);
                  final isPro =
                      otherUser.role == UserRole.healthcareProfessional ||
                      otherUser.role == UserRole.organization;

                  String displaySubtitle = chat.lastMessageText;
                  if (isSentRequest) {
                    displaySubtitle = displaySubtitle.isEmpty
                        ? 'Message request sent'
                        : 'Request sent · $displaySubtitle';
                  } else if (displaySubtitle.isEmpty) {
                    displaySubtitle = isMine ? 'Sent a message' : 'Say hi!';
                  } else if (isMine) {
                    displaySubtitle = 'You: $displaySubtitle';
                  }

                  return _ChatListTile(
                    title: otherUser.displayName,
                    subtitle: displaySubtitle,
                    time: chat.lastMessageTime,
                    isUnread: unread > 0,
                    unreadCount: unread,
                    isPendingBadge: isSentRequest,
                    badge: UserBadge(
                      role: otherUser.role,
                      isVerified: otherUser.isVerified,
                      iconSize: 15,
                    ),
                    leading: AppAvatar(
                      imageUrl: otherUser.profilePicture,
                      radius: 26,
                      role: otherUser.role,
                      showRing: isPro,
                    ),
                    onTap: () => _navigateToChat(context, chat.id, chat.type),
                    onLongPress: () => _showDeleteChatSheet(
                      context,
                      ref,
                      chat: chat,
                      otherName: otherUser.displayName,
                    ),
                  );
                },
                loading: () => const _ChatRowShimmer(),
                error: (_, __) => const SizedBox.shrink(),
              );
            },
          ),
        );
      },
      loading: () => const Center(child: AppLoader()),
      error: (e, st) => Center(child: Text('Error: $e')),
    );
  }

  void _navigateToChat(BuildContext context, String roomId, String roomType) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(roomId: roomId, roomType: roomType),
      ),
    );
  }

  void _showDeleteChatSheet(
    BuildContext context,
    WidgetRef ref, {
    required ChatRoom chat,
    required String otherName,
  }) {
    HapticFeedback.mediumImpact();
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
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
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    'Delete chat with $otherName?',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    'This permanently removes the conversation and its message history for both of you.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Divider(
                  height: 1,
                  color: theme.dividerColor.withValues(alpha: 0.14),
                ),
                InkWell(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    ref.read(chatRepositoryProvider).deleteChatRoom(chat.id);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          color: theme.colorScheme.error,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Delete Chat',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  color: theme.dividerColor.withValues(alpha: 0.14),
                ),
                InkWell(
                  onTap: () => Navigator.of(ctx).pop(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Center(
                      child: Text(
                        'Cancel',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PendingRequestsList extends ConsumerWidget {
  final String searchQuery;
  const _PendingRequestsList({required this.searchQuery});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingRequestsAsync = ref.watch(pendingRequestsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return pendingRequestsAsync.when(
      data: (chats) {
        if (chats.isEmpty) {
          return RefreshIndicator(
            color: primary,
            backgroundColor: theme.colorScheme.surface,
            onRefresh: () async {
              ref.invalidate(pendingRequestsProvider);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                SizedBox(height: MediaQuery.sizeOf(context).height * 0.18),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.12 : 0.08,
                              ),
                            ),
                          ),
                          child: Icon(
                            Icons.mark_email_read_outlined,
                            size: 32,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'No message requests',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Requests from people you don’t follow yet will appear here so you stay in control.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          color: primary,
          backgroundColor: theme.colorScheme.surface,
          onRefresh: () async {
            ref.invalidate(pendingRequestsProvider);
          },
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            itemCount: chats.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final chat = chats[index];
              final currentUser = ref.watch(currentUserProvider);
              if (currentUser == null) return const SizedBox.shrink();

              final otherUserId = chat.participants.firstWhere(
                (id) => id != currentUser.userId,
                orElse: () => chat.participants.first,
              );
              final otherUserAsync = ref.watch(userByIdProvider(otherUserId));

              return otherUserAsync.when(
                data: (otherUser) {
                  if (otherUser == null) return const SizedBox.shrink();

                  final queryLower = searchQuery.toLowerCase();
                  if (queryLower.isNotEmpty) {
                    final haystack =
                        '${otherUser.displayName} ${otherUser.username ?? ''} ${chat.lastMessageText}'
                            .toLowerCase();
                    if (!haystack.contains(queryLower)) {
                      return const SizedBox.shrink();
                    }
                  }

                  final isPro =
                      otherUser.role == UserRole.healthcareProfessional ||
                      otherUser.role == UserRole.organization;

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChatRoomScreen(
                              roomId: chat.id,
                              roomType: chat.type,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: isDark ? 0.11 : 0.08,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AppAvatar(
                                  imageUrl: otherUser.profilePicture,
                                  radius: 24,
                                  role: otherUser.role,
                                  showRing: isPro,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              otherUser.displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          if (otherUser.isVerified) ...[
                                            const SizedBox(width: 5),
                                            UserBadge(
                                              role: otherUser.role,
                                              isVerified: otherUser.isVerified,
                                              iconSize: 15,
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        chat.lastMessageText.isEmpty
                                            ? 'Wants to start a conversation'
                                            : chat.lastMessageText,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (chat.lastMessageTime != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    _formatInboxTime(chat.lastMessageTime!),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () {
                                      HapticFeedback.lightImpact();
                                      ref
                                          .read(chatRepositoryProvider)
                                          .declineChat(chat.id);
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor:
                                          theme.colorScheme.onSurfaceVariant,
                                      side: BorderSide(
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.16),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: const Text(
                                      'Decline',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      ref
                                          .read(chatRepositoryProvider)
                                          .acceptChat(chat.id);
                                    },
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: const Text(
                                      'Accept',
                                      style: TextStyle(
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
                    ),
                  );
                },
                loading: () => const _ChatRowShimmer(),
                error: (_, __) => const SizedBox.shrink(),
              );
            },
          ),
        );
      },
      loading: () => const Center(child: AppLoader()),
      error: (e, st) => Center(child: Text('Error: $e')),
    );
  }
}

class _ChatListTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final DateTime? time;
  final bool isUnread;
  final int unreadCount;
  final bool isPendingBadge;
  final Widget? badge;
  final Widget leading;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ChatListTile({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.isUnread,
    this.unreadCount = 0,
    this.isPendingBadge = false,
    this.badge,
    required this.leading,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 11.0),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: isUnread
                                ? FontWeight.w700
                                : FontWeight.w600,
                            fontSize: 15.5,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 5),
                        badge!,
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isUnread
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: isUnread ? FontWeight.w600 : FontWeight.w400,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (time != null)
                  Text(
                    _formatInboxTime(time!),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11.5,
                      color: isUnread
                          ? primary
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: isUnread ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                const SizedBox(height: 5),
                if (unreadCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      unreadCount > 99 ? '99+' : '$unreadCount',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 10.5,
                      ),
                    ),
                  )
                else if (isPendingBadge)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.08,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Pending',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatRowShimmer extends StatelessWidget {
  const _ChatRowShimmer();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.white10 : Colors.black12,
      highlightColor: isDark ? Colors.white24 : Colors.black26,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 130,
                    height: 14,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 200,
                    height: 11,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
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
}
