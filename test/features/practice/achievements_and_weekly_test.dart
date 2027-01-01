import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lexivora/app/router.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/utils/date_key.dart';
import 'package:lexivora/features/practice/application/achievement_providers.dart';
import 'package:lexivora/features/practice/application/matching_providers.dart';
import 'package:lexivora/features/practice/application/quiz_providers.dart';
import 'package:lexivora/features/practice/application/review_providers.dart';
import 'package:lexivora/features/practice/application/sentence_completion_providers.dart';
import 'package:lexivora/features/practice/application/streak_challenge_providers.dart';
import 'package:lexivora/features/practice/data/local_achievement_repository.dart';
import 'package:lexivora/features/practice/domain/achievements_and_weekly.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/learning_streak_and_challenge.dart';
import 'package:lexivora/features/practice/domain/quiz_models.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/practice/presentation/achievement_detail_screen.dart';
import 'package:lexivora/features/practice/presentation/progress_dashboard_screen.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/vocabulary/application/vocabulary_providers.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

QuizAttempt _makeQuizAttempt({
  required String attemptId,
  required String quizId,
  required DateTime completedAt,
  int score = 1,
  int total = 1,
}) {
  final answers = List<QuizAnswer>.generate(total, (index) {
    final correct = index < score;
    return QuizAnswer(
      questionId: 'q_$index',
      wordId: 'word_$index',
      word: 'word$index',
      selectedOptionId: correct ? 'opt_ok' : 'opt_bad',
      selectedLabel: correct ? 'Correct' : 'Wrong',
      correctOptionId: 'opt_ok',
      correctLabel: 'Correct',
      isCorrect: correct,
      explanation: 'Example explanation.',
    );
  });
  return QuizAttempt(
    attemptId: attemptId,
    quizId: quizId,
    completedAt: completedAt,
    score: score,
    totalQuestions: total,
    answers: answers,
  );
}

SpeakingAttempt _makeSpeakingAttempt({
  required String attemptId,
  required DateTime timestamp,
  bool completed = true,
}) {
  return SpeakingAttempt(
    attemptId: attemptId,
    exerciseId: 'ex_$attemptId',
    exerciseType: SpeakingExerciseType.wordPronunciation,
    learningLevel: LearningLevel.beginner,
    expectedText: 'hello',
    recognizedText: 'hello',
    timestamp: timestamp,
    transcriptionMatched: true,
    completed: completed,
    wordId: 'word_001',
  );
}

