import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:healing_milestones/shared/widgets/server_healing_loader.dart';
import 'package:healing_milestones/features/milestone/presentation/widgets/mini_player_overlay.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/widgets/guest_auth_wall.dart';

import 'package:go_router/go_router.dart';
import 'package:healing_milestones/features/home/presentation/screens/inspire_screen.dart';
import 'package:healing_milestones/features/journey/presentation/screens/my_path_screen.dart';
import 'package:healing_milestones/features/journey/presentation/screens/together_feed_screen.dart';
import 'package:healing_milestones/features/profile/presentation/screens/profile_screen.dart';

import 'package:healing_milestones/features/chat/presentation/providers/chat_providers.dart';
import 'package:healing_milestones/features/chat/presentation/screens/inbox_screen.dart';
import '../../../../features/auth/data/auth_provider.dart';
import '../providers/home_tab_provider.dart';
import '../../../../core/widgets/lazy_indexed_stack.dart';


class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}


class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final ScrollController _timelineScrollController = ScrollController();
  final ScrollController _forYouScrollController = ScrollController();
  final ScrollController _awarenessScrollController = ScrollController();
  final ScrollController _messagesScrollController = ScrollController();
  DateTime? _lastBackPressed;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      final currentTab = ref.read(homeTabProvider);
      if (_tabController.index != currentTab) {
        ref.read(homeTabProvider.notifier).state = _tabController.index;
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _timelineScrollController.dispose();
    _forYouScrollController.dispose();
    _awarenessScrollController.dispose();
    _messagesScrollController.dispose();
    super.dispose();
  }

  void _onBottomNavTapped(int index) {
    final currentTab = ref.read(homeTabProvider);
    if (index == currentTab) {
      // Scroll to top if already on the active tab (basic implementation for Inspire and Connect)
      if (index == 0) {
        // Can't easily know which top tab is active from here without more state,
        // so we scroll Timeline as default fallback, or maybe we shouldn't worry for now.
        if (_timelineScrollController.hasClients) {
          _timelineScrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        }
      } else if (index == 3 && _messagesScrollController.hasClients) {
        _messagesScrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    } else {
      ref.read(homeTabProvider.notifier).state = index;
      _tabController.animateTo(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAuthenticated = ref.watch(
      authProvider.select((s) => s.value?.status == AuthStatus.authenticated),
    );
    final hasAuthError = ref.watch(
      authProvider.select((s) => s.hasError),
    );
    final currentUserId = ref.watch(
      authProvider.select(
        (s) => s.value?.userModel?.userId ?? s.value?.authUser?.uid,
      ),
    );
    final currentIndex = ref.watch(homeTabProvider);
    
    // Sync tab controller if the provider changes from outside
    if (_tabController.index != currentIndex) {
      _tabController.animateTo(currentIndex);
    }

    // unreadCount logic moved to Consumer

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        // 1. If the audio mini-player sheet is expanded, collapse it first
        if (ref.read(miniPlayerExpandedProvider)) {
          ref.read(miniPlayerExpandedProvider.notifier).setExpanded(false);
          return;
        }

        // 2. On any non-Home tab, return to the first tab instead of closing the app
        if (currentIndex != 0) {
          _onBottomNavTapped(0);
          return;
        }

        // 3. On Home tab, require a quick double-back to prevent accidental exits
        final now = DateTime.now();
        if (_lastBackPressed == null ||
            now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
          _lastBackPressed = now;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Press back again to exit'),
                duration: Duration(seconds: 2),
                behavior: SnackBarBehavior.floating,
              ),
            );
          return;
        }

        SystemNavigator.pop();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        extendBody: false,
        body: LazyIndexedStack(
          index: currentIndex,
          children: [
            InspireScreen(
              timelineScrollController: _timelineScrollController,
              forYouScrollController: _forYouScrollController,
              awarenessScrollController: _awarenessScrollController,
              isActiveTab: currentIndex == 0,
              onSearchTapped: () {
                // Navigate to search screen
                context.push(
                  '/search',
                ); // Ensure you have a top-level route or manage it otherwise
              },
            ),
            // Tab 2: Together (Journeys)
            const TogetherFeedScreen(),
            // Tab 3: My Path (Gratitude Tree & Milestones)
            hasAuthError
                ? const ServerHealingLoader()
                : isAuthenticated 
                ? const MyPathScreen()
                : const GuestAuthWallWidget(
                    title: 'Track Your Healing',
                    subtitle: 'Create an account to start your personal journey and grow your gratitude tree.',
                  ),
            // Tab 4: Connect (Messages)
            hasAuthError
                ? const ServerHealingLoader()
                : isAuthenticated 
                ? const InboxScreen()
                : const GuestAuthWallWidget(
                    title: 'Join the Conversation',
                    subtitle: 'Create an account to securely message doctors and connect with patients.',
                  ),
            // Tab 5: Vault (Profile)
            hasAuthError
                ? const ServerHealingLoader()
                : isAuthenticated 
                ? const ProfileScreen()
                : const GuestAuthWallWidget(
                    title: 'Your Profile',
                    subtitle: 'Create an account to save stories, track milestones, and manage your preferences.',
                  ),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(
              top: BorderSide(
                color: theme.colorScheme.onSurface.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.09 : 0.07,
                ),
                width: 0.8,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 62,
              child: Row(
                children: [
                  Expanded(
                    child: _buildNavItem(
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                      label: 'Home',
                      index: 0,
                      currentIndex: currentIndex,
                      theme: theme,
                    ),
                  ),
                  Expanded(
                    child: _buildNavItem(
                      icon: Icons.timeline_outlined,
                      activeIcon: Icons.timeline_rounded,
                      label: 'Milestones',
                      index: 1,
                      currentIndex: currentIndex,
                      theme: theme,
                    ),
                  ),
                  Expanded(
                    child: _buildNavItem(
                      icon: Icons.eco_outlined,
                      activeIcon: Icons.eco_rounded,
                      label: 'My Path',
                      index: 2,
                      currentIndex: currentIndex,
                      theme: theme,
                    ),
                  ),
                  Expanded(
                    child: Consumer(
                      builder: (context, ref, _) {
                        int unreadTotal = 0;
                        if (isAuthenticated) {
                          final uid = currentUserId;
                          if (uid != null) {
                            final active =
                                ref.watch(activeChatsProvider).value ??
                                const [];
                            final pending =
                                ref.watch(pendingRequestsProvider).value ??
                                const [];
                            for (final room in active) {
                              if (room.lastMessageSenderId != uid) {
                                unreadTotal += room.unreadCount[uid] ?? 0;
                              }
                            }
                            for (final room in pending) {
                              if (room.lastMessageSenderId != uid) {
                                unreadTotal += room.unreadCount[uid] ?? 0;
                              }
                            }
                          }
                        }
                        return _buildNavItem(
                          icon: Icons.forum_outlined,
                          activeIcon: Icons.forum_rounded,
                          label: 'Chats',
                          index: 3,
                          currentIndex: currentIndex,
                          theme: theme,
                          unreadCount: unreadTotal,
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: _buildNavItem(
                      icon: Icons.person_outline_rounded,
                      activeIcon: Icons.person_rounded,
                      label: 'Profile',
                      index: 4,
                      currentIndex: currentIndex,
                      theme: theme,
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

  Widget _buildNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
    required int currentIndex,
    required ThemeData theme,
    int unreadCount = 0,
  }) {
    final isSelected = currentIndex == index;
    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: 0.65,
    );

    Widget iconWidget = Icon(
      isSelected ? activeIcon : icon,
      color: isSelected ? activeColor : inactiveColor,
      size: 24,
    );

    if (unreadCount > 0) {
      iconWidget = Badge(
        isLabelVisible: true,
        backgroundColor: activeColor,
        textColor: theme.colorScheme.onPrimary,
        label: Text(
          unreadCount > 99 ? '99+' : '$unreadCount',
          style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800),
        ),
        child: iconWidget,
      );
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _onBottomNavTapped(index);
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          iconWidget,
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? activeColor : inactiveColor,
            ),
          ),
        ],
      ),
    );
  }
}
