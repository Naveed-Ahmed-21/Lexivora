import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/state_views.dart';
import '../features/onboarding/presentation/foundation_ready_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/splash/presentation/splash_screen.dart';

/// Centralized route paths for Lexivora.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String foundationReady = '/foundation-ready';
}

/// Application router provided via Riverpod so redirects and tests can
/// override state cleanly in future milestones.
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        name: 'onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.foundationReady,
        name: 'foundationReady',
        builder: (context, state) => const FoundationReadyScreen(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: AppErrorView(
        title: 'Page not found',
        message: 'We could not open that screen. Return to the start.',
        retryLabel: 'Go to start',
        onRetry: () => context.go(AppRoutes.splash),
      ),
    ),
  );
});
