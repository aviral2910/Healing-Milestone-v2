import 'package:flutter/material.dart';

import '../../features/medical_vault/presentation/screens/medical_vault_screen.dart';
import '../../features/medical_vault/presentation/screens/mix_view_share_screen.dart';
import '../../features/medical_vault/presentation/screens/vault_access_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';

import 'package:go_router/go_router.dart';
import '../../features/health_snapshot/presentation/screens/create_snapshot_wizard_screen.dart';
import '../../features/health_snapshot/presentation/screens/health_snapshot_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/journey/presentation/screens/time_capsule_list_screen.dart';

import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/search/presentation/screens/search_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/profile/presentation/screens/public_profile_screen.dart';
import '../../features/profile/presentation/screens/edit_profile_screen.dart';
import '../../features/profile/presentation/screens/user_list_screen.dart';
import '../../features/connect/presentation/screens/connect_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/settings/presentation/screens/legal_webview_screen.dart';
import '../../features/settings/presentation/screens/notification_settings_screen.dart';
import '../../features/settings/presentation/screens/theme_selection_screen.dart';
import '../../features/settings/presentation/screens/accessibility_settings_screen.dart';
import '../../features/uat/presentation/screens/uat_screen.dart';
import '../../features/milestone/presentation/screens/post_content_screen.dart';
import '../../features/milestone/presentation/screens/post_guided_screen.dart';
import '../../features/milestone/presentation/screens/post_manual_screen.dart';
import '../../features/milestone/presentation/screens/post_settings_screen.dart';
import '../../features/milestone/presentation/screens/story_detail_screen.dart';
import '../../features/milestone/presentation/screens/report_screen.dart';
import '../../features/profile/presentation/screens/drafts_screen.dart';
import '../../features/profile/presentation/screens/admin_submissions_screen.dart';
import '../../features/profile/presentation/screens/admin_submission_detail_screen.dart';
import '../../features/chat/presentation/screens/chat_room_screen.dart';
import '../../features/chat/presentation/screens/inbox_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/role_selection_screen.dart';
import '../../features/auth/presentation/screens/professional_onboarding_screen.dart';
import '../../features/auth/presentation/screens/phone_auth_screen.dart';
import '../../features/auth/presentation/screens/interest_selection_screen.dart';
import '../../features/auth/presentation/screens/suggested_follows_screen.dart';
import '../../features/auth/presentation/screens/otp_verification_screen.dart';
import '../../features/auth/presentation/screens/suspended_screen.dart';
import '../../features/auth/data/auth_provider.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';
import '../../logo/healing_milestone_logo.dart';
import '../../core/models/user_model.dart';
import 'app_routes.dart';
import '../../features/journey/presentation/screens/journey_detail_screen.dart';
import '../../features/awareness/presentation/screens/vehicle_qr_screen.dart';
import '../../features/awareness/presentation/screens/vehicle_tag_scan_screen.dart';


final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;
  RouterNotifier(this._ref) {
    _ref.listen<AsyncValue<AuthState>>(authProvider, (previous, next) {
      final prevStatus = previous?.value?.status;
      final nextStatus = next.value?.status;
      if (prevStatus != nextStatus) {
        notifyListeners();
      }
    });
  }
}

final routerNotifierProvider = Provider((ref) => RouterNotifier(ref));



class CurrentRouteNotifier extends Notifier<String> {
  @override
  String build() => '/';
  void updateRoute(String route) => state = route;
}
final currentRouteProvider = NotifierProvider<CurrentRouteNotifier, String>(CurrentRouteNotifier.new);


class AppRouteObserver extends NavigatorObserver {
  final Ref ref;
  AppRouteObserver(this.ref);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _updateRoute(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _updateRoute(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _updateRoute(newRoute);
  }

  void _updateRoute(Route<dynamic> route) {
    // Dialogs & bottom sheets shouldn't alter the underlying route for MiniPlayerOverlay
    if (route is PopupRoute) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      String location;
      if (route.settings is Page) {
        try {
          final router = ref.read(routerProvider);
          location = router.routerDelegate.currentConfiguration.uri.path;
        } catch (_) {
          location = route.settings.name ?? '/';
        }
      } else {
        // Imperative Navigator.push screen (e.g. JourneyDetailScreen, AllCheckinsScreen)
        final name = route.settings.name;
        location = (name != null && name.isNotEmpty) ? name : '/pushed';
      }
      ref.read(currentRouteProvider.notifier).updateRoute(location);
    });
  }
}

