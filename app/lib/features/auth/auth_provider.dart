import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/storage_service.dart';

/// Auth state enum
enum AuthStatus { loading, authenticated, unauthenticated, needsOnboarding }

/// Auth state model
class AuthState {
  final AuthStatus status;
  final Map<String, dynamic>? user;
  final String? error;

  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.error,
  });

  AuthState copyWith({
    AuthStatus? status,
    Map<String, dynamic>? user,
    String? error,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: error,
    );
  }
}

/// Auth state notifier — manages login, logout, and session checking.
class AuthNotifier extends StateNotifier<AuthState> {
  final ApiService _api;
  final StorageService _storage;

  AuthNotifier(this._api, this._storage) : super(const AuthState());

  /// Check existing session on app launch.
  Future<void> checkSession() async {
    state = const AuthState(status: AuthStatus.loading);

    try {
      final jwt = await _storage.getJwt();
      if (jwt == null) {
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }

      // Verify token with backend
      final response = await _api.getMe();
      final user = response['user'];

      // Check if onboarding is complete
      final onboardingDone = await _storage.isOnboardingComplete();

      state = AuthState(
        status: onboardingDone ? AuthStatus.authenticated : AuthStatus.needsOnboarding,
        user: user,
      );
    } catch (e) {
      debugPrint('Auth: Session check failed — $e');
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  /// Login via Swiggy OAuth (stubbed).
  Future<void> login() async {
    state = state.copyWith(status: AuthStatus.loading);

    try {
      // Step 1: Get auth URL (stubbed)
      await _api.login();

      // Step 2: Since OAuth is stubbed, directly call callback with mock code
      // In production, flutter_appauth would handle the OAuth flow
      final result = await _api.authCallback(
        code: 'mock_auth_code',
        codeVerifier: 'mock_verifier',
      );

      // Step 3: Store JWT and user data
      final jwt = result['jwt'] as String;
      final user = result['user'] as Map<String, dynamic>;

      await _storage.saveJwt(jwt);
      await _storage.saveUserId(user['id']);

      state = AuthState(
        status: AuthStatus.needsOnboarding,
        user: user,
      );
    } catch (e) {
      debugPrint('Auth: Login failed — $e');
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: 'Login failed. Please try again.',
      );
    }
  }

  /// Complete onboarding.
  Future<void> completeOnboarding() async {
    await _storage.setOnboardingComplete();
    state = state.copyWith(status: AuthStatus.authenticated);
  }

  /// Logout.
  Future<void> logout() async {
    try {
      await _api.logout();
    } catch (e) {
      debugPrint('Auth: Logout API call failed — $e');
    }
    await _storage.clearAll();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

// ─── Providers ─────────────────────────────────────────────────────

final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageService();
});

final apiServiceProvider = Provider<ApiService>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return ApiService(storage);
});

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final api = ref.watch(apiServiceProvider);
  final storage = ref.watch(storageServiceProvider);
  return AuthNotifier(api, storage);
});
