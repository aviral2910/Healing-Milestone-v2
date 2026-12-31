import 'package:flutter/foundation.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:device_preview/device_preview.dart';
import 'core/theme/app_theme.dart';
import 'core/router/app_router.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme/theme_provider.dart';
import 'core/theme/theme_palette.dart';
import 'features/accessibility/data/accessibility_providers.dart';

import 'features/accessibility/presentation/widgets/greyscale_floating_overlay.dart';
import 'core/services/app_update_service.dart';
import 'core/services/ai_access_service.dart';
import 'core/services/push_notification_service.dart';
import 'features/chat/presentation/widgets/chat_notification_listener.dart';
import 'features/medical_vault/presentation/providers/vault_access_provider.dart';
import 'features/notifications/presentation/providers/notifications_provider.dart';
import 'shared/widgets/app_update_gate.dart';
import 'features/milestone/presentation/widgets/mini_player_overlay.dart';

// UAT Mode providers (always disabled in release/production builds)
class UatMode extends Notifier<bool> {
  @override
  bool build() => false;

  @override
  set state(bool value) {
    super.state = kReleaseMode ? false : value;
  }
}
final uatModeProvider = NotifierProvider<UatMode, bool>(UatMode.new);

class UatGratitudeScoreNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  @override
  set state(int? value) {
    super.state = kReleaseMode ? null : value?.clamp(0, 100);
  }
}
final uatGratitudeScoreProvider =
    NotifierProvider<UatGratitudeScoreNotifier, int?>(
      UatGratitudeScoreNotifier.new,
    );

class UatGratitudeReplayNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void trigger() {
    if (!kReleaseMode) {
      state = state + 1;
    }
  }
}
final uatGratitudeReplayProvider =
    NotifierProvider<UatGratitudeReplayNotifier, int>(
      UatGratitudeReplayNotifier.new,
    );

class UatTreeHydrationNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  @override
  set state(String? value) {
    super.state = kReleaseMode ? null : value;
  }
}
final uatTreeHydrationProvider =
    NotifierProvider<UatTreeHydrationNotifier, String?>(
      UatTreeHydrationNotifier.new,
    );

class TreeWaterTriggerNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void trigger() {
    state = state + 1;
  }
}
final treeWaterTriggerProvider =
    NotifierProvider<TreeWaterTriggerNotifier, int>(
      TreeWaterTriggerNotifier.new,
    );

class SelectedTreeDateNotifier extends Notifier<String?> {
  @override
  String? build() => null; // null == Today (live tree)

  @override
  set state(String? value) {
    super.state = value;
  }
}
final selectedTreeDateProvider =
    NotifierProvider<SelectedTreeDateNotifier, String?>(
      SelectedTreeDateNotifier.new,
    );
class DevicePreviewNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  @override
  set state(bool value) {
    super.state = kReleaseMode ? false : value;
  }
}
final devicePreviewProvider = NotifierProvider<DevicePreviewNotifier, bool>(DevicePreviewNotifier.new);

// Selected Tag Provider for Post Screen
class SelectedTag extends Notifier<String> {
  @override
  String build() => 'All';
}
final selectedTagProvider = NotifierProvider<SelectedTag, String>(SelectedTag.new);

