import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/state_views.dart';
import '../features/ai_backend/presentation/ai_roleplay_screen.dart';
import '../features/ai_backend/presentation/ai_settings_screen.dart';
import '../features/auth/presentation/account_screen.dart';
import '../features/auth/presentation/auth_entry_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/onboarding/presentation/placement_assessment_screen.dart';
import '../features/practice/presentation/achievement_detail_screen.dart';
import '../features/practice/presentation/flashcard_session_screen.dart';
import '../features/practice/presentation/learning_level_screen.dart';
import '../features/practice/presentation/matching_session_screen.dart';
import '../features/practice/presentation/practice_home_screen.dart';
import '../features/practice/presentation/progress_dashboard_screen.dart';
import '../features/practice/presentation/quiz_session_screen.dart';
import '../features/practice/presentation/sentence_completion_screen.dart';
import '../features/practice/presentation/session_detail_screen.dart';
import '../features/practice/presentation/thirty_day_challenge_screen.dart';
import '../features/settings/presentation/about_screen.dart';
import '../features/notifications/presentation/notification_settings_screen.dart';
import '../features/settings/presentation/privacy_policy_screen.dart';
import '../features/settings/presentation/profile_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/settings/presentation/terms_screen.dart';
import '../features/speaking/presentation/accent_selection_screen.dart';
import '../features/speaking/presentation/speaking_exercise_selection_screen.dart';
import '../features/speaking/presentation/speaking_history_screen.dart';
import '../features/speaking/presentation/speaking_home_screen.dart';
import '../features/speaking/presentation/speaking_session_screen.dart';
import '../features/splash/presentation/splash_screen.dart';
import '../features/vocabulary/presentation/meaning_language_screen.dart';
import '../features/vocabulary/presentation/today_screen.dart';
import '../features/vocabulary/presentation/vocabulary_list_screen.dart';
import '../features/vocabulary/presentation/word_detail_screen.dart';
import 'main_shell.dart';

/// Centralized route paths for Lexivora.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String authEntry = '/auth';
  static const String onboarding = '/onboarding';
  static const String placementAssessment = '/onboarding/assessment';
  static const String today = '/today';
  static const String vocabulary = '/vocabulary';
  static const String practice = '/practice';
  static const String learningLevel = '/practice/level';
  static const String meaningLanguage = '/practice/meaning-language';
  static const String flashcards = '/practice/flashcards';
  static const String quiz = '/practice/quiz';
  static const String matching = '/practice/matching';
  static const String sentenceCompletion = '/practice/sentences';
  static const String progress = '/practice/progress';
  static const String challenge = '/practice/challenge';
  static const String sessionDetail = '/practice/progress/session/:attemptId';
  static const String achievementDetail =
      '/practice/progress/achievement/:achievementId';
  static const String speaking = '/speaking';
  static const String speakingAccent = '/speaking/accent';
  static const String speakingExercises = '/speaking/exercises/:type';
  static const String speakingSession = '/speaking/session';
  static const String speakingHistory = '/speaking/history';
  static const String aiRoleplay = '/speaking/ai-roleplay/:scenario';
  static const String aiSettings = '/settings/ai';
  static const String notifications = '/settings/notifications';
  static const String account = '/account';
  static const String settings = '/settings';
  static const String profile = '/profile';
  static const String privacyPolicy = '/settings/privacy';
  static const String terms = '/settings/terms';
  static const String about = '/settings/about';

  static String aiRoleplayPath(String scenarioKey) =>
      '/speaking/ai-roleplay/$scenarioKey';

  static String speakingExercisesPath(String typeKey) =>
      '/speaking/exercises/$typeKey';

  static String sessionDetailPath(String attemptId) =>
      '/practice/progress/session/$attemptId';

  static String achievementDetailPath(String achievementId) =>
      '/practice/progress/achievement/$achievementId';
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
      GoRoute(
        path: AppRoutes.placementAssessment,
        name: 'placementAssessment',
        builder: (context, state) => const PlacementAssessmentScreen(),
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
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.practice,
                name: 'practice',
                builder: (context, state) => const PracticeHomeScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.learningLevel,
        name: 'learningLevel',
        builder: (context, state) => const LearningLevelScreen(),
      ),
      GoRoute(
        path: AppRoutes.meaningLanguage,
        name: 'meaningLanguage',
        builder: (context, state) => const MeaningLanguageScreen(),
      ),
      GoRoute(
        path: AppRoutes.flashcards,
        name: 'flashcards',
        builder: (context, state) => const FlashcardSessionScreen(),
      ),
      GoRoute(
        path: AppRoutes.quiz,
        name: 'quiz',
        builder: (context, state) => const QuizSessionScreen(),
      ),
      GoRoute(
        path: AppRoutes.matching,
        name: 'matching',
        builder: (context, state) => const MatchingSessionScreen(),
      ),
      GoRoute(
        path: AppRoutes.sentenceCompletion,
        name: 'sentenceCompletion',
        builder: (context, state) => const SentenceCompletionScreen(),
      ),
      GoRoute(
        path: AppRoutes.progress,
        name: 'progress',
        builder: (context, state) => const ProgressDashboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.challenge,
        name: 'challenge',
        builder: (context, state) => const ThirtyDayChallengeScreen(),
      ),
      GoRoute(
        path: AppRoutes.speaking,
        name: 'speaking',
        builder: (context, state) => const SpeakingHomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.speakingAccent,
        name: 'speakingAccent',
        builder: (context, state) => const AccentSelectionScreen(),
      ),
      GoRoute(
        path: AppRoutes.speakingExercises,
        name: 'speakingExercises',
        builder: (context, state) => SpeakingExerciseSelectionScreen(
          exerciseTypeKey: state.pathParameters['type'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.speakingSession,
        name: 'speakingSession',
        builder: (context, state) => const SpeakingSessionScreen(),
      ),
      GoRoute(
        path: AppRoutes.speakingHistory,
        name: 'speakingHistory',
        builder: (context, state) => const SpeakingHistoryScreen(),
      ),
      GoRoute(
        path: AppRoutes.aiRoleplay,
        name: 'aiRoleplay',
        builder: (context, state) => AiRoleplayScreen(
          scenarioKey: state.pathParameters['scenario'] ?? 'everyday',
        ),
      ),
      GoRoute(
        path: AppRoutes.aiSettings,
        name: 'aiSettings',
        builder: (context, state) => const AiSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        name: 'notifications',
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.authEntry,
        name: 'authEntry',
        builder: (context, state) => const AuthEntryScreen(),
      ),
      GoRoute(
        path: AppRoutes.account,
        name: 'account',
        builder: (context, state) {
          final mode = state.uri.queryParameters['mode'];
          return AccountScreen(initialRegisterMode: mode == 'register');
        },
      ),
      GoRoute(
        path: AppRoutes.settings,
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.privacyPolicy,
        name: 'privacyPolicy',
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: AppRoutes.terms,
        name: 'terms',
        builder: (context, state) => const TermsScreen(),
      ),
      GoRoute(
        path: AppRoutes.about,
        name: 'about',
        builder: (context, state) => const AboutScreen(),
      ),
      GoRoute(
        path: AppRoutes.sessionDetail,
        name: 'sessionDetail',
        builder: (context, state) => SessionDetailScreen(
          attemptId: state.pathParameters['attemptId'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.achievementDetail,
        name: 'achievementDetail',
        builder: (context, state) => AchievementDetailScreen(
          achievementId: state.pathParameters['achievementId'] ?? '',
        ),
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
