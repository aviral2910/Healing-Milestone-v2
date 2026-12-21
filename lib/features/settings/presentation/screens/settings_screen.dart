import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../period_cycle/presentation/providers/period_cycle_provider.dart';
import '../../../period_cycle/presentation/screens/period_cycle_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';
import 'package:healing_milestones/core/presentation/widgets/logout_button.dart';
import 'package:healing_milestones/core/router/app_routes.dart';

import 'package:healing_milestones/features/milestone/presentation/providers/draft_settings_provider.dart';
import 'package:healing_milestones/shared/widgets/app_loader.dart';

enum MenuContext { home, profile }

class SettingsScreen extends ConsumerWidget {
  final MenuContext menuContext;

  const SettingsScreen({Key? key, required this.menuContext}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surface;
    final user = ref.watch(currentUserProvider);
    final periodEnabled = ref.watch(periodCycleEnabledProvider);
    final autoSaveEnabled = ref.watch(draftAutoSaveProvider);

    final List<Widget> sections = [];

    // Sleek Theme-Native Account Header Card
    if (user != null) {
      final displayName = user.displayName.trim().isNotEmpty
          ? user.displayName.trim()
          : 'Healing Member';
      final subtitleLine =
          (user.username != null && user.username!.trim().isNotEmpty)
              ? '@${user.username!.trim()}'
              : user.email;
      final avatarUrl = user.profilePicture;
      sections.add(
        Container(
          margin: const EdgeInsets.only(bottom: 22),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                primary.withValues(alpha: 0.14),
                surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: primary.withValues(alpha: 0.28),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primary.withValues(alpha: 0.16),
                  border: Border.all(
                    color: primary.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                  image: (avatarUrl != null && avatarUrl.isNotEmpty)
                      ? DecorationImage(
                          image: NetworkImage(avatarUrl),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: (avatarUrl == null || avatarUrl.isEmpty)
                    ? Center(
                        child: Text(
                          displayName[0].toUpperCase(),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: primary,
                            fontSize: 20,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (menuContext == MenuContext.home)
                TextButton(
                  onPressed: () => context.push(AppRoutes.editProfile),
                  style: TextButton.styleFrom(
                    foregroundColor: primary,
                    backgroundColor: primary.withValues(alpha: 0.12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text(
                    'Edit',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (menuContext == MenuContext.home) {
      sections.addAll([
        _buildSectionGroup(
          context,
          title: 'PREFERENCES',
          items: [
            _SettingsRowData(
              icon: Icons.notifications_outlined,
              title: 'Notifications',
              subtitle: 'Push alerts for QR tags, orders & activity',
              onTap: () => context.push(AppRoutes.notificationSettings),
            ),
            _SettingsRowData(
              icon: Icons.palette_outlined,
              title: 'Theme & Appearance',
              subtitle: 'Customize your visual palette',
              onTap: () => context.push(AppRoutes.themeSelection),
            ),
            _SettingsRowData(
              icon: Icons.text_format_rounded,
              title: 'Text & Accessibility',
              subtitle: 'Reading mode, font size & contrast',
              onTap: () => context.push(AppRoutes.accessibilitySettings),
            ),
          ],
        ),
        if (user != null)
          _buildSectionGroup(
            context,
            title: 'WELLNESS',
            items: [
              _SettingsRowData(
                icon: Icons.calendar_month_rounded,
                title: 'Period Cycle Tracker',
                subtitle: periodEnabled
                    ? 'Enabled in Medical Vault · Tap to open'
                    : 'Private cycle tracking in Medical Vault',
                onTap: () {
                  if (periodEnabled) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PeriodCycleScreen(),
                      ),
                    );
                  } else {
                    ref
                        .read(periodCycleEnabledProvider.notifier)
                        .setEnabled(true);
                  }
                },
                trailing: Switch.adaptive(
                  value: periodEnabled,
                  activeTrackColor: primary,
                  onChanged: (val) {
                    ref
                        .read(periodCycleEnabledProvider.notifier)
                        .setEnabled(val);
                  },
                ),
              ),
            ],
          ),
        _buildSectionGroup(
          context,
          title: 'SUPPORT',
          items: [
            _SettingsRowData(
              icon: Icons.support_agent_rounded,
              title: 'Help & Support Center',
              subtitle: 'FAQs, WhatsApp support & order help',
              onTap: () => context.push(AppRoutes.help),
            ),
            _SettingsRowData(
              icon: Icons.bug_report_outlined,
              title: 'Report a Bug',
              subtitle: 'Share glitches or issues you noticed',
              onTap: () => _showReportBugSheet(context, ref),
            ),
          ],
        ),
        _buildSectionGroup(
          context,
          title: 'LEGAL & POLICIES',
          items: [
            _SettingsRowData(
              icon: Icons.receipt_long_outlined,
              title: 'Refund & Shipping Policy',
              subtitle: 'Sticker delivery, cancellations & refunds',
              mutedIcon: true,
              onTap: () => context.push(AppRoutes.refund),
            ),
            _SettingsRowData(
              icon: Icons.privacy_tip_outlined,
              title: 'Privacy Policy',
              subtitle: 'How we protect your personal data',
              mutedIcon: true,
              onTap: () => context.push(AppRoutes.privacy),
            ),
            _SettingsRowData(
              icon: Icons.gavel_rounded,
              title: 'Terms of Service',
              subtitle: 'Platform rules and terms of use',
              mutedIcon: true,
              onTap: () => context.push(AppRoutes.terms),
            ),
          ],
        ),
        if (!kReleaseMode)
          _buildSectionGroup(
            context,
            title: 'DEVELOPER',
            items: [
              _SettingsRowData(
                icon: Icons.developer_mode_outlined,
                title: 'UAT Mode',
                subtitle: 'Testing features and sample data',
                mutedIcon: true,
                onTap: () => context.push(AppRoutes.uat),
              ),
            ],
          ),
        _buildSectionGroup(
          context,
          title: 'ACCOUNT',
          items: [
            if (user != null)
              _SettingsRowData(
                icon: Icons.logout_rounded,
                title: 'Logout',
                subtitle: 'Sign out of your account securely',
                isDestructive: true,
                onTap: () => LogoutButton.showLogoutDialog(context, ref),
              )
            else
              _SettingsRowData(
                icon: Icons.login_rounded,
                title: 'Sign In',
                subtitle: 'Log in to access your profile & tags',
                onTap: () => context.push(AppRoutes.login),
              ),
          ],
        ),
      ]);
    } else if (menuContext == MenuContext.profile) {
      sections.addAll([
        _buildSectionGroup(
          context,
          title: 'PROFILE & CONTENT',
          items: [
            _SettingsRowData(
              icon: Icons.edit_outlined,
              title: 'Edit Profile',
              subtitle: 'Update your name, bio & photo',
              onTap: () => context.push(AppRoutes.editProfile),
            ),
            _SettingsRowData(
              icon: Icons.drafts_outlined,
              title: 'My Drafts',
              subtitle: 'Manage your saved story drafts',
              onTap: () => context.push(AppRoutes.drafts),
            ),
            _SettingsRowData(
              icon: Icons.save_outlined,
              title: 'Auto-Save Drafts',
              subtitle: 'Automatically save while writing posts',
              onTap: () {
                ref
                    .read(draftAutoSaveProvider.notifier)
                    .toggleAutoSave(!autoSaveEnabled);
              },
              trailing: Switch.adaptive(
                value: autoSaveEnabled,
                activeTrackColor: primary,
                onChanged: (val) {
                  ref.read(draftAutoSaveProvider.notifier).toggleAutoSave(val);
                },
              ),
            ),
          ],
        ),
        _buildSectionGroup(
          context,
          title: 'PREFERENCES & WELLNESS',
          items: [
            _SettingsRowData(
              icon: Icons.notifications_outlined,
              title: 'Notifications',
              subtitle: 'Customize push alerts for QR tags & activity',
              onTap: () => context.push(AppRoutes.notificationSettings),
            ),
            _SettingsRowData(
              icon: Icons.calendar_month_rounded,
              title: 'Period Cycle Tracker',
              subtitle: periodEnabled
                  ? 'Enabled in Medical Vault · Tap to open'
                  : 'Private cycle tracking in Medical Vault',
              onTap: () {
                if (periodEnabled) {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PeriodCycleScreen(),
                    ),
                  );
                } else {
                  ref
                      .read(periodCycleEnabledProvider.notifier)
                      .setEnabled(true);
                }
              },
              trailing: Switch.adaptive(
                value: periodEnabled,
                activeTrackColor: primary,
                onChanged: (val) {
                  ref
                      .read(periodCycleEnabledProvider.notifier)
                      .setEnabled(val);
                },
              ),
            ),
          ],
        ),
        _buildSectionGroup(
          context,
          title: 'ACCOUNT',
          items: [
            _SettingsRowData(
              icon: Icons.logout_rounded,
              title: 'Logout',
              subtitle: 'Sign out of your account securely',
              mutedIcon: true,
              onTap: () => LogoutButton.showLogoutDialog(context, ref),
            ),
            _SettingsRowData(
              icon: Icons.delete_forever_rounded,
              title: 'Delete Account',
              subtitle: 'Permanently remove your account and data',
              isDestructive: true,
              onTap: () => _showDeleteAccountDialog(context, ref),
            ),
          ],
        ),
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          menuContext == MenuContext.home ? 'Settings' : 'Profile Settings',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: sections,
      ),
    );
  }

  Widget _buildSectionGroup(
    BuildContext context, {
    required String title,
    required List<_SettingsRowData> items,
  }) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
                fontSize: 11,
                color: primary.withValues(alpha: 0.78),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: theme.dividerColor,
                width: 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  _buildGroupRow(context, items[i]),
                  if (i < items.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 68,
                      endIndent: 16,
                      color: theme.dividerColor.withValues(alpha: 0.6),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupRow(BuildContext context, _SettingsRowData item) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final secondary = theme.colorScheme.secondary;
    final iconColor = item.isDestructive
        ? Colors.redAccent
        : item.mutedIcon
            ? secondary
            : primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: iconColor.withValues(alpha: 0.22),
                    width: 1,
                  ),
                ),
                child: Icon(item.icon, color: iconColor, size: 19),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: item.isDestructive
                            ? Colors.redAccent
                            : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              item.trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: secondary.withValues(alpha: 0.6),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeleteAccountDialog(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: theme.dividerColor,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => const SizedBox(),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curvedAnimation = CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
        return ScaleTransition(
          scale: curvedAnimation,
          child: FadeTransition(
            opacity: animation,
            child: AlertDialog(
              backgroundColor: theme.colorScheme.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 24,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.5), width: 1),
              ),
              title: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.error.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.warning_rounded, color: theme.colorScheme.error, size: 36),
                  ),
                  const SizedBox(height: 20),
                  Text('Delete Account', style: theme.textTheme.headlineLarge?.copyWith(fontSize: 24)),
                ],
              ),
              content: Text(
                'Are you sure you want to permanently delete your account?\n\nThis action cannot be undone. All your stories, comments, bookmarks, and chats will be lost forever.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.5),
              ),
              actionsPadding: const EdgeInsets.all(24),
              actions: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        final navContext = Navigator.of(context);
                        final scaffoldMessenger = ScaffoldMessenger.of(context);
                        
                        // Show a loading indicator
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (context) => const Center(child: const AppLoader()),
                        );
                        
                        try {
                          await ref.read(authProvider.notifier).deleteAccount();
                          // Pop loading indicator
                          navContext.pop();
                          // Pop dialog
                          navContext.pop();
                          
                          context.go(AppRoutes.home);
                        } catch (e) {
                          // Pop loading indicator
                          navContext.pop();
                          // Pop dialog
                          navContext.pop();
                          
String errorMessage = e.toString();
                          if (errorMessage.contains('requires-recent-login')) {
                            final fbUser = FirebaseAuth.instance.currentUser;
                            if (fbUser != null) {
                              bool isGoogle = false;
                              bool isPhone = false;
                              for (final providerInfo in fbUser.providerData) {
                                if (providerInfo.providerId == 'google.com') isGoogle = true;
                                if (providerInfo.providerId == 'phone') isPhone = true;
                              }
                              
                              if (isGoogle) {
                                try {
                                  await ref.read(authProvider.notifier).reauthenticateWithGoogle();
                                  await ref.read(authProvider.notifier).deleteAccount();
                                  if (context.mounted) context.go(AppRoutes.home);
                                  return;
                                } catch (reAuthErr) {
                                  errorMessage = 'Google Re-authentication failed. Please log out and log back in.';
                                }
                              } else if (isPhone) {
                                if (context.mounted) {
                                  _showPhoneReauthDialog(context, ref, fbUser.phoneNumber ?? '');
                                  return;
                                }
                              } else {
                                errorMessage = 'For security reasons, you must log out and log back in before deleting your account.';
                                await ref.read(authProvider.notifier).signOut();
                                if (context.mounted) context.go(AppRoutes.home);
                              }
                            }
                          }
                          
                          if (context.mounted) {
                            scaffoldMessenger.showSnackBar(
                              SnackBar(
                                content: Text(errorMessage, style: const TextStyle(color: Colors.white)),
                                backgroundColor: theme.colorScheme.error,
                                duration: const Duration(seconds: 5),
                              ),
                            );
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        backgroundColor: theme.colorScheme.error,
                        foregroundColor: theme.colorScheme.onError,
                        elevation: 0,
                      ),
                      child: const Text('Yes, delete my account'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                      child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showPhoneReauthDialog(BuildContext context, WidgetRef ref, String phoneNumber) {
    final theme = Theme.of(context);
    final otpController = TextEditingController();
    bool isLoading = false;
    bool codeSent = false;
    String error = '';
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: theme.colorScheme.surface,
              title: const Text('Verify Identity'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('For security, please verify your phone number ($phoneNumber) to delete your account.'),
                  const SizedBox(height: 16),
                  if (error.isNotEmpty)
                    Text(error, style: TextStyle(color: theme.colorScheme.error)),
                  const SizedBox(height: 16),
                  if (!codeSent)
                    ElevatedButton(
                      onPressed: isLoading ? null : () async {
                        setState(() { isLoading = true; error = ''; });
                        try {
                          await ref.read(authProvider.notifier).verifyPhoneNumber(phoneNumber, onCodeSent: () {});
                          setState(() { isLoading = false; codeSent = true; });
                        } catch (e) {
                          setState(() { isLoading = false; error = 'Failed to send SMS code.'; });
                        }
                      },
                      child: isLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Send SMS Code'),
                    )
                  else
                    TextField(
                      controller: otpController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '6-digit OTP',
                        border: OutlineInputBorder(),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                if (codeSent)
                  ElevatedButton(
                    onPressed: isLoading ? null : () async {
                      if (otpController.text.length != 6) {
                        setState(() => error = 'Enter a valid 6-digit OTP');
                        return;
                      }
                      setState(() { isLoading = true; error = ''; });
                      try {
                        await ref.read(authProvider.notifier).reauthenticateWithPhoneCredential(otpController.text);
                        await ref.read(authProvider.notifier).deleteAccount();
                        if (context.mounted) {
                          Navigator.pop(context); // close dialog
                          context.go(AppRoutes.home);
                        }
                      } catch (e) {
                        setState(() { isLoading = false; error = 'Incorrect OTP or verification failed.'; });
                      }
                    },
                    child: isLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Verify & Delete'),
                  ),
              ],
            );
          }
        );
      }
    );
  }

