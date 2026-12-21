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

    List<Widget> options = [];

    if (menuContext == MenuContext.home) {
      options.addAll([
        _buildOptionCard(
          context,
          icon: Icons.palette_outlined,
          title: 'Theme & Appearance',
          subtitle: 'Customize your visual experience',
          onTap: () {
            context.push(AppRoutes.themeSelection);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.text_format_rounded,
          title: 'Text & Accessibility',
          subtitle: 'Adjust text size and contrast',
          onTap: () {
            context.push(AppRoutes.accessibilitySettings);
          },
        ),
        if (user != null)
          _buildOptionCard(
            context,
            icon: Icons.calendar_month_rounded,
            title: 'Period Cycle Tracker',
            subtitle: ref.watch(periodCycleEnabledProvider)
                ? 'Enabled in Medical Vault · Tap to open'
                : 'Show private cycle tracking in Medical Vault',
            onTap: () {
              final enabled = ref.read(periodCycleEnabledProvider);
              if (enabled) {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PeriodCycleScreen()),
                );
              } else {
                ref.read(periodCycleEnabledProvider.notifier).setEnabled(true);
              }
            },
            trailing: Switch(
              value: ref.watch(periodCycleEnabledProvider),
              onChanged: (val) {
                ref.read(periodCycleEnabledProvider.notifier).setEnabled(val);
              },
            ),
          ),
        if (!kReleaseMode)
          _buildOptionCard(
            context,
            icon: Icons.developer_mode_outlined,
            title: 'UAT Mode',
            subtitle: 'Enable testing features and dummy data',
            onTap: () {
              context.push(AppRoutes.uat);
            },
          ),
        _buildOptionCard(
          context,
          icon: Icons.notifications_outlined,
          title: 'Notifications',
          subtitle: 'Customize push alerts for QR tags, orders & activity',
          onTap: () {
            context.push(AppRoutes.notificationSettings);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.support_agent_rounded,
          title: 'Help & Support Center',
          subtitle: 'FAQs, WhatsApp support & order help',
          onTap: () {
            context.push(AppRoutes.help);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.bug_report_outlined,
          title: 'Report a Bug',
          subtitle: 'Help us fix issues or glitches you noticed',
          onTap: () {
            _showReportBugSheet(context, ref);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.receipt_long_outlined,
          title: 'Refund & Shipping Policy',
          subtitle: 'Sticker delivery, cancellations & refunds',
          onTap: () {
            context.push(AppRoutes.refund);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.privacy_tip_outlined,
          title: 'Privacy Policy',
          subtitle: 'Read how we protect your data',
          onTap: () {
            context.push(AppRoutes.privacy);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.gavel_rounded,
          title: 'Terms of Service',
          subtitle: 'Read our platform rules and terms',
          onTap: () {
            context.push(AppRoutes.terms);
          },
        ),
        if (user != null)
          _buildOptionCard(
            context,
            icon: Icons.logout_rounded,
            title: 'Logout',
            subtitle: 'Sign out of your account securely',
            isDestructive: true,
            onTap: () {
              LogoutButton.showLogoutDialog(context, ref);
            },
          )
        else
          _buildOptionCard(
            context,
            icon: Icons.login_rounded,
            title: 'Sign In',
            subtitle: 'Log in to access your profile',
            onTap: () {
              context.push(AppRoutes.login);
            },
          ),
      ]);
    } else if (menuContext == MenuContext.profile) {
      options.addAll([
        _buildOptionCard(
          context,
          icon: Icons.edit_outlined,
          title: 'Edit Profile',
          subtitle: 'Update your personal details',
          onTap: () {
            context.push(AppRoutes.editProfile);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.drafts_outlined,
          title: 'My Drafts',
          subtitle: 'Manage your saved story drafts',
          onTap: () {
            context.push(AppRoutes.drafts);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.save_outlined,
          title: 'Auto-Save Drafts',
          subtitle: 'Automatically save while writing posts',
          onTap: () {
            final currentValue = ref.read(draftAutoSaveProvider);
            ref.read(draftAutoSaveProvider.notifier).toggleAutoSave(!currentValue);
          },
          trailing: Switch(
            value: ref.watch(draftAutoSaveProvider),
            onChanged: (val) {
              ref.read(draftAutoSaveProvider.notifier).toggleAutoSave(val);
            },
          ),
        ),
        _buildOptionCard(
          context,
          icon: Icons.calendar_month_rounded,
          title: 'Period Cycle Tracker',
          subtitle: ref.watch(periodCycleEnabledProvider)
              ? 'Enabled in Medical Vault · Tap to open'
              : 'Show private cycle tracking in Medical Vault',
          onTap: () {
            final enabled = ref.read(periodCycleEnabledProvider);
            if (enabled) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PeriodCycleScreen()),
              );
            } else {
              ref.read(periodCycleEnabledProvider.notifier).setEnabled(true);
            }
          },
          trailing: Switch(
            value: ref.watch(periodCycleEnabledProvider),
            onChanged: (val) {
              ref.read(periodCycleEnabledProvider.notifier).setEnabled(val);
            },
          ),
        ),
        _buildOptionCard(
          context,
          icon: Icons.logout_rounded,
          title: 'Logout',
          subtitle: 'Sign out of your account securely',
          onTap: () {
            LogoutButton.showLogoutDialog(context, ref);
          },
        ),
        _buildOptionCard(
          context,
          icon: Icons.delete_forever_rounded,
          title: 'Delete Account',
          subtitle: 'Permanently remove your account and data',
          isDestructive: true,
          onTap: () {
            _showDeleteAccountDialog(context, ref);
          },
        ),
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          menuContext == MenuContext.home ? 'Menu' : 'Profile Options',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 22,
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
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
        children: [
          ...options,
        ],
      ),
    );
  }

  Widget _buildOptionCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    bool isDestructive = false,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final color = isDestructive
        ? Colors.redAccent
        : Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Material(
        color: Theme.of(context).cardColor, // Premium dark card background
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                          fontWeight: FontWeight.w600,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.color
                              ?.withValues(alpha: 0.6),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing ??
                    Icon(Icons.chevron_right_rounded,
                        color: Theme.of(context).iconTheme.color?.withValues(alpha: 0.4)),
              ],
            ),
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