final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Enable Crashlytics in release builds and capture all uncaught Flutter & platform errors
  await FirebaseCrashlytics.instance
      .setCrashlyticsCollectionEnabled(!kDebugMode);
  FlutterError.onError = (errorDetails) {
    if (kDebugMode) {
      FlutterError.presentError(errorDetails);
    } else {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (!kDebugMode) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    }
    return true;
  };

  // Register top-level FCM background handler
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Parallelize independent startup tasks to save 200-400ms
  late final SharedPreferences prefs;
  await Future.wait([
    // Remote Config
    () async {
      try {
        final remoteConfig = FirebaseRemoteConfig.instance;
        await remoteConfig.setConfigSettings(RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: kDebugMode
              ? Duration.zero
              : const Duration(minutes: 5),
        ));
        await remoteConfig.setDefaults({
          ...AppUpdateService.defaultRemoteConfigValues,
          ...AiAccessService.defaultRemoteConfigValues,
        });
        await remoteConfig.fetchAndActivate();
        debugPrint(
          '[RemoteConfig] status=${remoteConfig.lastFetchStatus} '
          'ai_story_mode=${remoteConfig.getString(AiAccessService.keyStoryMode)} '
          'ai_biomarker_mode=${remoteConfig.getString(AiAccessService.keyBiomarkerMode)}',
        );
        // Real-time listener: activates published Firebase Remote Config changes immediately
        remoteConfig.onConfigUpdated.listen(
          (_) async {
            try {
              await remoteConfig.activate();
              debugPrint(
                '[RemoteConfig] live update activated: '
                'ai_story_mode=${remoteConfig.getString(AiAccessService.keyStoryMode)} '
                'ai_biomarker_mode=${remoteConfig.getString(AiAccessService.keyBiomarkerMode)}',
              );
            } catch (e) {
              debugPrint('[RemoteConfig] live activate failed: $e');
            }
          },
          onError: (e) {
            debugPrint('[RemoteConfig] live stream error: $e');
          },
        );
      } catch (e) {
        debugPrint('Failed to fetch remote config on startup: $e');
      }
    }(),
    
    // App Check
    FirebaseAppCheck.instance.activate(
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
      appleProvider: kDebugMode
          ? AppleProvider.debug
          : AppleProvider.appAttestWithDeviceCheckFallback,
    ),
    
    // Shared Prefs
    () async {
      prefs = await SharedPreferences.getInstance();
    }(),

    // Push Notifications (channels, foreground banners & token refresh listener)
    PushNotificationService.instance.initialize(),
  ]);

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const HealingMilestonesApp(),
    ),
  );
}

class HealingMilestonesApp extends ConsumerWidget {
  const HealingMilestonesApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    PushNotificationService.instance.setNavigator((route) {
      router.push(route);
    });
    PushNotificationService.instance.setOnNotificationReceived((data) {
      final type = (data['type'] ?? '').toString();
      if (type != 'chat_message') {
        ref.invalidate(unreadNotificationsCountProvider);
        ref.invalidate(notificationsFeedProvider);
      }
      if (type.startsWith('vault_access_')) {
        ref.invalidate(vaultAccessSummaryProvider);
      }
    });
    final accessibilityState = ref.watch(accessibilityProvider);
    final isDevicePreview = ref.watch(devicePreviewProvider);
    final themePalette = ref.watch(themeProvider);

    // Select the optimal eye-care palette if Reading Mode (Greyscale) is active
    ThemePalette activePalette = themePalette;
    if (accessibilityState.isGreyscaleMode) {
      activePalette = themePalette.isDark 
          ? ThemePalette.eyeCareDark 
          : ThemePalette.eyeCareLight;
    }

    // Apply accessibility scaling to the base dark theme
    ThemeData baseTheme = AppTheme.getThemeData(activePalette);


    return DevicePreview(
      enabled: !kReleaseMode && isDevicePreview,
      builder: (context) => MaterialApp.router(
        // ignore: deprecated_member_use
        useInheritedMediaQuery: true,
        scaffoldMessengerKey: rootScaffoldMessengerKey,
        title: 'Healing Milestones',
        theme: baseTheme,
        routerConfig: router,
        debugShowCheckedModeBanner: false,
        locale: DevicePreview.locale(context),
        builder: (context, child) {
          final widget = DevicePreview.appBuilder(context, child);
          Widget appContent = widget;

          if (accessibilityState.isGreyscaleMode) {
            const greyscaleMatrix = <double>[
              0.2126, 0.7152, 0.0722, 0, 0,
              0.2126, 0.7152, 0.0722, 0, 0,
              0.2126, 0.7152, 0.0722, 0, 0,
              0,      0,      0,      1, 0,
            ];
            appContent = ColorFiltered(
              colorFilter: const ColorFilter.matrix(greyscaleMatrix),
              child: appContent,
            );
          }

          return AppUpdateGate(
            child: ChatNotificationListener(
              child: GreyscaleFloatingOverlay(
                child: Stack(
                  children: [
                    appContent,
                    const MiniPlayerOverlay(),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
