import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/user_model.dart';
import '../../../../core/presentation/widgets/user_badge.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../auth/data/repository_providers.dart';
import '../../data/models/vault_access_models.dart';
import '../providers/vault_access_provider.dart';

const Color _kVaultDangerColor = Color(0xFFE56B6F);

/// Compact bottom sheet opened from the Medical Vault AppBar (`My Vault ▾`)
/// to switch cleanly between your own vault and approved family vaults.
class VaultSwitcherSheet extends ConsumerWidget {
  final VoidCallback onManageAccess;

  const VaultSwitcherSheet({super.key, required this.onManageAccess});

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onManageAccess,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => VaultSwitcherSheet(onManageAccess: onManageAccess),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final currentUser = ref.watch(currentUserProvider);
    final activeVault = ref.watch(activeVaultContextProvider);
    final summary =
        ref.watch(vaultAccessSummaryProvider).value ??
        VaultAccessSummary.empty();

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.12 : 0.08,
            ),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Switch Medical Vault',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Reports, vitals, and graphs stay completely separate for each person.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              _SwitcherOptionTile(
                name: 'My Vault',
                subtitle: currentUser?.displayName ?? 'You',
                avatarUrl: currentUser?.profilePicture,
                badgeText: 'Owner',
                badgeColor: primary,
                isSelected: activeVault == null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref.read(activeVaultContextProvider.notifier).state = null;
                  Navigator.pop(context);
                },
              ),
              ...summary.accessibleVaults.map((grant) {
                final owner = grant.owner;
                final isSelected = activeVault?.ownerUserId == grant.ownerId;
                final rel = grant.relationshipLabel?.trim();
                final title = (rel != null && rel.isNotEmpty)
                    ? '$rel (${owner?.displayName ?? 'Family'})'
                    : (owner?.displayName ?? 'Family Member');
                final subtitle = owner?.username != null
                    ? '@${owner!.username}'
                    : (grant.isEdit
                          ? 'Can view & upload reports'
                          : 'Read-only access');
                final badgeColor = grant.isEdit
                    ? (isDark
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF16A34A))
                    : (isDark
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF0284C7));

                return _SwitcherOptionTile(
                  name: title,
                  subtitle: subtitle,
                  avatarUrl: owner?.profilePicture,
                  badgeText: grant.isEdit ? 'Edit' : 'View Only',
                  badgeColor: badgeColor,
                  isSelected: isSelected,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(activeVaultContextProvider.notifier).state =
                        ActiveVaultContext.fromGrant(grant);
                    Navigator.pop(context);
                  },
                );
              }),
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
              ),
              const SizedBox(height: 8),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(context);
                    onManageAccess();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: primary.withValues(
                              alpha: isDark ? 0.14 : 0.10,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.group_add_outlined,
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
                                'Request or Share Vault Access',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Manage family permissions & OTP approvals',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (summary.pendingCount > 0) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: primary,
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              '${summary.pendingCount}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.black : Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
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
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitcherOptionTile extends StatelessWidget {
  final String name;
  final String subtitle;
  final String? avatarUrl;
  final String badgeText;
  final Color badgeColor;
  final bool isSelected;
  final VoidCallback onTap;

  const _SwitcherOptionTile({
    required this.name,
    required this.subtitle,
    this.avatarUrl,
    required this.badgeText,
    required this.badgeColor,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: isSelected
                  ? primary.withValues(alpha: isDark ? 0.14 : 0.09)
                  : theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.04 : 0.03,
                    ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? primary.withValues(alpha: 0.48)
                    : theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.08 : 0.06,
                      ),
              ),
            ),
            child: Row(
              children: [
                _VaultAvatar(name: name, imageUrl: avatarUrl, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(
                                alpha: isDark ? 0.16 : 0.11,
                              ),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              badgeText,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: badgeColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (isSelected)
                  Icon(Icons.check_circle_rounded, color: primary, size: 22)
                else
                  Icon(
                    Icons.circle_outlined,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.35,
                    ),
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Unified Family & Caregiver Medical Vault Access management screen.
/// Supports:
/// - Pending incoming requests & owner-side OTP confirmation
/// - People who can access my vault (`+ Give Access`, instant downgrade, OTP upgrade, 1-tap revoke)
/// - Vaults I can access (`+ Request`, 1-tap Open into switcher, cancel pending)
class VaultAccessScreen extends ConsumerStatefulWidget {
  const VaultAccessScreen({super.key});

  @override
  ConsumerState<VaultAccessScreen> createState() => _VaultAccessScreenState();
}

class _VaultAccessScreenState extends ConsumerState<VaultAccessScreen> {
  final Set<String> _busyGrantIds = {};

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _kVaultDangerColor : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(vaultAccessSummaryProvider);
    await ref.read(vaultAccessSummaryProvider.future);
  }

  Future<void> _openRequestSheet() async {
    final created = await _PickUserAccessSheet.show(
      context,
      mode: _AccessPickMode.requestAccess,
    );
    if (created == true && mounted) {
      ref.invalidate(vaultAccessSummaryProvider);
      _showSnack(
        'Access request sent. They can approve it securely with OTP.',
      );
    }
  }

  Future<void> _openGiveAccessSheet() async {
    final challenge = await _PickUserAccessSheet.showForDirectGrant(context);
    if (challenge == null || !mounted) return;
    ref.invalidate(vaultAccessSummaryProvider);

    if (!challenge.requiresOtp) {
      _showSnack('Access updated.');
      return;
    }

    final grantee = challenge.grant?.grantee;
    final verified = await _VaultOtpVerifySheet.show(
      context,
      grantId: challenge.grantId,
      maskedEmail: challenge.maskedEmail,
      granteeName: grantee?.displayName ?? 'Caregiver',
      granteeUsername: grantee?.username,
      permission: challenge.targetPermission,
      isUpgrade: challenge.grant?.isUpgradePending ?? false,
    );
    if (verified == true && mounted) {
      ref.invalidate(vaultAccessSummaryProvider);
      _showSnack(
        '${grantee?.displayName ?? 'Caregiver'} now has ${challenge.targetPermission == 'edit' ? 'Edit' : 'View'} access to your Medical Vault.',
      );
    }
  }

  String _maskEmailLocally(String? email) {
    final cleaned = (email ?? '').trim();
    final atIdx = cleaned.indexOf('@');
    if (atIdx <= 0 || atIdx >= cleaned.length - 1) {
      return 'your registered email';
    }
    final local = cleaned.substring(0, atIdx);
    final domain = cleaned.substring(atIdx + 1);
    final visible = local.length <= 2 ? local[0] : local.substring(0, 2);
    return '$visible***@$domain';
  }

  int _parseCooldownSeconds(String message, {int fallback = 30}) {
    final match = RegExp(r'(\d+)\s*s').firstMatch(message);
    if (match != null) {
      return int.tryParse(match.group(1) ?? '') ?? fallback;
    }
    return fallback;
  }

  Future<void> _approvePendingWithOtp(VaultAccessGrant grant) async {
    if (_busyGrantIds.contains(grant.id)) return;
    setState(() => _busyGrantIds.add(grant.id));
    try {
      String maskedEmail;
      int initialCooldown;
      bool alreadySent;
      try {
        final challenge = await ref
            .read(vaultAccessRepositoryProvider)
            .sendOtp(grant.id);
        maskedEmail = challenge.maskedEmail;
        initialCooldown = challenge.resendAfterSeconds;
        alreadySent = challenge.alreadySent;
      } on VaultAccessException catch (e) {
        // If an OTP was already sent within the resend cooldown, still open the
        // verification sheet immediately so the user can enter their code!
        if (e.statusCode == 429) {
          maskedEmail = _maskEmailLocally(ref.read(currentUserProvider)?.email);
          initialCooldown = _parseCooldownSeconds(e.message, fallback: 30);
          alreadySent = true;
        } else {
          rethrow;
        }
      }

      if (!mounted) return;
      final verified = await _VaultOtpVerifySheet.show(
        context,
        grantId: grant.id,
        maskedEmail: maskedEmail,
        granteeName: grant.grantee?.displayName ?? 'Caregiver',
        granteeUsername: grant.grantee?.username,
        permission: grant.targetPermission,
        isUpgrade: grant.isUpgradePending,
        initialCooldownSeconds: initialCooldown,
        alreadySent: alreadySent,
      );
      if (verified == true && mounted) {
        ref.invalidate(vaultAccessSummaryProvider);
        _showSnack(
          'Approved ${grant.targetPermission == 'edit' ? 'Edit' : 'View'} access for ${grant.grantee?.displayName ?? 'caregiver'}.',
        );
      }
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyGrantIds.remove(grant.id));
      }
    }
  }

  Future<void> _declinePending(VaultAccessGrant grant) async {
    if (_busyGrantIds.contains(grant.id)) return;
    setState(() => _busyGrantIds.add(grant.id));
    try {
      await ref.read(vaultAccessRepositoryProvider).declineRequest(grant.id);
      ref.invalidate(vaultAccessSummaryProvider);
      _showSnack('Request declined.');
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyGrantIds.remove(grant.id));
      }
    }
  }

  Future<void> _changePermission(
    VaultAccessGrant grant,
    String targetPermission,
  ) async {
    if (_busyGrantIds.contains(grant.id)) return;
    setState(() => _busyGrantIds.add(grant.id));
    try {
      final res = await ref
          .read(vaultAccessRepositoryProvider)
          .updatePermission(grantId: grant.id, permission: targetPermission);
      if (!mounted) return;
      if (res.requiresOtp) {
        final verified = await _VaultOtpVerifySheet.show(
          context,
          grantId: grant.id,
          maskedEmail: res.maskedEmail,
          granteeName: grant.grantee?.displayName ?? 'Caregiver',
          granteeUsername: grant.grantee?.username,
          permission: 'edit',
          isUpgrade: true,
        );
        if (verified == true && mounted) {
          ref.invalidate(vaultAccessSummaryProvider);
          _showSnack('Upgraded to Edit access.');
        }
      } else {
        ref.invalidate(vaultAccessSummaryProvider);
        _showSnack('Switched to View Only.');
      }
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyGrantIds.remove(grant.id));
      }
    }
  }

  Future<void> _confirmRevokeOrCancel(
    VaultAccessGrant grant, {
    required bool isOwnerAction,
    bool isPendingCancel = false,
  }) async {
    final targetName = isOwnerAction
        ? (grant.grantee?.displayName ?? 'this person')
        : (grant.owner?.displayName ?? 'this vault');
    final title = isPendingCancel
        ? 'Cancel request?'
        : isOwnerAction
        ? 'Revoke vault access?'
        : 'Remove shared vault?';
    final body = isPendingCancel
        ? 'Withdraw your pending Medical Vault request to $targetName.'
        : isOwnerAction
        ? '$targetName will immediately lose access to your Medical Vault.'
        : "You will no longer see $targetName's Medical Vault in your switcher.";

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: _kVaultDangerColor),
            child: Text(isPendingCancel ? 'Cancel Request' : 'Revoke'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busyGrantIds.add(grant.id));
    try {
      await ref.read(vaultAccessRepositoryProvider).revokeOrCancel(grant.id);
      if (ref.read(activeVaultContextProvider)?.grantId == grant.id) {
        ref.read(activeVaultContextProvider.notifier).state = null;
      }
      ref.invalidate(vaultAccessSummaryProvider);
      _showSnack(
        isPendingCancel
            ? 'Request cancelled.'
            : isOwnerAction
            ? 'Access revoked for $targetName.'
            : 'Removed from your vault switcher.',
      );
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyGrantIds.remove(grant.id));
      }
    }
  }

  Future<void> _renameRelationshipLabel(VaultAccessGrant grant) async {
    final controller = TextEditingController(
      text: grant.relationshipLabel ?? '',
    );
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Label for this vault'),
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.06 : 0.04,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.colorScheme.onSurface.withValues(
                alpha: isDark ? 0.14 : 0.12,
              ),
            ),
          ),
          child: TextField(
            controller: controller,
            maxLength: 32,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              counterText: '',
              hintText: 'e.g. Mom, Dad, Spouse',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;

    try {
      await ref
          .read(vaultAccessRepositoryProvider)
          .updatePermission(grantId: grant.id, relationshipLabel: result);
      ref.invalidate(vaultAccessSummaryProvider);
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    }
  }

  String _formatLastAccessed(DateTime? dt) {
    if (dt == null) return 'Not opened yet';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return 'Opened just now';
    if (diff.inMinutes < 60) return 'Opened ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Opened ${diff.inHours}h ago';
    if (diff.inDays < 7) return 'Opened ${diff.inDays}d ago';
    return 'Opened ${DateFormat('MMM d').format(dt)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final summaryAsync = ref.watch(vaultAccessSummaryProvider);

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
          'Family & Vault Access',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: RefreshIndicator(
        color: primary,
        onRefresh: _refresh,
        child: summaryAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Could not load vault access right now.',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: _refresh,
                  child: const Text('Retry'),
                ),
              ),
            ],
          ),
          data: (summary) {
            final pendingCards = [
              ...summary.pendingIncoming,
              ...summary.pendingOwnerGrants,
            ];

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
              children: [
                // 1. Pending incoming requests / unverified grants requiring OTP
                if (pendingCards.isNotEmpty) ...[
                  _SectionHeaderRow(
                    title: 'Needs Your OTP Approval',
                    count: pendingCards.length,
                    accentColor: primary,
                  ),
                  const SizedBox(height: 10),
                  ...pendingCards.map((g) => _buildPendingCard(context, g)),
                  const SizedBox(height: 22),
                ],

                // 2. Who can access MY Medical Vault
                _SectionHeaderRow(
                  title: 'Who Can Access My Vault',
                  count: summary.sharedByMe.length,
                  actionLabel: 'Give Access',
                  actionIcon: Icons.person_add_alt_1_rounded,
                  onAction: _openGiveAccessSheet,
                ),
                const SizedBox(height: 10),
                if (summary.sharedByMe.isEmpty)
                  _EmptyAccessCard(
                    icon: Icons.verified_user_outlined,
                    title: 'Only you can see your Medical Vault',
                    subtitle:
                        'Give a trusted family member View or Edit access with OTP confirmation. Revoke in 1 tap anytime.',
                    ctaLabel: 'Give Access',
                    onTap: _openGiveAccessSheet,
                  )
                else
                  ...summary.sharedByMe.map(
                    (g) => _buildSharedByMeCard(context, g),
                  ),

                const SizedBox(height: 24),

                // 3. Family vaults I can access
                _SectionHeaderRow(
                  title: 'Vaults I Can Access',
                  count: summary.accessibleVaults.length,
                  actionLabel: 'Request',
                  actionIcon: Icons.send_rounded,
                  onAction: _openRequestSheet,
                ),
                const SizedBox(height: 10),
                if (summary.accessibleVaults.isEmpty &&
                    summary.outgoingRequests.isEmpty)
                  _EmptyAccessCard(
                    icon: Icons.family_restroom_rounded,
                    title: 'Manage Mom or Dad’s reports here',
                    subtitle:
                        'Request View or Edit access to a family member’s Medical Vault. Once they approve with OTP, switch vaults from the top bar.',
                    ctaLabel: 'Request Access',
                    onTap: _openRequestSheet,
                  )
                else ...[
                  ...summary.accessibleVaults.map(
                    (g) => _buildAccessibleVaultCard(context, g),
                  ),
                  ...summary.outgoingRequests.map(
                    (g) => _buildOutgoingRequestCard(context, g),
                  ),
                ],

                const SizedBox(height: 24),

                // Calm privacy guarantee footer
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: isDark ? 0.09 : 0.07,
                      ),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Only Medical Vault reports, vitals, and biomarker trends are shared. Stories, journals, chats, and Time Capsules always remain 100% private.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPendingCard(BuildContext context, VaultAccessGrant grant) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final grantee = grant.grantee;
    final isBusy = _busyGrantIds.contains(grant.id);
    final isDirectUnverified = grant.status == 'pending_grant';
    final isUpgrade = grant.isUpgradePending;
    final permText = grant.targetPermission == 'edit'
        ? 'View & Edit'
        : 'View Only';

    final description = isDirectUnverified
        ? 'Confirm OTP on your email to activate $permText access.'
        : isUpgrade
        ? 'Requested upgrade from View Only to View & Edit access.'
        : 'Requested $permText access to your Medical Vault.';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: isDark ? 0.10 : 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: primary.withValues(alpha: 0.36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _VaultAvatar(
                name: grantee?.displayName ?? 'Member',
                imageUrl: grantee?.profilePicture,
                size: 42,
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
                            grantee?.displayName ?? 'Member',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (grantee?.isVerified == true) ...[
                          const SizedBox(width: 4),
                          UserBadge(
                            isVerified: true,
                            role: grantee!.role,
                            iconSize: 14,
                          ),
                        ],
                      ],
                    ),
                    if (grantee?.username != null)
                      Text(
                        '@${grantee!.username}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              _PermissionPill(
                label: permText,
                isEdit: grant.targetPermission == 'edit',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isBusy ? null : () => _declinePending(grant),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurfaceVariant,
                    side: BorderSide(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.16,
                      ),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Text(isDirectUnverified ? 'Cancel' : 'Decline'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: isBusy ? null : () => _approvePendingWithOtp(grant),
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: isBusy
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isDark ? Colors.black : Colors.white,
                          ),
                        )
                      : const Icon(Icons.verified_user_rounded, size: 16),
                  label: Text(
                    isDirectUnverified
                        ? 'Enter OTP to Activate'
                        : 'Verify OTP & Approve',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSharedByMeCard(BuildContext context, VaultAccessGrant grant) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final grantee = grant.grantee;
    final isBusy = _busyGrantIds.contains(grant.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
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
          _VaultAvatar(
            name: grantee?.displayName ?? 'Member',
            imageUrl: grantee?.profilePicture,
            size: 42,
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
                        grantee?.displayName ?? 'Member',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (grantee?.isVerified == true) ...[
                      const SizedBox(width: 4),
                      UserBadge(
                        isVerified: true,
                        role: grantee!.role,
                        iconSize: 13,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _PermissionPill(
                      label: grant.isEdit ? 'Edit Access' : 'View Only',
                      isEdit: grant.isEdit,
                    ),
                    Text(
                      '· ${_formatLastAccessed(grant.lastAccessedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isBusy)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onSelected: (action) {
                if (action == 'downgrade') {
                  _changePermission(grant, 'read');
                } else if (action == 'upgrade') {
                  _changePermission(grant, 'edit');
                } else if (action == 'revoke') {
                  _confirmRevokeOrCancel(grant, isOwnerAction: true);
                }
              },
              itemBuilder: (ctx) => [
                if (grant.isEdit)
                  const PopupMenuItem(
                    value: 'downgrade',
                    child: Row(
                      children: [
                        Icon(Icons.visibility_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Switch to View Only'),
                      ],
                    ),
                  )
                else
                  const PopupMenuItem(
                    value: 'upgrade',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Upgrade to Edit (OTP)'),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: 'revoke',
                  child: Row(
                    children: [
                      Icon(
                        Icons.block_rounded,
                        size: 18,
                        color: _kVaultDangerColor,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Revoke Access',
                        style: TextStyle(color: _kVaultDangerColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildAccessibleVaultCard(
    BuildContext context,
    VaultAccessGrant grant,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final owner = grant.owner;
    final rel = grant.relationshipLabel?.trim();
    final title = (rel != null && rel.isNotEmpty)
        ? '$rel · ${owner?.displayName ?? 'Family'}'
        : (owner?.displayName ?? 'Family Member');
    final isCurrentlyOpen =
        ref.watch(activeVaultContextProvider)?.ownerUserId == grant.ownerId;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isCurrentlyOpen
              ? primary.withValues(alpha: 0.45)
              : theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.10 : 0.08,
                ),
        ),
      ),
      child: Row(
        children: [
          _VaultAvatar(
            name: owner?.displayName ?? 'Family',
            imageUrl: owner?.profilePicture,
            size: 42,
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
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                _PermissionPill(
                  label: grant.isEdit ? 'Edit Access' : 'View Only',
                  isEdit: grant.isEdit,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              ref.read(activeVaultContextProvider.notifier).state =
                  ActiveVaultContext.fromGrant(grant);
              Navigator.pop(context);
            },
            style: FilledButton.styleFrom(
              backgroundColor: primary.withValues(alpha: isDark ? 0.16 : 0.12),
              foregroundColor: primary,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(100),
              ),
            ),
            child: Text(
              isCurrentlyOpen ? 'Viewing' : 'Open',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert_rounded,
              size: 19,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onSelected: (action) {
              if (action == 'label') {
                _renameRelationshipLabel(grant);
              } else if (action == 'leave') {
                _confirmRevokeOrCancel(grant, isOwnerAction: false);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'label',
                child: Row(
                  children: [
                    Icon(Icons.label_outline_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('Set label (Mom, Dad…)'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'leave',
                child: Row(
                  children: [
                    Icon(
                      Icons.logout_rounded,
                      size: 18,
                      color: _kVaultDangerColor,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Remove Access',
                      style: TextStyle(color: _kVaultDangerColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOutgoingRequestCard(
    BuildContext context,
    VaultAccessGrant grant,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final owner = grant.owner;
    final isBusy = _busyGrantIds.contains(grant.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(
            alpha: isDark ? 0.08 : 0.07,
          ),
        ),
      ),
      child: Row(
        children: [
          _VaultAvatar(
            name: owner?.displayName ?? 'Family',
            imageUrl: owner?.profilePicture,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  owner?.displayName ?? 'Family Member',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Waiting for OTP approval · ${grant.isEdit ? 'Edit' : 'View Only'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: isBusy
                ? null
                : () => _confirmRevokeOrCancel(
                    grant,
                    isOwnerAction: false,
                    isPendingCancel: true,
                  ),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}

enum _AccessPickMode { requestAccess, giveAccess }

/// Bottom sheet to search a family member by name/@username, pick View or Edit access,
/// and optionally add a friendly label (Mom, Dad, Spouse…).
class _PickUserAccessSheet extends ConsumerStatefulWidget {
  final _AccessPickMode mode;

  const _PickUserAccessSheet({required this.mode});

  static Future<bool?> show(
    BuildContext context, {
    required _AccessPickMode mode,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PickUserAccessSheet(mode: mode),
    );
  }

  static Future<VaultOtpChallenge?> showForDirectGrant(BuildContext context) {
    return showModalBottomSheet<VaultOtpChallenge>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PickUserAccessSheet(
        mode: _AccessPickMode.giveAccess,
      ),
    );
  }

  @override
  ConsumerState<_PickUserAccessSheet> createState() =>
      _PickUserAccessSheetState();
}

class _PickUserAccessSheetState extends ConsumerState<_PickUserAccessSheet> {
  static const List<String> _kQuickLabels = [
    'Mom',
    'Dad',
    'Spouse',
    'Sibling',
    'Child',
  ];

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();
  Timer? _debounce;

  List<UserModel> _results = [];
  bool _searching = false;
  UserModel? _selectedUser;
  String _permission = 'edit';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    final q = raw.trim().replaceFirst(RegExp(r'^@+'), '');
    if (q.length < 2) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final myId = ref.read(currentUserProvider)?.userId;
        final users = await ref.read(userRepositoryProvider).searchUsers(q);
        if (!mounted) return;
        setState(() {
          _results = users.where((u) => u.userId != myId).toList();
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _submit() async {
    final target = _selectedUser;
    if (target == null || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final repo = ref.read(vaultAccessRepositoryProvider);
    final label = _labelController.text.trim();
    try {
      if (widget.mode == _AccessPickMode.requestAccess) {
        await repo.requestAccess(
          ownerUserId: target.userId,
          permission: _permission,
          relationshipLabel: label.isNotEmpty ? label : null,
        );
        if (mounted) Navigator.pop(context, true);
      } else {
        final challenge = await repo.initiateDirectGrant(
          granteeUserId: target.userId,
          permission: _permission,
          relationshipLabel: label.isNotEmpty ? label : null,
        );
        if (mounted) Navigator.pop(context, challenge);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.12 : 0.09,
    );
    final fieldFill = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.06 : 0.04,
    );
    final isRequest = widget.mode == _AccessPickMode.requestAccess;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxHeight = (screenHeight - viewInsets.bottom - 24).clamp(
      260.0,
      screenHeight * 0.84,
    );
    final hasQuery = _searchController.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: hairline)),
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
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
                // Pinned header row
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isRequest
                              ? 'Request Vault Access'
                              : 'Give Vault Access',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 21,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isRequest
                              ? 'Search your family member by name or @username. They will get a push notification and confirm with OTP on their own phone.'
                              : 'Pick someone you trust to share your Medical Vault. You will verify with an OTP on your email.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_selectedUser == null) ...[
                          // Clean self-contained pill search bar (immune to global InputDecorationTheme)
                          Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: fieldFill,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: hasQuery
                                    ? primary.withValues(alpha: 0.48)
                                    : hairline,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                  color: hasQuery
                                      ? primary
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    autofocus: true,
                                    textInputAction: TextInputAction.search,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Search name or @username…',
                                      hintStyle: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant
                                                .withValues(alpha: 0.7),
                                          ),
                                      isDense: true,
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    onChanged: _onQueryChanged,
                                  ),
                                ),
                                if (_searching)
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: primary,
                                    ),
                                  )
                                else if (hasQuery)
                                  GestureDetector(
                                    onTap: () {
                                      _searchController.clear();
                                      _onQueryChanged('');
                                    },
                                    child: Icon(
                                      Icons.cancel_rounded,
                                      size: 18,
                                      color: theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.65),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (_searchController.text.trim().length < 2)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 28,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: isDark ? 0.03 : 0.02,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: hairline.withValues(alpha: 0.7),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: primary.withValues(
                                        alpha: isDark ? 0.14 : 0.10,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.person_search_rounded,
                                      size: 20,
                                      color: primary,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Find your family member',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Type at least 2 letters of their name or @username to select them.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (!_searching && _results.isEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 26,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: isDark ? 0.03 : 0.02,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: hairline.withValues(alpha: 0.7),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 26,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No matching account found',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Make sure they have signed in to Healing Milestones.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Column(
                              children: _results.take(8).map((u) {
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: fieldFill,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: hairline.withValues(alpha: 0.8),
                                    ),
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        FocusScope.of(context).unfocus();
                                        setState(() {
                                          _selectedUser = u;
                                          _error = null;
                                        });
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            _VaultAvatar(
                                              name: u.displayName,
                                              imageUrl: u.profilePicture,
                                              size: 40,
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
                                                          u.displayName,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: theme
                                                              .textTheme
                                                              .bodyMedium
                                                              ?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                        ),
                                                      ),
                                                      if (u.isVerified) ...[
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        UserBadge(
                                                          isVerified: true,
                                                          role: u.role,
                                                          iconSize: 14,
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  if (u.username != null &&
                                                      u.username!.isNotEmpty)
                                                    Text(
                                                      '@${u.username}',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 11,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: primary.withValues(
                                                  alpha: isDark ? 0.16 : 0.11,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(100),
                                              ),
                                              child: Text(
                                                'Select',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: primary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                        ] else ...[
                          // Selected user summary pill card
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: primary.withValues(
                                alpha: isDark ? 0.10 : 0.06,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: primary.withValues(alpha: 0.34),
                              ),
                            ),
                            child: Row(
                              children: [
                                _VaultAvatar(
                                  name: _selectedUser!.displayName,
                                  imageUrl: _selectedUser!.profilePicture,
                                  size: 42,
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
                                              _selectedUser!.displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          if (_selectedUser!.isVerified) ...[
                                            const SizedBox(width: 4),
                                            UserBadge(
                                              isVerified: true,
                                              role: _selectedUser!.role,
                                              iconSize: 14,
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (_selectedUser!.username != null)
                                        Text(
                                          '@${_selectedUser!.username}',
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
                                OutlinedButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => setState(
                                          () => _selectedUser = null,
                                        ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor:
                                        theme.colorScheme.onSurface,
                                    side: BorderSide(color: hairline),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                  ),
                                  child: const Text(
                                    'Change',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'ACCESS LEVEL',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _PermissionChoiceCard(
                                  title: 'View Only',
                                  subtitle:
                                      'See reports, vitals & trends only.',
                                  icon: Icons.visibility_outlined,
                                  selected: _permission == 'read',
                                  onTap: () =>
                                      setState(() => _permission = 'read'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _PermissionChoiceCard(
                                  title: 'View & Edit',
                                  subtitle:
                                      'Upload reports, log vitals & share.',
                                  icon: Icons.edit_note_rounded,
                                  selected: _permission == 'edit',
                                  onTap: () =>
                                      setState(() => _permission = 'edit'),
                                ),
                              ),
                            ],
                          ),
                          if (isRequest) ...[
                            const SizedBox(height: 18),
                            Text(
                              'VAULT LABEL (OPTIONAL)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _kQuickLabels.map((lbl) {
                                final selected =
                                    _labelController.text
                                        .trim()
                                        .toLowerCase() ==
                                    lbl.toLowerCase();
                                return InkWell(
                                  borderRadius: BorderRadius.circular(100),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _labelController.text = selected
                                          ? ''
                                          : lbl;
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? primary.withValues(
                                              alpha: isDark ? 0.18 : 0.13,
                                            )
                                          : fieldFill,
                                      borderRadius: BorderRadius.circular(100),
                                      border: Border.all(
                                        color: selected
                                            ? primary.withValues(alpha: 0.65)
                                            : hairline,
                                      ),
                                    ),
                                    child: Text(
                                      lbl,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: selected
                                                ? primary
                                                : theme.colorScheme.onSurface,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              height: 46,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                color: fieldFill,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: hairline),
                              ),
                              alignment: Alignment.center,
                              child: TextField(
                                controller: _labelController,
                                maxLength: 32,
                                textCapitalization: TextCapitalization.words,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                                decoration: InputDecoration(
                                  counterText: '',
                                  hintText: 'Or type custom label (e.g. Mom)',
                                  hintStyle: theme.textTheme.bodyMedium
                                      ?.copyWith(
                                        color: theme
                                            .colorScheme
                                            .onSurfaceVariant
                                            .withValues(alpha: 0.7),
                                      ),
                                  isDense: true,
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: _kVaultDangerColor.withValues(
                                  alpha: isDark ? 0.14 : 0.09,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _kVaultDangerColor.withValues(
                                    alpha: 0.32,
                                  ),
                                ),
                              ),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: _kVaultDangerColor,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: FilledButton(
                              onPressed: _submitting ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: primary,
                                foregroundColor: isDark
                                    ? Colors.black
                                    : Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(100),
                                ),
                              ),
                              child: _submitting
                                  ? SizedBox(
                                      width: 19,
                                      height: 19,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: isDark
                                            ? Colors.black
                                            : Colors.white,
                                      ),
                                    )
                                  : Text(
                                      isRequest
                                          ? 'Send Access Request'
                                          : 'Send OTP & Continue',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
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
          ),
        ),
      ),
    );
  }
}

/// Anti-scam owner-side 6-digit OTP verification sheet.
class _VaultOtpVerifySheet extends ConsumerStatefulWidget {
  final String grantId;
  final String maskedEmail;
  final String granteeName;
  final String? granteeUsername;
  final String permission;
  final bool isUpgrade;
  final int initialCooldownSeconds;
  final bool alreadySent;

  const _VaultOtpVerifySheet({
    required this.grantId,
    required this.maskedEmail,
    required this.granteeName,
    this.granteeUsername,
    required this.permission,
    this.isUpgrade = false,
    this.initialCooldownSeconds = 30,
    this.alreadySent = false,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String grantId,
    required String maskedEmail,
    required String granteeName,
    String? granteeUsername,
    required String permission,
    bool isUpgrade = false,
    int initialCooldownSeconds = 30,
    bool alreadySent = false,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VaultOtpVerifySheet(
        grantId: grantId,
        maskedEmail: maskedEmail,
        granteeName: granteeName,
        granteeUsername: granteeUsername,
        permission: permission,
        isUpgrade: isUpgrade,
        initialCooldownSeconds: initialCooldownSeconds,
        alreadySent: alreadySent,
      ),
    );
  }

  @override
  ConsumerState<_VaultOtpVerifySheet> createState() =>
      _VaultOtpVerifySheetState();
}

class _VaultOtpVerifySheetState extends ConsumerState<_VaultOtpVerifySheet> {
  final TextEditingController _otpController = TextEditingController();
  Timer? _cooldownTimer;
  int _resendSeconds = 0;
  bool _verifying = false;
  bool _resending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCooldown(widget.initialCooldownSeconds, true);
  }

  void _startCooldown([int seconds = 30, bool fromInit = false]) {
    _cooldownTimer?.cancel();
    final clamped = seconds < 0 ? 0 : seconds;
    if (fromInit) {
      _resendSeconds = clamped;
    } else if (mounted) {
      setState(() => _resendSeconds = clamped);
    }
    if (clamped == 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _otpController.text.replaceAll(RegExp(r'\D'), '');
    if (code.length < 6) {
      setState(() => _error = 'Enter the 6-digit verification code.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });

    try {
      await ref
          .read(vaultAccessRepositoryProvider)
          .verifyOtp(grantId: widget.grantId, otp: code);
      HapticFeedback.heavyImpact();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      HapticFeedback.lightImpact();
      if (mounted) {
        setState(() {
          _error = e.toString();
          _verifying = false;
        });
      }
    }
  }

  Future<void> _resend() async {
    if (_resendSeconds > 0 || _resending) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      final challenge = await ref
          .read(vaultAccessRepositoryProvider)
          .sendOtp(widget.grantId, forceResend: true);
      if (mounted) {
        _startCooldown(challenge.resendAfterSeconds);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fresh code sent to ${widget.maskedEmail}'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on VaultAccessException catch (e) {
      if (mounted) {
        if (e.statusCode == 429) {
          final match = RegExp(r'(\d+)\s*s').firstMatch(e.message);
          final wait = int.tryParse(match?.group(1) ?? '') ?? 15;
          _startCooldown(wait);
        }
        setState(() => _error = e.message);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.12 : 0.09,
    );
    final permLabel = widget.permission == 'edit' ? 'View & Edit' : 'View Only';
    final handle = widget.granteeUsername != null
        ? ' (@${widget.granteeUsername})'
        : '';
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final otpDigits = _otpController.text.replaceAll(RegExp(r'\D'), '');

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: hairline)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.20,
                      ),
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.verified_user_rounded,
                        color: primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isUpgrade
                                ? 'Confirm Edit Access Upgrade'
                                : 'Verify Vault Access with OTP',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          Text(
                            widget.alreadySent
                                ? 'Enter the code already sent to ${widget.maskedEmail}'
                                : 'Code sent to ${widget.maskedEmail}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _verifying
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Anti-scam warning banner
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: _kVaultDangerColor.withValues(
                      alpha: isDark ? 0.12 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _kVaultDangerColor.withValues(alpha: 0.30),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        color: _kVaultDangerColor,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Never read or share this OTP over a call or message. Only enter it if you personally trust ${widget.granteeName}$handle with $permLabel access to your Medical Vault.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.90,
                            ),
                            height: 1.42,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // 6 crisp individual OTP digit cells driven by a single seamless TextField
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(6, (idx) {
                        final char = idx < otpDigits.length
                            ? otpDigits[idx]
                            : '';
                        final isActive =
                            idx == otpDigits.length.clamp(0, 5) &&
                            otpDigits.length < 6;
                        return Expanded(
                          child: Container(
                            height: 54,
                            margin: EdgeInsets.only(right: idx < 5 ? 8 : 0),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.06 : 0.04,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: char.isNotEmpty || isActive
                                    ? primary.withValues(
                                        alpha: isActive ? 0.85 : 0.50,
                                      )
                                    : hairline,
                                width: isActive ? 1.5 : 1.0,
                              ),
                            ),
                            child: Text(
                              char,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 22,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0.0,
                        child: TextField(
                          controller: _otpController,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          showCursor: false,
                          enableInteractiveSelection: false,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            counterText: '',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (v) {
                            setState(() {
                              if (_error != null) _error = null;
                            });
                            if (v.length == 6 && !_verifying) {
                              _verify();
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _kVaultDangerColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: (_resendSeconds > 0 || _resending)
                        ? null
                        : _resend,
                    child: Text(
                      _resending
                          ? 'Sending…'
                          : _resendSeconds > 0
                          ? 'Resend code in ${_resendSeconds}s'
                          : 'Resend verification code',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: _verifying ? null : _verify,
                    style: FilledButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                    child: _verifying
                        ? SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: isDark ? Colors.black : Colors.white,
                            ),
                          )
                        : const Text(
                            'Confirm & Approve',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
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
}

class _SectionHeaderRow extends StatelessWidget {
  final String title;
  final int count;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final Color? accentColor;

  const _SectionHeaderRow({
    required this.title,
    required this.count,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = accentColor ?? theme.colorScheme.primary;

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onAction!();
            },
            borderRadius: BorderRadius.circular(100),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (actionIcon != null) ...[
                    Icon(actionIcon, size: 14, color: primary),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    actionLabel!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _EmptyAccessCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final VoidCallback onTap;

  const _EmptyAccessCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(
            alpha: isDark ? 0.09 : 0.07,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.14 : 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.42,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: primary,
              side: BorderSide(color: primary.withValues(alpha: 0.42)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(100),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              ctaLabel,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionPill extends StatelessWidget {
  final String label;
  final bool isEdit;

  const _PermissionPill({required this.label, required this.isEdit});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isEdit
        ? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A))
        : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.10),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _PermissionChoiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PermissionChoiceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: selected
                ? primary.withValues(alpha: isDark ? 0.14 : 0.09)
                : theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? 0.05 : 0.03,
                  ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? primary.withValues(alpha: 0.62)
                  : theme.colorScheme.onSurface.withValues(
                      alpha: isDark ? 0.11 : 0.08,
                    ),
              width: selected ? 1.3 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: (selected
                              ? primary
                              : theme.colorScheme.onSurfaceVariant)
                          .withValues(alpha: isDark ? 0.16 : 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 17,
                      color: selected
                          ? primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    size: 19,
                    color: selected
                        ? primary
                        : theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.35,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.35,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VaultAvatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final double size;

  const _VaultAvatar({
    required this.name,
    this.imageUrl,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final cleanUrl = imageUrl?.trim();
    final hasImg =
        cleanUrl != null &&
        cleanUrl.isNotEmpty &&
        (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://'));
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';

    return CircleAvatar(
      radius: size / 2,
      backgroundColor: primary.withValues(alpha: 0.16),
      backgroundImage: hasImg ? NetworkImage(cleanUrl) : null,
      child: !hasImg
          ? Text(
              initial,
              style: TextStyle(
                color: primary,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.40,
              ),
            )
          : null,
    );
  }
}