  void _showReportBugSheet(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final authUser = FirebaseAuth.instance.currentUser;
    if (authUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in first to submit a bug report.')),
      );
      return;
    }

    const categories = [
      'Stories / Audio',
      'Milestones',
      'Biomarkers',
      'UI / Display',
      'Crash / Freeze',
      'Other',
    ];

    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    String selectedCategory = categories.first;
    bool isSubmitting = false;
    String errorMessage = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.bug_report_outlined, color: theme.colorScheme.primary),
                        const SizedBox(width: 10),
                        Text(
                          'Report a Bug',
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: isSubmitting ? null : () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Let us know what went wrong so we can fix it.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((category) {
                        final isSelected = selectedCategory == category;
                        return ChoiceChip(
                          label: Text(category),
                          selected: isSelected,
                          onSelected: isSubmitting
                              ? null
                              : (_) => setState(() => selectedCategory = category),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleController,
                      enabled: !isSubmitting,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Short summary (optional)',
                        hintText: 'e.g. Audio paused when switching tabs',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descriptionController,
                      enabled: !isSubmitting,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'What happened?',
                        hintText: 'Describe the issue and steps to reproduce...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (errorMessage.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorMessage,
                        style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final description = descriptionController.text.trim();
                              if (description.isEmpty) {
                                setState(() => errorMessage = 'Please describe the bug before submitting.');
                                return;
                              }
                              setState(() {
                                isSubmitting = true;
                                errorMessage = '';
                              });
                              try {
                                final currentUser = ref.read(currentUserProvider);
                                await FirebaseFirestore.instance.collection('reports').add({
                                  'type': 'bug',
                                  'category': selectedCategory,
                                  'title': titleController.text.trim(),
                                  'description': description,
                                  'senderId': authUser.uid,
                                  'senderEmail': authUser.email,
                                  'username': currentUser?.username,
                                  'platform': theme.platform.name,
                                  'status': 'open',
                                  'createdAt': FieldValue.serverTimestamp(),
                                });
                                if (sheetContext.mounted) {
                                  Navigator.pop(sheetContext);
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Bug report submitted. Thank you!')),
                                  );
                                }
                              } catch (e) {
                                setState(() {
                                  isSubmitting = false;
                                  errorMessage = 'Could not submit bug report. Please try again.';
                                });
                              }
                            },
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Submit Bug Report', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      titleController.dispose();
      descriptionController.dispose();
    });
  }
}

class _SettingsRowData {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool isDestructive;
  final bool mutedIcon;
  final Widget? trailing;

  const _SettingsRowData({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.isDestructive = false,
    this.mutedIcon = false,
    this.trailing,
  });
}