Future<void> _pumpAsync() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('AchievementEvaluator', () {
    test('has 17 unique achievement definitions with positive targets', () {
      final ids = kAchievementDefinitions.map((d) => d.id).toSet();
      expect(kAchievementDefinitions.length, 17);
      expect(ids.length, 17);
      for (final def in kAchievementDefinitions) {
        expect(def.title.trim(), isNotEmpty);
        expect(def.description.trim(), isNotEmpty);
        expect(def.unlockCondition.trim(), isNotEmpty);
        expect(def.target, greaterThan(0));
        expect(findAchievementById(def.id), same(def));
      }
      expect(findAchievementById('does_not_exist'), isNull);
    });

    test('evaluates all 17 unlock conditions accurately and idempotently', () {
      final t1 = DateTime(2026, 12, 10, 9, 0);
      final t2 = DateTime(2026, 12, 15, 18, 30);

      // Zero metrics unlock nothing.
      final none = AchievementEvaluator.computeUpdatedUnlocks(
        existing: const {},
        metrics: AchievementMetrics.zero,
        now: t1,
      );
      expect(none, isEmpty);

      // Partial metrics stay locked and report accurate ratios.
      const partialMetrics = AchievementMetrics(
        dailyVocabSessionsCompleted: 0,
        reviewedWordsCount: 25,
        qualifyingDaysCount: 0,
        bestStreak: 2,
        mcqSessionsCompleted: 0,
        matchingSessionsCompleted: 5,
        sentenceSessionsCompleted: 4,
        speakingExercisesCompleted: 0,
        challengeDaysCompleted: 0,
      );
      final stillNone = AchievementEvaluator.computeUpdatedUnlocks(
        existing: const {},
        metrics: partialMetrics,
        now: t1,
      );
      expect(stillNone, isEmpty);

      final partialList = AchievementEvaluator.buildProgressList(
        unlocked: stillNone,
        metrics: partialMetrics,
      );
      final wordBuilder = partialList.firstWhere(
        (p) => p.definition.id == 'vocab_reviewed_50',
      );
      expect(wordBuilder.isUnlocked, isFalse);
      expect(wordBuilder.clampedCurrent, 25);
      expect(wordBuilder.ratio, closeTo(0.5, 0.001));

      // Threshold step 1: unlock starter achievements at t1.
      const step1Metrics = AchievementMetrics(
        dailyVocabSessionsCompleted: 1,
        reviewedWordsCount: 50,
        qualifyingDaysCount: 1,
        bestStreak: 3,
        mcqSessionsCompleted: 1,
        matchingSessionsCompleted: 0,
        sentenceSessionsCompleted: 0,
        speakingExercisesCompleted: 1,
        challengeDaysCompleted: 1,
      );
      final step1Unlocked = AchievementEvaluator.computeUpdatedUnlocks(
        existing: const {},
        metrics: step1Metrics,
        now: t1,
      );
      expect(
        step1Unlocked.keys,
        containsAll([
          'vocab_first_session',
          'vocab_reviewed_50',
          'streak_1',
          'streak_3',
          'practice_first_quiz',
          'practice_first_speaking',
          'challenge_first_day',
        ]),
      );
      expect(step1Unlocked.length, 7);

      // Threshold step 2: unlock all 17 at t2 while preserving original t1 timestamps.
      const allMetrics = AchievementMetrics(
        dailyVocabSessionsCompleted: 30,
        reviewedWordsCount: 300,
        qualifyingDaysCount: 30,
        bestStreak: 30,
        mcqSessionsCompleted: 12,
        matchingSessionsCompleted: 10,
        sentenceSessionsCompleted: 10,
        speakingExercisesCompleted: 10,
        challengeDaysCompleted: 30,
      );
      final allUnlocked = AchievementEvaluator.computeUpdatedUnlocks(
        existing: step1Unlocked,
        metrics: allMetrics,
        now: t2,
      );
      expect(allUnlocked.length, 17);
      expect(allUnlocked['vocab_first_session']!.unlockedAt, t1);
      expect(allUnlocked['vocab_reviewed_50']!.unlockedAt, t1);
      expect(allUnlocked['vocab_reviewed_250']!.unlockedAt, t2);
      expect(allUnlocked['challenge_complete_30']!.unlockedAt, t2);

      // Re-evaluating with same metrics is a no-op returning the identical map.
      final again = AchievementEvaluator.computeUpdatedUnlocks(
        existing: allUnlocked,
        metrics: allMetrics,
        now: DateTime(2027, 1, 1),
      );
      expect(identical(again, allUnlocked), isTrue);

      // Progress clamps above target.
      final fullList = AchievementEvaluator.buildProgressList(
        unlocked: allUnlocked,
        metrics: allMetrics,
      );
      final master = fullList.firstWhere(
        (p) => p.definition.id == 'vocab_reviewed_250',
      );
      expect(master.isUnlocked, isTrue);
      expect(master.current, 300);
      expect(master.clampedCurrent, 250);
      expect(master.ratio, 1.0);
    });
  });

  group('WeeklyChallengeEvaluator & LocalWeekHelper', () {
    test('uses Monday 00:00 to Sunday 23:59 local calendar weeks', () {
      // 2026-12-28 is Monday, 2027-01-03 is Sunday (crosses year boundary!).
      final monday = DateTime(2026, 12, 28, 0, 0);
      final wednesday = DateTime(2026, 12, 30, 14, 0);
      final newYearsEve = DateTime(2026, 12, 31, 23, 59);
      final newYearsDay = DateTime(2027, 1, 1, 0, 0);
      final sunday = DateTime(2027, 1, 3, 23, 59);
      final nextMonday = DateTime(2027, 1, 4, 0, 0);

      final expectedWeekId = LocalWeekHelper.weekIdFor(monday);
      expect(expectedWeekId, 'week_2026-12-28');
      expect(LocalWeekHelper.weekIdFor(wednesday), expectedWeekId);
      expect(LocalWeekHelper.weekIdFor(newYearsEve), expectedWeekId);
      expect(LocalWeekHelper.weekIdFor(newYearsDay), expectedWeekId);
      expect(LocalWeekHelper.weekIdFor(sunday), expectedWeekId);
      expect(LocalWeekHelper.weekIdFor(nextMonday), 'week_2027-01-04');

      expect(LocalWeekHelper.remainingDaysAfterToday(monday), 6);
      expect(LocalWeekHelper.remainingDaysAfterToday(wednesday), 4);
      expect(LocalWeekHelper.remainingDaysAfterToday(sunday), 0);
      expect(LocalWeekHelper.remainingDaysAfterToday(nextMonday), 6);

      // Month transition inside a week (Nov 30 2026 is Monday, Dec 6 is Sunday).
      final nov30 = DateTime(2026, 11, 30, 9, 0);
      final dec6 = DateTime(2026, 12, 6, 23, 0);
      expect(LocalWeekHelper.weekIdFor(nov30), LocalWeekHelper.weekIdFor(dec6));

      // DST-safe calendar-day check (calendarDayDifference ignores hour drift).
      expect(
        LocalWeekHelper.isDateInWeek(
          activityDate: DateTime(2026, 11, 1, 23, 30),
          weekStartDateKey: '2026-10-26',
        ),
        isTrue,
      );
      expect(
        LocalWeekHelper.isDateInWeek(
          activityDate: DateTime(2026, 11, 2, 0, 0),
          weekStartDateKey: '2026-10-26',
        ),
        isFalse,
      );
    });

    test('increments idempotently, ignores wrong type or out-of-week dates, and rolls over cleanly', () {
      // Find a Monday whose deterministic challenge is practiceSession (target 3).
      var monday = DateTime(2026, 1, 5, 9, 0);
      while (LocalWeekHelper.challengeForWeek(monday).eventType !=
          WeeklyChallengeEventType.practiceSession) {
        monday = DateTime(monday.year, monday.month, monday.day + 7, 9, 0);
      }

      var state = WeeklyChallengeEvaluator.createForDate(monday);
      expect(
        state.definition.eventType,
        WeeklyChallengeEventType.practiceSession,
      );
      expect(state.targetCount, 3);
      expect(state.currentCount, 0);
      expect(state.isComplete, isFalse);

      // Wrong event type ignored.
      state = WeeklyChallengeEvaluator.recordEvent(
        current: state,
        eventType: WeeklyChallengeEventType.speakingExercise,
        eventId: 'spk_1',
        activityDate: monday,
        now: monday,
      );
      expect(state.currentCount, 0);

      // Out-of-week activity ignored.
      state = WeeklyChallengeEvaluator.recordEvent(
        current: state,
        eventType: WeeklyChallengeEventType.practiceSession,
        eventId: 'old_quiz',
        activityDate: DateTime(monday.year, monday.month, monday.day - 1),
        now: monday,
      );
      expect(state.currentCount, 0);

      // Matching event increments.
      state = WeeklyChallengeEvaluator.recordEvent(
        current: state,
        eventType: WeeklyChallengeEventType.practiceSession,
        eventId: 'quiz_1',
        activityDate: monday,
        now: monday,
      );
      expect(state.currentCount, 1);

      // Duplicate event ID ignored.
      state = WeeklyChallengeEvaluator.recordEvent(
        current: state,
        eventType: WeeklyChallengeEventType.practiceSession,
        eventId: 'quiz_1',
        activityDate: monday,
        now: monday,
      );
      expect(state.currentCount, 1);

      // Reach completion (target = 3).
      final tuesday = DateTime(
        monday.year,
        monday.month,
        monday.day + 1,
        10,
        0,
      );
      final sunday = DateTime(monday.year, monday.month, monday.day + 6, 20, 0);
      state = WeeklyChallengeEvaluator.recordEvent(
        current: state,
        eventType: WeeklyChallengeEventType.practiceSession,
        eventId: 'quiz_2',
        activityDate: tuesday,
        now: tuesday,
      );
      state = WeeklyChallengeEvaluator.recordEvent(
        current: state,
        eventType: WeeklyChallengeEventType.practiceSession,
        eventId: 'quiz_3',
        activityDate: sunday,
        now: sunday,
      );
      expect(state.isComplete, isTrue);
      expect(state.completedAt, sunday);
      expect(state.clampedCount, 3);

      // Next week rolls over cleanly to a new weekId with 0 events.
      final nextMonday = DateTime(
        monday.year,
        monday.month,
        monday.day + 7,
        8,
        0,
      );
      final rolled = WeeklyChallengeEvaluator.ensureCurrentWeek(
        current: state,
        now: nextMonday,
      );
      expect(rolled.weekId, isNot(state.weekId));
      expect(rolled.currentCount, 0);
      expect(rolled.isComplete, isFalse);
    });
  });

  group('LocalAchievementRepository persistence & corruption safety', () {
    test(
      'preserves corrupt JSON without overwriting and skips malformed siblings',
      () async {
        final prefs = FakePreferencesService();
        const corruptAchievements = '{not valid json';
        const corruptWeekly = '["wrong_root_type"]';
        await prefs.saveAchievementsJson(corruptAchievements);
        await prefs.saveWeeklyChallengeJson(corruptWeekly);

        final repo = LocalAchievementRepository(preferencesService: prefs);

        expect(repo.readUnlockedSync, throwsA(isA<StorageFailure>()));
        expect(repo.readWeeklyChallengeSync, throwsA(isA<StorageFailure>()));
        await expectLater(
          repo.saveUnlocked({
            'vocab_first_session': UnlockedAchievement(
              achievementId: 'vocab_first_session',
              unlockedAt: DateTime(2026, 12, 10),
            ),
          }),
          throwsA(isA<StorageFailure>()),
        );
        await expectLater(
          repo.recordWeeklyEvent(
            eventType: WeeklyChallengeEventType.activeDay,
            eventId: 'active_day_2026-12-10',
            activityDate: DateTime(2026, 12, 10),
            now: DateTime(2026, 12, 10),
          ),
          throwsA(isA<StorageFailure>()),
        );

        // Original corrupt payloads must remain untouched.
        expect(prefs.getAchievementsJson(), corruptAchievements);
        expect(prefs.getWeeklyChallengeJson(), corruptWeekly);

        // Malformed sibling entry is skipped while valid record is preserved.
        final validRecord = UnlockedAchievement(
          achievementId: 'streak_1',
          unlockedAt: DateTime(2026, 12, 11, 9, 0),
        );
        await prefs.saveAchievementsJson(
          jsonEncode([
            {'achievementId': '', 'unlockedAt': 'bad-date'},
            'not-a-map',
            validRecord.toMap(),
          ]),
        );
        final parsed = repo.readUnlockedSync();
        expect(parsed.keys, ['streak_1']);
        expect(parsed['streak_1']!.unlockedAt, validRecord.unlockedAt);
      },
    );

    test(
      'serializes concurrent writes and persists across repository restarts',
      () async {
        final prefs = FakePreferencesService();
        final repo1 = LocalAchievementRepository(preferencesService: prefs);
        final now = DateTime(2026, 12, 30, 10, 0);

        // Concurrent unlocked saves merge without losing either entry.
        await Future.wait([
          repo1.saveUnlocked({
            'streak_1': UnlockedAchievement(
              achievementId: 'streak_1',
              unlockedAt: now,
            ),
          }),
          repo1.saveUnlocked({
            'practice_first_quiz': UnlockedAchievement(
              achievementId: 'practice_first_quiz',
              unlockedAt: now,
            ),
          }),
        ]);

        // Simulate restart with a new repository instance over same storage.
        final repo2 = LocalAchievementRepository(preferencesService: prefs);
        final restored = repo2.readUnlockedSync();
        expect(restored.keys, containsAll(['streak_1', 'practice_first_quiz']));

        // Find a Monday whose challenge is activeDay and record concurrently.
        var monday = DateTime(2026, 1, 5, 9, 0);
        while (LocalWeekHelper.challengeForWeek(monday).eventType !=
            WeeklyChallengeEventType.activeDay) {
          monday = DateTime(monday.year, monday.month, monday.day + 7, 9, 0);
        }
        await Future.wait([
          repo2.recordWeeklyEvent(
            eventType: WeeklyChallengeEventType.activeDay,
            eventId: 'active_day_1',
            activityDate: monday,
            now: monday,
          ),
          repo2.recordWeeklyEvent(
            eventType: WeeklyChallengeEventType.activeDay,
            eventId: 'active_day_2',
            activityDate: DateTime(monday.year, monday.month, monday.day + 1),
            now: monday,
          ),
          repo2.recordWeeklyEvent(
            eventType: WeeklyChallengeEventType.activeDay,
            eventId: 'active_day_1', // duplicate
            activityDate: monday,
            now: monday,
          ),
        ]);

        final repo3 = LocalAchievementRepository(preferencesService: prefs);
        final weekly = repo3.readWeeklyChallengeSync();
        expect(weekly, isNotNull);
        expect(weekly!.currentCount, 2);
        expect(weekly.countedEventIds, {'active_day_1', 'active_day_2'});
      },
    );
  });

  group('Provider integration across learning activities', () {
    test('daily vocabulary, quiz, matching, sentence, speaking, and SR reviews trigger achievements without breaking existing state', () async {
      final prefs = FakePreferencesService(
        hasCompletedOnboarding: true,
        learningLevelKey: LearningLevel.beginner.name,
      );
      final now = DateTime(2026, 12, 30, 10, 0);
      final dateKey = DateKey.fromLocalDate(now);

      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => now),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
          speechRecognitionServiceProvider.overrideWithValue(
            FakeSpeechRecognitionService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Load initial providers.
      final session = await container.read(dailySessionProvider.future);
      expect(session.words.length, 10);

      // Complete all 10 daily vocabulary words.
      final dailyNotifier = container.read(dailySessionProvider.notifier);
      for (final word in session.words) {
        await dailyNotifier.toggleWordCompleted(word.id);
      }
      await _pumpAsync();

      expect(
        container.read(thirtyDayChallengeProvider).hasCompletedOnDate(dateKey),
        isTrue,
      );
      expect(container.read(effectiveStreakProvider).currentStreak, 1);

      var unlocked = container.read(unlockedAchievementsProvider);
      expect(
        unlocked.keys,
        containsAll(['vocab_first_session', 'streak_1', 'challenge_first_day']),
      );

      // Record a flashcard SR review and verify SR record remains intact.
      await container
          .read(reviewRecordsProvider.notifier)
          .recordReview(
            wordId: session.words.first.id,
            rating: ReviewRating.good,
          );
      await _pumpAsync();
      final records = await container.read(reviewRecordsProvider.future);
      expect(records[session.words.first.id]!.timesReviewed, 1);
      expect(container.read(achievementMetricsProvider).reviewedWordsCount, 1);

      // Complete an MCQ quiz via QuizSessionController.
      final quizNotifier = container.read(quizSessionProvider.notifier);
      quizNotifier.startQuiz(
        words: kStarterVocabularyWords,
        preferredLevel: LearningLevel.beginner,
        maxQuestions: 4,
      );
      final quizState = container.read(quizSessionProvider);
      for (var i = 0; i < quizState.totalQuestions; i++) {
        final q = container.read(quizSessionProvider).currentQuestion!;
        quizNotifier.submitAnswer(q.correctOptionId);
        await quizNotifier.advanceOrFinish();
      }
      await _pumpAsync();

      unlocked = container.read(unlockedAchievementsProvider);
      expect(unlocked.containsKey('practice_first_quiz'), isTrue);

      // Save 10 matching and 10 sentence attempts directly and re-evaluate.
      final attemptsNotifier = container.read(quizAttemptsProvider.notifier);
      for (var i = 0; i < 10; i++) {
        await attemptsNotifier.saveAttempt(
          _makeQuizAttempt(
            attemptId: 'match_attempt_$i',
            quizId: 'match_test_$i',
            completedAt: now,
          ),
        );
        await attemptsNotifier.saveAttempt(
          _makeQuizAttempt(
            attemptId: 'sentence_attempt_$i',
            quizId: 'sentence_test_$i',
            completedAt: now,
          ),
        );
      }
      await container
          .read(unlockedAchievementsProvider.notifier)
          .evaluateAndPersist();
      unlocked = container.read(unlockedAchievementsProvider);
      expect(unlocked.containsKey('practice_matching_10'), isTrue);
      expect(unlocked.containsKey('practice_sentence_10'), isTrue);

      // Complete a speaking exercise via SpeakingAttemptsNotifier.
      await container
          .read(speakingAttemptsProvider.notifier)
          .saveAttempt(
            _makeSpeakingAttempt(attemptId: 'spk_1', timestamp: now),
          );
      await container
          .read(unlockedAchievementsProvider.notifier)
          .evaluateAndPersist();
      unlocked = container.read(unlockedAchievementsProvider);
      expect(unlocked.containsKey('practice_first_speaking'), isTrue);

      // Simulate missing a week: rolling over weekly challenge preserves
      // unlocked achievements, bestStreak, and 30-day challenge progress.
      final futureDate = DateTime(2027, 2, 15, 9, 0);
      final rolledWeekly = WeeklyChallengeEvaluator.ensureCurrentWeek(
        current: container.read(weeklyChallengeProvider),
        now: futureDate,
      );
      expect(rolledWeekly.currentCount, 0);
      expect(
        container.read(unlockedAchievementsProvider).length,
        unlocked.length,
      );
      expect(container.read(effectiveStreakProvider).bestStreak, 1);
      expect(container.read(thirtyDayChallengeProvider).completedCount, 1);

      // Confirm matching and sentence notifier symbols are still wired cleanly.
      expect(container.read(matchingSessionProvider).isComplete, isFalse);
      expect(
        container.read(sentenceCompletionSessionProvider).isComplete,
        isFalse,
      );
      expect(container.read(speakingSessionProvider).currentExercise, isNull);
    });
  });

  group('Progress dashboard & Achievement detail widgets', () {
    Widget buildRoutedApp({
      required FakePreferencesService prefs,
      required DateTime now,
      String initialLocation = AppRoutes.progress,
    }) {
      final router = GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: AppRoutes.progress,
            builder: (_, _) => const ProgressDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.achievementDetail,
            builder: (_, state) => AchievementDetailScreen(
              achievementId: state.pathParameters['achievementId'] ?? '',
            ),
          ),
          GoRoute(
            path: AppRoutes.challenge,
            builder: (_, _) => const Scaffold(body: Text('Challenge screen')),
          ),
          GoRoute(
            path: AppRoutes.speakingHistory,
            builder: (_, _) => const Scaffold(body: Text('Speaking history')),
          ),
        ],
      );

      return ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => now),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      );
    }

    testWidgets(
      'renders empty weekly challenge and locked achievements cleanly at 360x640 with 1.3x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          learningLevelKey: LearningLevel.beginner.name,
        );
        final wednesday = DateTime(2026, 12, 30, 10, 0);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: buildRoutedApp(prefs: prefs, now: wednesday),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Weekly challenge'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Weekly challenge'), findsOneWidget);
        expect(find.text('4 days left this week'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Achievements'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('0 / 17 unlocked'), findsOneWidget);
        expect(find.text('First Words'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows completed weekly challenge, unlocked badge, and navigates to achievement detail',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final monday = DateTime(2026, 12, 28, 9, 0);
        final prefs = FakePreferencesService(
          hasCompletedOnboarding: true,
          learningLevelKey: LearningLevel.beginner.name,
        );

        // Pre-seed completed weekly challenge for the week of 2026-12-28.
        final def = LocalWeekHelper.challengeForWeek(monday);
        final completedWeekly = WeeklyChallengeState(
          weekId: LocalWeekHelper.weekIdFor(monday),
          weekStartDateKey: DateKey.fromLocalDate(monday),
          challengeId: def.id,
          countedEventIds: Set<String>.from(
            List<String>.generate(def.target, (i) => 'ev_$i'),
          ),
          completedAt: monday,
        );
        await prefs.saveWeeklyChallengeJson(
          jsonEncode(completedWeekly.toMap()),
        );

        // Pre-seed 1 unlocked achievement and 1 challenge day so detail shows progress.
        await prefs.saveAchievementsJson(
          jsonEncode([
            UnlockedAchievement(
              achievementId: 'vocab_first_session',
              unlockedAt: monday,
            ).toMap(),
          ]),
        );
        await prefs.saveThirtyDayChallengeJson(
          jsonEncode(
            ThirtyDayChallengeState(
              startedDateKey: DateKey.fromLocalDate(monday),
              completedDays: [
                ChallengeDayRecord(
                  dayNumber: 1,
                  completedDateKey: DateKey.fromLocalDate(monday),
                ),
              ],
            ).toMap(),
          ),
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: buildRoutedApp(prefs: prefs, now: monday),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Completed'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Completed'), findsOneWidget);
        expect(find.text('Goal reached for this week'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('1 / 17 unlocked'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('1 / 17 unlocked'), findsOneWidget);

        // Ensure card is visible before tapping to open detail view.
        await tester.scrollUntilVisible(
          find.text('First Words'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('First Words'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('First Words'));
        await tester.pumpAndSettle();

        expect(find.byType(AchievementDetailScreen), findsOneWidget);
        expect(find.text('Unlocked'), findsOneWidget);
        expect(find.text('1 / 1'), findsOneWidget);
        expect(
          find.text('Complete 1 daily vocabulary session (10 words).'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('shows not-found state for an unknown achievement ID', (
      tester,
    ) async {
      final prefs = FakePreferencesService(hasCompletedOnboarding: true);
      await tester.pumpWidget(
        buildRoutedApp(
          prefs: prefs,
          now: DateTime(2026, 12, 30, 10, 0),
          initialLocation: AppRoutes.achievementDetailPath('missing_id'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Achievement not found'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