final routerProvider = Provider<GoRouter>((ref) {

  final notifier = ref.watch(routerNotifierProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: [AppRouteObserver(ref)],
    refreshListenable: notifier,
    initialLocation: AppRoutes.splash,
    errorBuilder: (context, state) {
      final uri = state.uri;
      if (uri.host == 'healingmilestones.in' || uri.path.startsWith('/awareness')) {
        final targetUrl = uri.hasScheme
            ? uri.toString()
            : 'https://healingmilestones.in${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';
        return LegalWebViewScreen(
          title: 'Healing Milestones',
          url: targetUrl,
        );
      }
      return const HomeScreen();
    },
    redirect: (context, state) {
      if (state.matchedLocation == AppRoutes.splash ||
          state.matchedLocation == AppRoutes.ascensionTransition ||
          state.matchedLocation.startsWith('/tag') ||
          state.matchedLocation.startsWith('/awareness')) {
        return null;
      }

      final authState = ref.read(authProvider).value;
      final isAuth = authState?.status == AuthStatus.authenticated;
      final needsOnboarding = authState?.status == AuthStatus.needsOnboarding;

      final isGoingToOnboarding =
          state.matchedLocation == AppRoutes.roleSelection ||
              state.matchedLocation == AppRoutes.professionalOnboarding;

      final userStatus = authState?.userModel?.status;
      final isBanned = userStatus == 'banned' || userStatus == 'suspended';

      if (isBanned && state.matchedLocation != AppRoutes.suspended) {
        return AppRoutes.suspended;
      }
      
      if (!isBanned && state.matchedLocation == AppRoutes.suspended) {
        return AppRoutes.splash;
      }

      // Protected routes
      final isProtectedRoute = state.matchedLocation == AppRoutes.create ||
          state.matchedLocation == AppRoutes.timeCapsulesVault ||
          state.matchedLocation == AppRoutes.createPostGuided ||
          state.matchedLocation == AppRoutes.createPostManual ||
          state.matchedLocation == AppRoutes.createPostSettings ||
          state.matchedLocation == AppRoutes.profile ||
          state.matchedLocation == AppRoutes.editProfile;

      if (authState?.status == AuthStatus.unauthenticated &&
          isGoingToOnboarding) {
        return AppRoutes.login;
      }

      if (needsOnboarding && !isGoingToOnboarding) {
        return AppRoutes.roleSelection;
      }

      final needsInterests = isAuth && (authState?.userModel?.interests.isEmpty ?? false);
      final isGoingToInterests = state.matchedLocation == AppRoutes.interestSelection || 
                                 state.matchedLocation == AppRoutes.suggestedFollows;

      if (needsInterests && !isGoingToInterests && !isGoingToOnboarding) {
        return AppRoutes.interestSelection;
      }

      if (!isAuth && isProtectedRoute) {
        return AppRoutes.login;
      }

      final isLinkingPhone = state.uri.queryParameters['mode'] == 'link' &&
          (state.matchedLocation == AppRoutes.phoneAuth ||
              state.matchedLocation == AppRoutes.verifyOtp);

      final isAuthScreen = state.matchedLocation == AppRoutes.login ||
          ((state.matchedLocation == AppRoutes.phoneAuth ||
                  state.matchedLocation == AppRoutes.verifyOtp) &&
              !isLinkingPhone);

      if (isAuth && isAuthScreen) {
        return AppRoutes.ascensionTransition;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/journey/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return JourneyDetailScreen(journeyId: id, title: 'Journey', isMine: false);
        },
      ),
      GoRoute(
        path: '/snapshot/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return HealthSnapshotScreen(snapshotId: id);
        },
      ),
      GoRoute(
        path: '/sync',
        builder: (context, state) {
          // They scanned the web QR from the native camera. Open home screen with a toast or just home.
          return const HomeScreen();
        },
      ),
      GoRoute(
        path: '/health-snapshot/create',
        builder: (context, state) => const CreateSnapshotWizardScreen(),
      ),
      GoRoute(
        path: '/health-snapshot/view/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return HealthSnapshotScreen(snapshotId: id);
        },
      ),
      GoRoute(
        path: '/medical-vault',
        builder: (context, state) => const MedicalVaultScreen(),
      ),
      GoRoute(
        path: AppRoutes.vaultAccess,
        builder: (context, state) => const VaultAccessScreen(),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/medical-vault/share/:viewId',
        builder: (context, state) => MixViewShareScreen(viewId: state.pathParameters['viewId']!),
      ),

      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.suspended,
        builder: (context, state) => const SuspendedScreen(),
      ),
      GoRoute(
        path: AppRoutes.ascensionTransition,
        builder: (context, state) => const AscensionOverlayScreen(isTransitionMode: true),
      ),
      GoRoute(
        path: AppRoutes.timeCapsulesVault,
        builder: (context, state) => const TimeCapsuleListScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.search,
        builder: (context, state) {
          final q = state.uri.queryParameters['q'];
          return SearchScreen(initialQuery: q);
        },
      ),
      GoRoute(
        path: AppRoutes.phoneAuth,
        builder: (context, state) => PhoneAuthScreen(
          isLinking: state.uri.queryParameters['mode'] == 'link',
        ),
      ),
      GoRoute(
        path: AppRoutes.verifyOtp,
        builder: (context, state) => OtpVerificationScreen(
          isLinking: state.uri.queryParameters['mode'] == 'link',
        ),
      ),
      GoRoute(
        path: AppRoutes.interestSelection,
        builder: (context, state) => const InterestSelectionScreen(),
      ),
      GoRoute(
        path: AppRoutes.suggestedFollows,
        builder: (context, state) => const SuggestedFollowsScreen(),
      ),
      GoRoute(
        path: AppRoutes.create,
        builder: (context, state) => const PostContentScreen(),
      ),
      GoRoute(
        path: AppRoutes.createPostGuided,
        builder: (context, state) {
          final data = state.extra as Map<String, dynamic>?;
          return PostGuidedScreen(prefillData: data);
        },
      ),
      GoRoute(
        path: AppRoutes.createPostManual,
        builder: (context, state) => const PostManualScreen(),
      ),
      GoRoute(
        path: AppRoutes.createPostSettings,
        builder: (context, state) => const PostSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.roleSelection,
        builder: (context, state) => const RoleSelectionScreen(),
      ),
      GoRoute(
        path: AppRoutes.professionalOnboarding,
        builder: (context, state) {
          final roleStr = state.uri.queryParameters['role'];
          final role = UserRole.values.firstWhere(
            (e) => e.name == roleStr,
            orElse: () => state.extra as UserRole? ?? UserRole.member,
          );
          return ProfessionalOnboardingScreen(role: role);
        },
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.uat,
        builder: (context, state) => const UatScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) {
          final contextType = state.extra as MenuContext? ?? MenuContext.home;
          return SettingsScreen(menuContext: contextType);
        },
      ),
      GoRoute(
        path: AppRoutes.privacy,
        builder: (context, state) => const LegalWebViewScreen(
          title: 'Privacy Policy',
          url: 'https://healingmilestones.in/privacy',
        ),
      ),
      GoRoute(
        path: AppRoutes.terms,
        builder: (context, state) => const LegalWebViewScreen(
          title: 'Terms of Service',
          url: 'https://healingmilestones.in/terms',
        ),
      ),
      GoRoute(
        path: AppRoutes.help,
        builder: (context, state) => const LegalWebViewScreen(
          title: 'Help & Support',
          url: 'https://healingmilestones.in/help',
        ),
      ),
      GoRoute(
        path: AppRoutes.contact,
        builder: (context, state) => const LegalWebViewScreen(
          title: 'Contact Us',
          url: 'https://healingmilestones.in/contact',
        ),
      ),
      GoRoute(
        path: '/awareness',
        builder: (context, state) => const LegalWebViewScreen(
          title: 'Awareness',
          url: 'https://healingmilestones.in/awareness',
        ),
      ),
      GoRoute(
        path: '/awareness/:slug',
        builder: (context, state) {
          final slug = state.pathParameters['slug'] ?? '';
          return LegalWebViewScreen(
            title: 'Awareness',
            url: 'https://healingmilestones.in/awareness/$slug',
          );
        },
      ),
      GoRoute(
        path: AppRoutes.themeSelection,
        builder: (context, state) => const ThemeSelectionScreen(),
      ),
      GoRoute(
        path: AppRoutes.notificationSettings,
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.accessibilitySettings,
        builder: (context, state) => const AccessibilitySettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.editProfile,
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.drafts,
        builder: (context, state) => const DraftsScreen(),
      ),
      GoRoute(
        path: AppRoutes.reportStoryPath,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ReportScreen(storyId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.publicProfilePath,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PublicProfileScreen(userId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.userList,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final title = extra?['title'] as String? ?? 'Users';
          final userIds = extra?['userIds'] as List<String>?;
          final targetUserId = extra?['targetUserId'] as String?;
          final listType = extra?['listType'] as String?;
          return UserListScreen(
            title: title, 
            userIds: userIds,
            targetUserId: targetUserId,
            listType: listType,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.storyDetailPath,
        pageBuilder: (context, state) {
          final id = state.pathParameters['id']!;
          return CustomTransitionPage(
            key: state.pageKey,
            child: StoryDetailScreen(milestoneId: id),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
              const begin = Offset(0.0, 1.0);
              const end = Offset.zero;
              const curve = Curves.easeOutCubic;

              var tween =
                  Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
              var offsetAnimation = animation.drive(tween);

              return SlideTransition(
                position: offsetAnimation,
                child: child,
              );
            },
          );
        },
      ),
      GoRoute(
        path: AppRoutes.adminSubmissions,
        builder: (context, state) => const AdminSubmissionsScreen(),
      ),
      GoRoute(
        path: AppRoutes.supportChat,
        builder: (context, state) => const InboxScreen(),
      ),
      GoRoute(
        path: AppRoutes.chatRoomPath,
        builder: (context, state) {
          final roomId = Uri.decodeComponent(
            state.pathParameters['roomId'] ?? '',
          );
          final roomType = state.uri.queryParameters['type'] ?? 'peer';
          return ChatRoomScreen(roomId: roomId, roomType: roomType);
        },
      ),
      GoRoute(
        path: '/connect',
        builder: (context, state) => const ConnectScreen(),
      ),
      GoRoute(
        path: '/tag',
        builder: (context, state) => const VehicleQrScreen(),
      ),
      GoRoute(
        path: '/tag/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return VehicleTagScanScreen(tagCode: id);
        },
      ),
      GoRoute(
        path: '/admin-submissions/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final data = state.extra as Map<String, dynamic>? ?? {};
          return AdminSubmissionDetailScreen(
            submissionId: id,
            data: data,
          );
        },
      ),
    ],
  );
});
