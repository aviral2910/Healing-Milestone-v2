import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_routes.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../medical_vault/data/models/vault_access_models.dart';
import '../../../medical_vault/presentation/providers/vault_access_provider.dart';
import '../../../medical_vault/presentation/screens/vault_access_screen.dart';
import '../providers/notifications_provider.dart';

/// Unified Notification Center accessible from the Home AppBar bell icon.
/// Consolidates Medical Vault OTP access requests, comments, reactions, followers,
/// chat requests, vehicle QR alerts, and order updates in one place.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final Set<String> _locallyReadIds = {};
  final Set<String> _locallyDeletedIds = {};
  bool _markingAll = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(notificationsFeedProvider);
      ref.invalidate(unreadNotificationsCountProvider);
      ref.invalidate(vaultAccessSummaryProvider);
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(notificationsFeedProvider);
    ref.invalidate(unreadNotificationsCountProvider);
    ref.invalidate(vaultAccessSummaryProvider);
    await Future.wait([
      ref.read(notificationsFeedProvider.future),
      ref.read(vaultAccessSummaryProvider.future),
    ]);
  }

  Future<void> _markAllRead(List<AppNotificationItem> items) async {
    if (_markingAll) return;
    HapticFeedback.selectionClick();
    setState(() {
      _markingAll = true;
      for (final item in items) {
        _locallyReadIds.add(item.id);
      }
    });
    try {
      await ref.read(notificationsRepositoryProvider).markAllRead();
      ref.invalidate(notificationsFeedProvider);
      ref.invalidate(unreadNotificationsCountProvider);
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _openNotification(AppNotificationItem item) async {
    HapticFeedback.selectionClick();
    if (!item.isRead && !_locallyReadIds.contains(item.id)) {
      setState(() => _locallyReadIds.add(item.id));
      ref.read(notificationsRepositoryProvider).markRead(item.id).then((_) {
        ref.invalidate(unreadNotificationsCountProvider);
      });
    }

    if (!mounted) return;
    final data = item.data;
    switch (item.type) {
      case 'vault_access_request':
      case 'vault_access_approved':
      case 'vault_access_revoked':
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const VaultAccessScreen()),
        );
        ref.invalidate(vaultAccessSummaryProvider);
        ref.invalidate(notificationsFeedProvider);
        ref.invalidate(unreadNotificationsCountProvider);
        return;
      case 'vehicle_tag_alert':
      case 'low_call_credits':
      case 'order_update':
        context.push('/tag');
        return;
      case 'story_comment':
      case 'story_reaction':
      case 'story_verified':
        final storyId = data['storyId']?.toString();
        if (storyId != null && storyId.isNotEmpty) {
          context.push('/story/$storyId');
        }
        return;
      case 'milestone_comment':
      case 'milestone_reaction':
      case 'journey_follow':
        final journeyId = data['journeyId']?.toString();
        if (journeyId != null && journeyId.isNotEmpty) {
          context.push('/journey/$journeyId');
        }
        return;
      case 'new_follower':
        final uid = data['followerUid']?.toString();
        if (uid != null && uid.isNotEmpty) {
          context.push('/user/$uid');
        }
        return;
      case 'chat_message':
      case 'chat_request':
      case 'chat_accepted':
        final roomId = data['roomId']?.toString();
        if (roomId != null && roomId.isNotEmpty) {
          final roomType = (data['roomType'] ?? 'peer').toString();
          context.push(AppRoutes.chatRoom(roomId, roomType: roomType));
          return;
        }
        context.push(AppRoutes.supportChat);
        return;
      case 'verification_update':
        context.push(AppRoutes.profile);
        return;
      default:
        return;
    }
  }

  String _formatRelative(DateTime? dt) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('MMM d').format(dt);
  }

  (IconData, Color) _styleForType(String type, ThemeData theme, bool isDark) {
    final primary = theme.colorScheme.primary;
    switch (type) {
      case 'vault_access_request':
      case 'vault_access_approved':
      case 'vault_access_revoked':
        return (Icons.verified_user_rounded, primary);
      case 'vehicle_tag_alert':
      case 'low_call_credits':
        return (
          Icons.directions_car_rounded,
          isDark ? const Color(0xFFE56B6F) : const Color(0xFFD1434B),
        );
      case 'order_update':
        return (
          Icons.local_shipping_outlined,
          isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
        );
      case 'story_comment':
      case 'milestone_comment':
        return (
          Icons.chat_bubble_outline_rounded,
          isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
        );
      case 'story_reaction':
      case 'milestone_reaction':
        return (
          Icons.favorite_rounded,
          isDark ? const Color(0xFFF472B6) : const Color(0xFFDB2777),
        );
      case 'new_follower':
      case 'journey_follow':
        return (
          Icons.person_add_alt_1_rounded,
          isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A),
        );
      case 'chat_request':
      case 'chat_accepted':
        return (
          Icons.forum_outlined,
          isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED),
        );
      case 'story_verified':
      case 'verification_update':
        return (Icons.verified_rounded, primary);
      default:
        return (Icons.notifications_none_rounded, primary);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final user = ref.watch(currentUserProvider);

    if (user == null) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: theme.scaffoldBackgroundColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            'Notifications',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.notifications_none_rounded,
                  size: 46,
                  color: primary.withValues(alpha: 0.7),
                ),
                const SizedBox(height: 12),
                Text(
                  'Sign in to see your notifications',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Medical Vault OTP requests, story activity, chats, and QR alerts will appear here.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.push(AppRoutes.login),
                  child: const Text('Sign In'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final feedAsync = ref.watch(notificationsFeedProvider);
    final vaultSummary =
        ref.watch(vaultAccessSummaryProvider).value ??
        VaultAccessSummary.empty();
    final pendingVaultGrants = [
      ...vaultSummary.pendingIncoming,
      ...vaultSummary.pendingOwnerGrants,
    ];

    final allItems = (feedAsync.value?.items ?? const <AppNotificationItem>[])
        .where((i) => !_locallyDeletedIds.contains(i.id))
        .map(
          (i) => _locallyReadIds.contains(i.id) ? i.copyWith(isRead: true) : i,
        )
        .toList();
    final hasUnread = allItems.any((i) => !i.isRead);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Notifications',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (hasUnread)
            TextButton(
              onPressed: _markingAll ? null : () => _markAllRead(allItems),
              child: Text(
                'Read all',
                style: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          IconButton(
            tooltip: 'Notification Preferences',
            icon: Icon(
              Icons.tune_rounded,
              size: 21,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              context.push(AppRoutes.notificationSettings);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: primary,
        onRefresh: _refresh,
        child: feedAsync.isLoading && !feedAsync.hasValue
            ? const Center(child: CircularProgressIndicator())
            : (pendingVaultGrants.isEmpty && allItems.isEmpty)
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(24, 96, 24, 40),
                children: [
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: isDark ? 0.13 : 0.09),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.notifications_none_rounded,
                        size: 30,
                        color: primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'You’re all caught up',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Medical Vault access requests, story comments, reactions, followers, chats, and vehicle QR alerts will all show up here.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              )
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                children: [
                  // Actionable Medical Vault OTP requests always pinned at top
                  if (pendingVaultGrants.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                      child: Text(
                        'ACTION NEEDED',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    ...pendingVaultGrants.map((grant) {
                      final granteeName =
                          grant.grantee?.displayName ?? 'Family member';
                      final permLabel = grant.targetPermission == 'edit'
                          ? 'View & Edit'
                          : 'View Only';
                      final subtitle = grant.status == 'pending_grant'
                          ? 'Confirm OTP to activate $permLabel access for $granteeName.'
                          : '$granteeName requested $permLabel access to your Medical Vault.';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: primary.withValues(
                            alpha: isDark ? 0.12 : 0.08,
                          ),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: primary.withValues(alpha: 0.36),
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () async {
                              HapticFeedback.selectionClick();
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const VaultAccessScreen(),
                                ),
                              );
                              ref.invalidate(vaultAccessSummaryProvider);
                              ref.invalidate(notificationsFeedProvider);
                              ref.invalidate(unreadNotificationsCountProvider);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: primary.withValues(alpha: 0.18),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.verified_user_rounded,
                                      size: 20,
                                      color: primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Medical Vault OTP Approval',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitle,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurface
                                                    .withValues(alpha: 0.85),
                                                height: 1.35,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primary,
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    child: Text(
                                      'Review',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? Colors.black
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                  ],

                  if (allItems.isNotEmpty) ...[
                    if (pendingVaultGrants.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                        child: Text(
                          'RECENT ACTIVITY',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ...allItems.map((item) => _buildNotificationTile(item)),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildNotificationTile(AppNotificationItem item) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final (icon, accent) = _styleForType(item.type, theme, isDark);

    return Dismissible(
      key: ValueKey('notif_${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: const Color(0xFFE56B6F).withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: Color(0xFFE56B6F),
        ),
      ),
      onDismissed: (_) {
        setState(() => _locallyDeletedIds.add(item.id));
        ref
            .read(notificationsRepositoryProvider)
            .deleteNotification(item.id)
            .then((_) {
              ref.invalidate(unreadNotificationsCountProvider);
            });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: item.isRead
              ? theme.colorScheme.surface
              : primary.withValues(alpha: isDark ? 0.08 : 0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: item.isRead
                ? theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.08 : 0.06,
                  )
                : primary.withValues(alpha: 0.28),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _openNotification(item),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.16 : 0.11),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 19, color: accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: item.isRead
                                      ? FontWeight.w600
                                      : FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _formatRelative(item.createdAt),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        if (item.body.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            item.body,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.38,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!item.isRead) ...[
                    const SizedBox(width: 8),
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
