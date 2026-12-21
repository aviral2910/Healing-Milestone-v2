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
    final user = ref.watch(currentUserProvider);
    final periodEnabled = ref.watch(periodCycleEnabledProvider);
    final autoSaveEnabled = ref.watch(draftAutoSaveProvider);

    final List<Widget> sections = [];

    if (menuContext == MenuContext.home) {
      sections.addAll([
        _buildSectionGroup(
          context,
          title: 'PREFERENCES',
          items: [
            _SettingsRowData(
              icon: Icons.notifications_outlined,
              iconColor: const Color(0xFFD4AF37),
              title: 'Notifications',
              subtitle: 'Push alerts for QR tags, orders & activity',
              onTap: () => context.push(AppRoutes.notificationSettings),
            ),
            _SettingsRowData(
              icon: Icons.palette_outlined,
              iconColor: const Color(0xFF8B5CF6),
              title: 'Theme & Appearance',
              subtitle: 'Customize your visual experience',
              onTap: () => context.push(AppRoutes.themeSelection),
            ),
            _SettingsRowData(
              icon: Icons.text_format_rounded,
              iconColor: const Color(0xFF38BDF8),
              title: 'Text & Accessibility',
              subtitle: 'Adjust text size, reading mode & contrast',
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
                iconColor: const Color(0xFFF43F5E),
                title: 'Period Cycle Tracker',
                subtitle: periodEnabled
                    ? 'Enabled in Medical Vault · Tap to open'
                    : 'Show private cycle tracking in Medical Vault',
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
                  activeTrackColor: const Color(0xFFD4AF37),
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
              iconColor: const Color(0xFF10B981),
              title: 'Help & Support Center',
              subtitle: 'FAQs, WhatsApp support & order help',
              onTap: () => context.push(AppRoutes.help),
            ),
            _SettingsRowData(
              icon: Icons.bug_report_outlined,
              iconColor: const Color(0xFFF59E0B),
              title: 'Report a Bug',
              subtitle: 'Help us fix issues or glitches you noticed',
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
              iconColor: const Color(0xFF94A3B8),
              title: 'Refund & Shipping Policy',
              subtitle: 'Sticker delivery, cancellations & refunds',
              onTap: () => context.push(AppRoutes.refund),
            ),
            _SettingsRowData(
              icon: Icons.privacy_tip_outlined,
              iconColor: const Color(0xFF94A3B8),
              title: 'Privacy Policy',
              subtitle: 'How we protect your personal data',
              onTap: () => context.push(AppRoutes.privacy),
            ),
            _SettingsRowData(
              icon: Icons.gavel_rounded,
              iconColor: const Color(0xFF94A3B8),
              title: 'Terms of Service',
              subtitle: 'Platform rules and terms of use',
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
                iconColor: const Color(0xFFA855F7),
                title: 'UAT Mode',
                subtitle: 'Testing features and sample data',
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
                iconColor: Colors.redAccent,
                title: 'Logout',
                subtitle: 'Sign out of your account securely',
                isDestructive: true,
                onTap: () => LogoutButton.showLogoutDialog(context, ref),
              )
            else
              _SettingsRowData(
                icon: Icons.login_rounded,
                iconColor: const Color(0xFFD4AF37),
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
              iconColor: const Color(0xFFD4AF37),
              title: 'Edit Profile',
              subtitle: 'Update your name, bio & photo',
              onTap: () => context.push(AppRoutes.editProfile),
            ),
            _SettingsRowData(
              icon: Icons.drafts_outlined,
              iconColor: const Color(0xFF38BDF8),
              title: 'My Drafts',
              subtitle: 'Manage your saved story drafts',
              onTap: () => context.push(AppRoutes.drafts),
            ),
            _SettingsRowData(
              icon: Icons.save_outlined,
              iconColor: const Color(0xFF10B981),
              title: 'Auto-Save Drafts',
              subtitle: 'Automatically save while writing posts',
              onTap: () {
                ref
                    .read(draftAutoSaveProvider.notifier)
                    .toggleAutoSave(!autoSaveEnabled);
              },
              trailing: Switch.adaptive(
                value: autoSaveEnabled,
                activeTrackColor: const Color(0xFFD4AF37),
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
              iconColor: const Color(0xFFD4AF37),
              title: 'Notifications',
              subtitle: 'Customize push alerts for QR tags & activity',
              onTap: () => context.push(AppRoutes.notificationSettings),
            ),
            _SettingsRowData(
              icon: Icons.calendar_month_rounded,
              iconColor: const Color(0xFFF43F5E),
              title: 'Period Cycle Tracker',
              subtitle: periodEnabled
                  ? 'Enabled in Medical Vault · Tap to open'
                  : 'Show private cycle tracking in Medical Vault',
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
                activeTrackColor: const Color(0xFFD4AF37),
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
              iconColor: const Color(0xFFF59E0B),
              title: 'Logout',
              subtitle: 'Sign out of your account securely',
              onTap: () => LogoutButton.showLogoutDialog(context, ref),
            ),
            _SettingsRowData(
              icon: Icons.delete_forever_rounded,
              iconColor: Colors.redAccent,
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
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                fontSize: 11,
                color: theme.textTheme.bodyMedium?.color
                    ?.withValues(alpha: 0.52),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.22),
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
                      color: theme.dividerColor.withValues(alpha: 0.14),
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
    final accent =
        item.isDestructive ? Colors.redAccent : item.iconColor;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(item.icon, color: accent, size: 20),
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
                            : theme.textTheme.bodyMedium?.color,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color
                            ?.withValues(alpha: 0.62),
                        fontSize: 12.5,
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
                    color: theme.iconTheme.color?.withValues(alpha: 0.38),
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
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool isDestructive;
  final Widget? trailing;

  const _SettingsRowData({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.isDestructive = false,
    this.trailing,
  });
}
