import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/state_views.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/splash/presentation/splash_screen.dart';
import '../features/vocabulary/presentation/today_screen.dart';
import '../features/vocabulary/presentation/vocabulary_list_screen.dart';
import '../features/vocabulary/presentation/word_detail_screen.dart';
import 'main_shell.dart';

/// Centralized route paths for Lexivora.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String today = '/today';
  static const String vocabulary = '/vocabulary';
  static const String wordDetail = '/vocabulary/:wordId';

  static String wordDetailPath(String wordId) => '/vocabulary/$wordId';
}

/// Application router provided via Riverpod so redirects and tests can
/// override state cleanly.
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
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.today,
                name: 'today',
                builder: (context, state) => const TodayScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.vocabulary,
                name: 'vocabulary',
                builder: (context, state) => const VocabularyListScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.wordDetail,
        name: 'wordDetail',
        builder: (context, state) =>
            WordDetailScreen(wordId: state.pathParameters['wordId'] ?? ''),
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
