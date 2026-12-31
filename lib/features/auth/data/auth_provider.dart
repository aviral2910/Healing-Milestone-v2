import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:convert';
import '../../../../main.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:healing_milestones/core/models/user_model.dart';
import 'package:healing_milestones/core/network/api_client.dart';
import '../../../core/repositories/auth_repository.dart';
import '../../../core/repositories/user_repository.dart';
import '../../../core/services/push_notification_service.dart';
import 'repository_providers.dart';

enum AuthStatus { initial, unauthenticated, needsOnboarding, authenticated }

class AuthState {
  final AuthStatus status;
  final AuthUser? authUser;
  final UserModel? userModel;
  final String? verificationId;
  final String? linkingPhoneNumber;

  const AuthState({
    this.status = AuthStatus.initial,
    this.authUser,
    this.userModel,
    this.verificationId,
    this.linkingPhoneNumber,
  });

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? authUser,
    UserModel? userModel,
    String? verificationId,
    String? linkingPhoneNumber,
  }) {
    return AuthState(
      status: status ?? this.status,
      authUser: authUser ?? this.authUser,
      userModel: userModel ?? this.userModel,
      verificationId: verificationId ?? this.verificationId,
      linkingPhoneNumber: linkingPhoneNumber ?? this.linkingPhoneNumber,
    );
  }
}

class AuthNotifier extends Notifier<AsyncValue<AuthState>> {
  late AuthRepository _authRepository;
  late UserRepository _userRepository;

  @override
  AsyncValue<AuthState> build() {
    _authRepository = ref.watch(authRepositoryProvider);
    _userRepository = ref.watch(userRepositoryProvider);
    // Use Future.microtask or similar if _init modifies state synchronously?
    // Actually, _init just sets up a listener, which is fine to call in build.
    _init();
    return const AsyncValue.loading();
  }

  void _init() {
    _authRepository.authStateChanges.listen((AuthUser? user) async {
      if (user == null) {
        state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
      } else {
        await _handleUserAuthenticated(user);
      }
    });
  }

