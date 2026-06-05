import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/storage_service.dart';

/// Auth state enum
enum AuthStatus { loading, authenticated, unauthenticated, needsOnboarding }

/// Auth state model
class AuthState {
  final AuthStatus status;
  final Map<String, dynamic>? user;
  final String? error;
  final List<Map<String, dynamic>> addresses;

  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.error,
    this.addresses = const [],
  });

  AuthState copyWith({
    AuthStatus? status,
    Map<String, dynamic>? user,
    String? error,
    List<Map<String, dynamic>>? addresses,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: error,
      addresses: addresses ?? this.addresses,
    );
  }
}

/// Auth state notifier — manages login, logout, and session checking.
class AuthNotifier extends StateNotifier<AuthState> {
  final ApiService _api;
  final StorageService _storage;

  AuthNotifier(this._api, this._storage) : super(const AuthState());

  // ─── Session Check ────────────────────────────────────────────────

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

  // ─── Login ───────────────────────────────────────────────────────

  /// Login via Swiggy OAuth 2.1 + PKCE (polling-based, works on all platforms).
  ///
  /// Flow:
  /// 1. Backend generates PKCE verifier + challenge, returns authorize URL + state.
  /// 2. Flutter opens Swiggy consent page in browser.
  /// 3. Swiggy redirects browser → our backend GET /auth/callback.
  /// 4. Backend completes token exchange, stores JWT+user keyed by state.
  /// 5. Flutter polls GET /auth/poll/:state every 1.5s until complete.
  /// 6. On success, JWT is stored locally and state is updated.
  Future<void> login() async {
    state = state.copyWith(status: AuthStatus.loading, error: null);

    try {
      // Step 1: Get Swiggy authorize URL from backend
      final loginData = await _api.login();
      final String authorizeUrl = loginData['url'];
      final String oauthState = loginData['state'];

      debugPrint('Auth: Opening Swiggy OAuth — $authorizeUrl');

      // Step 2: Open Swiggy consent page
      final uri = Uri.parse(authorizeUrl);
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!launched) {
        throw Exception('Could not launch Swiggy login page');
      }

      // Step 3: Poll the backend until the OAuth flow completes
      final result = await _pollForAuthResult(oauthState);

      // Step 4: Store JWT and user data
      final jwt = result['jwt'] as String;
      final user = result['user'] as Map<String, dynamic>;

      await _storage.saveJwt(jwt);
      await _storage.saveUserId(user['id']);

      // Step 5: Sync Swiggy addresses (non-blocking on failure)
      List<Map<String, dynamic>> addresses = [];
      try {
        final syncResult = await _api.syncAddresses();
        final rawAddresses = syncResult['addresses'] as List<dynamic>? ?? [];
        addresses = rawAddresses.cast<Map<String, dynamic>>();
        debugPrint('Auth: Synced ${addresses.length} addresses from Swiggy');
      } catch (e) {
        debugPrint('Auth: Address sync failed (non-fatal) — $e');
      }

      state = AuthState(
        status: AuthStatus.needsOnboarding,
        user: user,
        addresses: addresses,
      );
    } on TimeoutException {
      debugPrint('Auth: Login timed out');
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        error: 'Login timed out. Please try again.',
      );
    } catch (e) {
      debugPrint('Auth: Login failed — $e');
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: 'Login failed. Please try again.',
      );
    }
  }

  /// Poll GET /auth/poll/:state every 1.5 seconds until the backend
  /// returns a completed result (jwt + user), or until timeout.
  Future<Map<String, dynamic>> _pollForAuthResult(String oauthState) async {
    const pollInterval = Duration(milliseconds: 1500);
    const maxAttempts = 200; // 200 × 1.5s ≈ 5 minutes

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      await Future.delayed(pollInterval);

      try {
        final poll = await _api.pollAuth(oauthState);
        final status = poll['status'] as String?;

        if (status == 'complete') {
          return poll; // { status, jwt, user }
        }

        if (status == 'error') {
          throw Exception(poll['message'] ?? 'Authentication error');
        }

        // status == 'pending' → keep polling
        debugPrint('Auth: Polling... (attempt ${attempt + 1})');
      } catch (e) {
        if (e is! Exception || e.toString().contains('Authentication error')) {
          rethrow;
        }
        // Network hiccup — keep polling
        debugPrint('Auth: Poll network error (will retry) — $e');
      }
    }

    throw TimeoutException('Login timed out');
  }

  // ─── Onboarding & Logout ─────────────────────────────────────────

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

// ─── Providers ───────────────────────────────────────────────────────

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
