import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_links/app_links.dart';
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

  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  String? _pendingCodeVerifier;

  AuthNotifier(this._api, this._storage) : super(const AuthState()) {
    _initDeepLinks();
  }

  void _initDeepLinks() {
    _appLinks = AppLinks();
    
    _linkSubscription = _appLinks.uriLinkStream.listen((Uri? uri) {
      if (uri != null) {
        _handleDeepLink(uri);
      }
    }, onError: (err) {
      debugPrint('Auth: Deep link error - $err');
    });

    _appLinks.getInitialLink().then((Uri? uri) {
      if (uri != null) {
        _handleDeepLink(uri);
      }
    });
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  Future<void> _handleDeepLink(Uri uri) async {
    debugPrint('Auth: Received deep link: $uri');
    final isCustomScheme = uri.scheme == 'bitewise' && uri.host == 'auth' && uri.path == '/callback';
    final isLocalhost = (uri.scheme == 'http' || uri.scheme == 'https') && uri.path == '/auth/callback';
    
    debugPrint('Auth: isLocalhost=$isLocalhost, isCustomScheme=$isCustomScheme');

    if (isCustomScheme || isLocalhost) {
      final code = uri.queryParameters['code'];
      final stateStr = uri.queryParameters['state'];
      
      debugPrint('Auth: code=$code, state=$stateStr');

      if (code != null && stateStr != null) {
        try {
          state = const AuthState(status: AuthStatus.loading);
          
          final result = await _api.authCallback(
            code: code,
            state: stateStr,
          );
          
          final jwt = result['jwt'] as String;
          final user = result['user'] as Map<String, dynamic>;

          await _storage.saveJwt(jwt);
          await _storage.saveUserId(user['id']);

          state = AuthState(
            status: AuthStatus.needsOnboarding,
            user: user,
          );
        } catch (e) {
          debugPrint('Auth: Callback exchange failed - $e');
          state = const AuthState(status: AuthStatus.unauthenticated, error: 'Login failed during code exchange.');
        }
      } else {
        // If code or state is missing, fallback to unauthenticated
        state = const AuthState(status: AuthStatus.unauthenticated, error: 'Invalid login redirect');
      }
    }
  }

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

  /// Login via Swiggy OAuth (PKCE).
  Future<void> login() async {
    try {
      state = const AuthState(status: AuthStatus.loading);
      
      // Hit backend to generate OAuth URL
      final authData = await _api.login();
      final urlString = authData['url'];
      
      final uri = Uri.parse(urlString);
      
      if (await canLaunchUrl(uri)) {
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        // We stay in loading state while browser is open.
        // The deep link handler will take over when we return.
      } else {
        throw Exception('Could not launch browser');
      }
    } catch (e) {
      debugPrint('Auth: Login failed — $e');
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        error: 'Login failed. Please try again.',
      );
      _pendingCodeVerifier = null;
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