  Future<void> _handleUserAuthenticated(AuthUser user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedUserStr = prefs.getString('cached_user_model_${user.uid}');
      if (cachedUserStr != null) {
        try {
          final cachedUserModel = UserModel.fromMap(jsonDecode(cachedUserStr));
          final hasUsername = cachedUserModel.username != null &&
              cachedUserModel.username!.trim().isNotEmpty;
          state = AsyncData(
            AuthState(
              status: hasUsername
                  ? AuthStatus.authenticated
                  : AuthStatus.needsOnboarding,
              authUser: user,
              userModel: cachedUserModel,
            ),
          );
          PushNotificationService.instance.syncDeviceToken();
        } catch (e) {
          print('Failed to parse cached user: $e');
        }
      }

      final userModel = await _userRepository.getUserData(user.uid);
      final needsProfileOnboarding = userModel == null ||
          userModel.username == null ||
          userModel.username!.trim().isEmpty;
      if (needsProfileOnboarding) {
        state = AsyncData(
          AuthState(
            status: AuthStatus.needsOnboarding,
            authUser: user,
            userModel: userModel,
          ),
        );
      } else {
        await prefs.setString('cached_user_model_${user.uid}', jsonEncode(userModel.toMap()));
        state = AsyncData(
          AuthState(
            status: AuthStatus.authenticated,
            authUser: user,
            userModel: userModel,
          ),
        );
        // Sync FCM device token in the background once authenticated
        PushNotificationService.instance.syncDeviceToken();
      }
    } catch (e, st) {
      if (state.value?.userModel == null) {
        state = AsyncError(e, st);
      } else {
        print('Background fetch failed, keeping cached user data.');
      }
    }
  }

  Future<void> signInWithGoogle() async {
    state = const AsyncValue.loading();
    try {
      final user = await _authRepository.signInWithGoogle();
      if (user == null) {
        // User canceled sign-in
        state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
      } else {
        await _handleUserAuthenticated(user);
      }
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> signOut() async {
    final currentState = state.value;
    try {
      if (currentState?.authUser?.uid != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('cached_user_model_${currentState!.authUser!.uid}');
      }
      // Remove this device's FCM token while Firebase auth is still active
      await PushNotificationService.instance.unregisterDeviceToken();
      state = const AsyncValue.loading();
      await _authRepository.signOut();
      // Note: We don't manually set the state to unauthenticated here.
      // The _authRepository.authStateChanges listener will automatically
      // detect the sign-out and update the state safely.
    } catch (e, st) {
      // Revert to the previous authenticated state if sign-out fails
      if (currentState != null) {
        state = AsyncData(currentState);
      } else {
        state = AsyncError(e, st);
      }
      rethrow; // Rethrow so the UI can catch it (e.g., to show a Snackbar)
    }
  }

  Future<void> completeOnboarding(UserModel userModel) async {
    state = const AsyncValue.loading();
    try {
      await _userRepository.createUserData(userModel);
      final currentUser = _authRepository.currentUser;
      state = AsyncData(
        AuthState(
          status: AuthStatus.authenticated,
          authUser: currentUser,
          userModel: userModel,
        ),
      );
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  String? _activeVerificationId;
  String? _activeLinkingPhone;

  Future<void> verifyPhoneNumber(
    String phoneNumber, {
    required Function() onCodeSent,
    void Function(Exception e)? onVerificationFailed,
  }) async {
    try {
      await _authRepository.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        codeSent: (String verificationId, int? resendToken) {
          _activeVerificationId = verificationId;
          _activeLinkingPhone = phoneNumber;
          final baseState = state.value ?? const AuthState();
          state = AsyncData(
            baseState.copyWith(
              verificationId: verificationId,
              linkingPhoneNumber: phoneNumber,
            ),
          );
          onCodeSent();
        },
        verificationFailed: (Exception e) {
          if (onVerificationFailed != null) {
            onVerificationFailed(e);
          } else {
            state = AsyncError(e, StackTrace.current);
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _activeVerificationId = verificationId;
          _activeLinkingPhone = phoneNumber;
          final baseState = state.value ?? const AuthState();
          state = AsyncData(
            baseState.copyWith(
              verificationId: verificationId,
              linkingPhoneNumber: phoneNumber,
            ),
          );
        },
      );
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> verifyOtp(String smsCode) async {
    final prev = state.value;
    final verificationId = prev?.verificationId ?? _activeVerificationId;
    if (verificationId == null) {
      state = AsyncError(
        Exception("Verification ID not found. Please try sending OTP again."),
        StackTrace.current,
      );
      return;
    }

    // Clear any prior AsyncError while preserving verificationId for retries
    state = AsyncData(
      (prev ?? const AuthState()).copyWith(
        verificationId: verificationId,
        linkingPhoneNumber: prev?.linkingPhoneNumber ?? _activeLinkingPhone,
      ),
    );

    try {
      await _authRepository.signInWithPhoneCredential(verificationId, smsCode);
      final user = _authRepository.currentUser;
      if (user != null) {
        final userModel = await _userRepository.getUserData(user.uid);
        final needsProfileOnboarding = userModel == null ||
            userModel.username == null ||
            userModel.username!.trim().isEmpty;
        state = AsyncData(
          AuthState(
            status: needsProfileOnboarding
                ? AuthStatus.needsOnboarding
                : AuthStatus.authenticated,
            authUser: user,
            userModel: userModel,
          ),
        );
      }
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> linkPhoneNumber(String smsCode) async {
    final currentState = state.value;
    final verificationId =
        currentState?.verificationId ?? _activeVerificationId;
    if (verificationId == null) {
      throw Exception(
        "Verification ID not found. Please try sending OTP again.",
      );
    }

    try {
      final user = await _authRepository.linkPhoneCredential(
        verificationId,
        smsCode,
      );
      if (user != null && currentState != null) {
        var updatedUserModel = currentState.userModel;

        final phoneToSave =
            user.phoneNumber ??
            currentState.linkingPhoneNumber ??
            _activeLinkingPhone;

        if (phoneToSave != null &&
            phoneToSave.isNotEmpty &&
            updatedUserModel != null) {
          updatedUserModel = updatedUserModel.copyWith(
            phoneNumber: phoneToSave,
          );
          await _userRepository.updateUserData(updatedUserModel);
        }

        state = AsyncData(
          (state.value ?? const AuthState()).copyWith(
            authUser: user,
            userModel: updatedUserModel,
            linkingPhoneNumber: null, // clear it
          ),
        );
      }
    } catch (e) {
      if (currentState != null) {
        state = AsyncData(currentState); // Restore state so we don't log out
      }
      rethrow;
    }
  }

  Future<void> linkGoogleAccount() async {
    final currentState = state.value;
    try {
      final user = await _authRepository.linkGoogleCredential();
      if (user != null && currentState != null) {
        var updatedUserModel = currentState.userModel;
        if (user.email != null && updatedUserModel != null) {
          updatedUserModel = updatedUserModel.copyWith(email: user.email);
          await _userRepository.updateUserData(updatedUserModel);
        }
        state = AsyncData(
          (state.value ?? const AuthState()).copyWith(authUser: user, userModel: updatedUserModel),
        );
      }
    } catch (e) {
      print('Link Google Account Error: $e');
      if (currentState != null) {
        state = AsyncData(currentState); // Restore state so we don't log out
      }
      rethrow; // So the UI can catch and show a snackbar
    }
  }

  Future<void> updateProfile(UserModel updatedUser) async {
    final currentState = state.value;
    try {
      await _userRepository.updateUserData(updatedUser);
      if (currentState != null) {
        state = AsyncData((state.value ?? const AuthState()).copyWith(userModel: updatedUser));
      }
      // Force UI components listening to these streams to fetch the latest data from the API
      ref.invalidate(userStreamProvider(updatedUser.userId));
      ref.invalidate(userByIdProvider(updatedUser.userId));
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> refreshUser() async {
    final currentState = state.value;
    final currentUser = currentState?.authUser;
    if (currentUser == null) return;

    try {
      _userRepository.clearUserCache(currentUser.uid);
      final userModel = await _userRepository.getUserData(currentUser.uid);
      if (userModel != null && currentState != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            'cached_user_model_${currentUser.uid}',
            jsonEncode(userModel.toMap()),
          );
        } catch (_) {}
        state = AsyncData((state.value ?? const AuthState()).copyWith(userModel: userModel));
        ref.invalidate(userStreamProvider(currentUser.uid));
      }
    } catch (e) {
      print('Error refreshing user: $e');
    }
  }

  Future<Map<String, dynamic>?> waterGratitudeTree() async {
    final currentState = state.value;
    final currentUser = ref.read(currentUserProvider) ?? currentState?.userModel;
    if (currentUser == null) return null;

    final result = await _userRepository.waterGratitudeTree();
    if (result != null) {
      final updatedUser = currentUser.copyWith(
        gratitudeScore: (result['gratitudeScore'] as num?)?.toInt() ?? currentUser.gratitudeScore,
        hydrationStatus: result['hydrationStatus'] as String? ?? 'fresh',
        wateredToday: result['wateredToday'] as bool? ?? true,
        daysSinceWatered: (result['daysSinceWatered'] as num?)?.toInt() ?? 0,
      );
      _userRepository.clearUserCache(currentUser.userId);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'cached_user_model_${currentUser.userId}',
          jsonEncode(updatedUser.toMap()),
        );
      } catch (_) {}
      state = AsyncData((state.value ?? const AuthState()).copyWith(userModel: updatedUser));
      ref.invalidate(userStreamProvider(currentUser.userId));
    }
    return result;
  }

  final Set<String> _inFlightBookmarks = {};

  Future<void> toggleBookmark(String storyId) async {
    if (_inFlightBookmarks.contains(storyId)) return;
    final currentState = state.value;
    final baseUser = _inFlightBookmarks.isEmpty
        ? (ref.read(currentUserProvider) ?? currentState?.userModel)
        : (currentState?.userModel ?? ref.read(currentUserProvider));
    if (baseUser == null || currentState == null) return;

    _inFlightBookmarks.add(storyId);
    final updatedBookmarks = List<String>.from(baseUser.bookmarkedStories);
    final wasBookmarked = updatedBookmarks.contains(storyId);
    if (wasBookmarked) {
      updatedBookmarks.remove(storyId);
    } else {
      updatedBookmarks.add(storyId);
    }
    final updatedUser = baseUser.copyWith(bookmarkedStories: updatedBookmarks);

    state = AsyncData(currentState.copyWith(userModel: updatedUser));

    try {
      await _userRepository.toggleBookmark(baseUser.userId, storyId);
      _userRepository.clearUserCache(baseUser.userId);
      final latestUser = state.value?.userModel ?? updatedUser;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'cached_user_model_${baseUser.userId}',
          jsonEncode(latestUser.toMap()),
        );
      } catch (_) {}
      ref.invalidate(userStreamProvider(baseUser.userId));
    } catch (e) {
      // Revert only this story's bookmark bit so concurrent toggles stay intact
      final latestState = state.value;
      final latestUser = latestState?.userModel;
      if (latestState != null && latestUser != null) {
        final rolledBack = List<String>.from(latestUser.bookmarkedStories);
        if (wasBookmarked) {
          if (!rolledBack.contains(storyId)) rolledBack.add(storyId);
        } else {
          rolledBack.remove(storyId);
        }
        state = AsyncData(
          latestState.copyWith(
            userModel: latestUser.copyWith(bookmarkedStories: rolledBack),
          ),
        );
      }
      rethrow;
    } finally {
      _inFlightBookmarks.remove(storyId);
    }
  }

  Future<void> toggleFollow(String targetUserId) async {
    final currentState = state.value;
    final userModel = currentState?.userModel;
    if (userModel == null) return;

    try {
      // Actually perform the network request
      await _userRepository.toggleFollow(userModel.userId, targetUserId);

      // Invalidate target user so it refreshes in the background
      ref.invalidate(userStreamProvider(targetUserId));
      ref.invalidate(userByIdProvider(targetUserId));

      // Invalidate current user providers so active listeners refresh without blocking
      ref.invalidate(userStreamProvider(userModel.userId));
      ref.invalidate(userByIdProvider(userModel.userId));
    } catch (e) {
      // Revert on error
      if (currentState != null) {
        state = AsyncData(currentState);
      }
      print('Error toggling follow: $e');
    }
  }

  Future<void> applyForVerification() async {
    final currentUser = state.value?.userModel;
    if (currentUser == null) return;

    final updatedUser = currentUser.copyWith(appliedForVerification: true);
    await updateProfile(updatedUser);
  }

  Future<bool> isUsernameAvailable(String username) async {
    try {
      return await _userRepository.isUsernameAvailable(username);
    } catch (e) {
      print('Check username available error: $e');
      return false; // Assume unavailable on error
    }
  }

  Future<void> reauthenticateWithGoogle() async {
    try {
      await _authRepository.reauthenticateWithGoogle();
    } catch (e) {
      print('Reauthenticate Google error: $e');
      rethrow;
    }
  }

  Future<void> reauthenticateWithPhoneCredential(String smsCode) async {
    try {
      final verificationId = state.value?.verificationId;
      if (verificationId == null) {
        throw Exception("Verification ID is missing.");
      }
      await _authRepository.reauthenticateWithPhoneCredential(verificationId, smsCode);
      
      // Clear verification id
      state = AsyncValue.data(
        (state.value ?? const AuthState()).copyWith(
          verificationId: null,
          linkingPhoneNumber: null,
        ),
      );
    } catch (e) {
      print('Reauthenticate Phone error: $e');
      rethrow;
    }
  }

  Future<void> deleteAccount() async {
    final currentState = state.value;
    try {
      final fbUser = fb.FirebaseAuth.instance.currentUser;
      // Check recent login before wiping PostgreSQL so a stale session re-authenticates first
      final lastSignIn = fbUser?.metadata.lastSignInTime;
      if (fbUser != null &&
          lastSignIn != null &&
          DateTime.now().difference(lastSignIn).inMinutes >= 5) {
        throw fb.FirebaseAuthException(
          code: 'requires-recent-login',
          message: 'Please re-authenticate before deleting your account.',
        );
      }

      if (currentState?.authUser?.uid != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('cached_user_model_${currentState!.authUser!.uid}');
      }
      state = const AsyncValue.loading();

      // 1. Delete user data from backend (PostgreSQL, Vehicle QR PII, R2 files, Firestore chats & Firebase Auth)
      await _userRepository.deleteUserData();

      // 2. Ensure Firebase Authentication session is deleted/cleared on device
      try {
        await _authRepository.deleteAccount();
      } on fb.FirebaseAuthException catch (fbErr) {
        if (fbErr.code == 'user-not-found' ||
            fbErr.code == 'user-token-expired' ||
            fbErr.code == 'requires-recent-login') {
          await _authRepository.signOut();
        } else {
          rethrow;
        }
      }
    } catch (e, st) {
      if (currentState != null) {
        state = AsyncData(currentState);
      } else {
        state = AsyncError(e, st);
      }
      rethrow;
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AsyncValue<AuthState>>(() {
  return AuthNotifier();
});

final userStreamProvider = StreamProvider.autoDispose.family<UserModel?, String>((
  ref,
  userId,
) {
  final userRepository = ref.watch(userRepositoryProvider);
  return userRepository.getUserStream(userId);
});

// A convenient provider just to get the authenticated UserModel
final currentUserProvider = Provider<UserModel?>((ref) {
  final authState = ref.watch(authProvider).value;
  if (authState?.status == AuthStatus.authenticated &&
      authState?.authUser != null) {
    // Watch the real-time stream of the user's data, but prefer fresh
    // authState.userModel while userStream is loading/refreshing after mutations.
    final userStream = ref.watch(userStreamProvider(authState!.authUser!.uid));
    if (userStream.isLoading || userStream.isRefreshing) {
      return authState.userModel;
    }
    return userStream.value ?? authState.userModel;
  }
  return null;
});

// A provider to fetch any user's profile by ID
final userByIdProvider = userStreamProvider;

// A provider to fetch a list of users by their IDs
final getUsersByIdsProvider =
    FutureProvider.autoDispose.family<List<UserModel>, List<String>>((ref, userIds) {
      final userRepository = ref.watch(userRepositoryProvider);
      return userRepository.getUsersByIds(userIds);
    });

final isFollowingProvider = FutureProvider.autoDispose.family<bool, String>((
  ref,
  targetUid,
) async {
  final apiClient = ref.watch(apiClientProvider);
  try {
    final response = await apiClient.dio.get(
      '/api/users/$targetUid/is-following',
    );
    return response.data['isFollowing'] ?? false;
  } catch (e) {
    return false;
  }
});
