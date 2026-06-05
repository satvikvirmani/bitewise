import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/auth/auth_provider.dart';
import '../features/auth/splash_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/onboarding/onboarding_flow.dart';
import '../features/order/order_tab.dart';
import '../features/history/history_tab.dart';
import '../features/profile/profile_tab.dart';
import '../features/tracking/order_tracking_screen.dart';
import 'theme.dart';

/// GoRouter configuration with auth-aware redirects.
final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authProvider);

  return GoRouter(
    initialLocation: '/splash',
    debugLogDiagnostics: true,

    // ─── Redirect logic ────────────────────────────────────
    redirect: (context, state) {
      final isOnSplash = state.matchedLocation == '/splash';
      final isOnLogin = state.matchedLocation == '/login';
      final isOnOnboarding = state.matchedLocation == '/onboarding';
      final isCallback = state.uri.path == '/auth/callback';

      // If we are on the callback route, do NOT redirect away yet.
      // The deep link handler will process it and change the state.
      if (isCallback) return null;

      switch (authState.status) {
        case AuthStatus.loading:
          // Stay on splash while checking session
          return isOnSplash ? null : '/splash';

        case AuthStatus.unauthenticated:
          // Redirect to login if not authenticated
          return isOnLogin ? null : '/login';

        case AuthStatus.needsOnboarding:
          // Redirect to onboarding
          return isOnOnboarding ? null : '/onboarding';

        case AuthStatus.authenticated:
          // Redirect away from auth screens
          if (isOnSplash || isOnLogin || isOnOnboarding) {
            return '/order';
          }
          return null;
      }
    },

    // ─── Routes ────────────────────────────────────────────
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/auth/callback',
        builder: (context, state) => const Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingFlow(),
      ),

      // Main app shell with tab navigation
      ShellRoute(
        builder: (context, state, child) => _MainShell(child: child),
        routes: [
          GoRoute(
            path: '/order',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: OrderTab(),
            ),
          ),
          GoRoute(
            path: '/history',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: HistoryTab(),
            ),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ProfileTab(),
            ),
          ),
        ],
      ),

      // Full-screen routes (pushed over tabs)
      GoRoute(
        path: '/tracking/:orderId',
        builder: (context, state) => OrderTrackingScreen(
          orderId: state.pathParameters['orderId']!,
        ),
      ),
    ],
  );
});

// ─── Main Shell (Tab Bar) ────────────────────────────────────────

class _MainShell extends StatelessWidget {
  final Widget child;

  const _MainShell({required this.child});

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith('/order')) return 0;
    if (location.startsWith('/history')) return 1;
    if (location.startsWith('/profile')) return 2;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final index = _currentIndex(context);

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          HapticFeedback.selectionClick();
          switch (i) {
            case 0: context.go('/order');
            case 1: context.go('/history');
            case 2: context.go('/profile');
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu_outlined),
            selectedIcon: Icon(Icons.restaurant_menu_rounded),
            label: 'Order',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
        backgroundColor: Colors.white,
        indicatorColor: AppColors.primary.withValues(alpha: 0.12),
        elevation: 3,
      ),
    );
  }
}
