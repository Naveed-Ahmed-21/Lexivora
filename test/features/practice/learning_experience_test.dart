import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/features/practice/application/recommendation_providers.dart';
import 'package:lexivora/features/practice/domain/learning_journey.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/domain/learning_recommendations.dart';
import 'package:lexivora/features/practice/domain/progress_analytics.dart';
import 'package:lexivora/features/practice/domain/quiz_models.dart';
import 'package:lexivora/features/practice/domain/review_record.dart';
import 'package:lexivora/features/practice/domain/spaced_repetition_scheduler.dart';
import 'package:lexivora/features/practice/domain/vocabulary_mastery.dart';
import 'package:lexivora/features/practice/presentation/progress_dashboard_screen.dart';
import 'package:lexivora/features/practice/presentation/thirty_day_challenge_screen.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/features/vocabulary/presentation/today_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

VocabularyWord _word(String id, String text, WordDifficulty difficulty) {
  return VocabularyWord(
    id: id,
    word: text,
    normalizedWord: text.toLowerCase(),
    partOfSpeech: 'verb',
    definition: 'Definition of $text.',
    examples: ['Example using $text.'],
    difficulty: difficulty,
  );
}

QuizAttempt _quiz(
  String id,
  DateTime completedAt, {
  int score = 1,
  int total = 2,
}) {
  return QuizAttempt(
    attemptId: id,
    quizId: 'mcq_$id',
    completedAt: completedAt,
    score: score,
    totalQuestions: total,
    answers: [
      for (var i = 0; i < total; i++)
        QuizAnswer(
          questionId: 'q$i',
          wordId: 'w$i',
          word: 'word$i',
          selectedOptionId: i < score ? 'a' : 'b',
          selectedLabel: 'A',
          correctOptionId: 'a',
          correctLabel: 'A',
          isCorrect: i < score,
          explanation: 'Exp.',
        ),
    ],
  );
}

SpeakingAttempt _speaking(
  String id,
  DateTime ts, {
  int? durationMs,
  String? sessionId,
}) {
  return SpeakingAttempt(
    attemptId: id,
    exerciseId: 'ex_$id',
    exerciseType: SpeakingExerciseType.sentenceSpeaking,
    learningLevel: LearningLevel.intermediate,
    expectedText: 'Hello world',
    recognizedText: 'Hello world',
    timestamp: ts,
    transcriptionMatched: true,
    completed: true,
    durationMs: durationMs,
    sessionId: sessionId,
  );
}

void main() {
  group('VocabularyMasteryClassifier', () {
    test(
      'classifies New, Learning, Familiar, Mastered, and post-lapse accurately',
      () {
        expect(
          VocabularyMasteryClassifier.classify(null),
          VocabularyMasteryLevel.isNew,
        );
        expect(
          VocabularyMasteryClassifier.classify(
            const ReviewRecord(wordId: 'w1'),
          ),
          VocabularyMasteryLevel.isNew,
        );
        expect(
          VocabularyMasteryClassifier.classify(
            const ReviewRecord(
              wordId: 'w1',
              timesReviewed: 1,
              repetitions: 1,
              intervalDays: 1,
              lastRating: ReviewRating.good,
            ),
          ),
          VocabularyMasteryLevel.learning,
        );
        expect(
          VocabularyMasteryClassifier.classify(
            const ReviewRecord(
              wordId: 'w1',
              timesReviewed: 2,
              repetitions: 2,
              intervalDays: 3,
              easeFactor: 2.5,
              lastRating: ReviewRating.good,
            ),
          ),
          VocabularyMasteryLevel.familiar,
        );
        expect(
          VocabularyMasteryClassifier.classify(
            const ReviewRecord(
              wordId: 'w1',
              timesReviewed: 4,
              repetitions: 3,
              intervalDays: 7,
              easeFactor: 2.5,
              lastRating: ReviewRating.good,
            ),
          ),
          VocabularyMasteryLevel.mastered,
        );
        // Lapse demotes back to Learning immediately.
        expect(
          VocabularyMasteryClassifier.classify(
            const ReviewRecord(
              wordId: 'w1',
              timesReviewed: 5,
              repetitions: 0,
              intervalDays: 0,
              lapses: 1,
              easeFactor: 2.3,
              lastRating: ReviewRating.again,
            ),
          ),
          VocabularyMasteryLevel.learning,
        );
      },
    );

    test('summarizes unique published words and due count', () {
      final now = DateTime(2026, 12, 31, 10);
      final words = [
        _word('w1', 'alpha', WordDifficulty.beginner),
        _word('w1', 'alpha', WordDifficulty.beginner), // duplicate
        _word('w2', 'beta', WordDifficulty.beginner),
        _word('w3', 'gamma', WordDifficulty.beginner),
      ];
      final summary = VocabularyMasteryClassifier.summarize(
        words: words,
        records: {
          'w1': ReviewRecord(
            wordId: 'w1',
            timesReviewed: 4,
            repetitions: 3,
            intervalDays: 10,
            easeFactor: 2.5,
            nextReviewAt: DateTime(2027, 1, 10),
            lastRating: ReviewRating.easy,
          ),
          'w2': ReviewRecord(
            wordId: 'w2',
            timesReviewed: 1,
            repetitions: 0,
            intervalDays: 0,
            lapses: 1,
            nextReviewAt: DateTime(2026, 12, 30),
            lastRating: ReviewRating.again,
          ),
        },
        now: now,
      );

      expect(summary.totalWords, 3);
      expect(summary.masteredCount, 1);
      expect(summary.learningCount, 1);
      expect(summary.newCount, 1);
      expect(summary.dueCount, 1);
    });
  });

  group('Smart revision weak-recall ordering', () {
    test('prioritizes higher lapses and lower ease inside due tier', () {
      final now = DateTime(2026, 12, 31, 10);
      final scheduler = const SpacedRepetitionScheduler();
      final words = [
        _word('w_easy', 'alpha', WordDifficulty.beginner),
        _word('w_low_ease', 'beta', WordDifficulty.beginner),
        _word('w_lapsed', 'gamma', WordDifficulty.beginner),
      ];
      final records = {
        'w_easy': ReviewRecord(
          wordId: 'w_easy',
          timesReviewed: 1,
          repetitions: 1,
          intervalDays: 1,
          lapses: 0,
          easeFactor: 2.6,
          nextReviewAt: now,
        ),
        'w_low_ease': ReviewRecord(
          wordId: 'w_low_ease',
          timesReviewed: 2,
          repetitions: 1,
          intervalDays: 1,
          lapses: 0,
          easeFactor: 1.8,
          nextReviewAt: now,
        ),
        'w_lapsed': ReviewRecord(
          wordId: 'w_lapsed',
          timesReviewed: 3,
          repetitions: 0,
          intervalDays: 0,
          lapses: 2,
          easeFactor: 2.1,
          nextReviewAt: now,
        ),
      };

      final queue = scheduler.buildReviewQueue(
        words: words,
        records: records,
        now: now,
      );
      expect(queue.map((w) => w.id).toList(), [
        'w_lapsed',
        'w_low_ease',
        'w_easy',
      ]);
    });
  });

  group('LearningRecommendationEngine & dismissal', () {
    test('returns prioritized, explainable, deduplicated recommendations', () {
      final now = DateTime(2026, 12, 31, 10);
      final recs = LearningRecommendationEngine.generate(
        now: now,
        todayLearnedCount: 4,
        dailyTarget: 10,
        reviewSummary: const ReviewQueueSummary(
          newCount: 10,
          dueCount: 2,
          overdueCount: 5,
          scheduledCount: 1,
        ),
        reviewRecords: {
          'w1': const ReviewRecord(wordId: 'w1', timesReviewed: 2, lapses: 1),
        },
        quizAttempts: const [],
        speakingAttempts: const [],
      );

      expect(recs.length, 3);
      expect(recs[0].kind, RecommendationKind.reviseOverdue);
      expect(recs[1].kind, RecommendationKind.continueDailySession);
      expect(recs[2].kind, RecommendationKind.reviewWeakWords);
      expect(recs[0].reason, isNotEmpty);

      final afterDismiss = LearningRecommendationEngine.generate(
        now: now,
        todayLearnedCount: 4,
        dailyTarget: 10,
        reviewSummary: const ReviewQueueSummary(
          newCount: 10,
          dueCount: 2,
          overdueCount: 5,
          scheduledCount: 1,
        ),
        reviewRecords: {
          'w1': const ReviewRecord(wordId: 'w1', timesReviewed: 2, lapses: 1),
        },
        quizAttempts: const [],
        speakingAttempts: const [],
        dismissedIds: {recs.first.id},
      );
      expect(
        afterDismiss.any((r) => r.kind == RecommendationKind.reviseOverdue),
        isFalse,
      );
    });

    test('persists dismissed recommendations for today only', () async {
      final prefs = FakePreferencesService();
      final day1 = DateTime(2026, 12, 31, 9);
      final container1 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => day1),
        ],
      );
      addTearDown(container1.dispose);

      await container1
          .read(dismissedRecommendationsProvider.notifier)
          .dismiss('revise_overdue_2026-12-31');

      final container2 = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => day1),
        ],
      );
      addTearDown(container2.dispose);
      expect(
        container2.read(dismissedRecommendationsProvider),
        contains('revise_overdue_2026-12-31'),
      );

      final nextDayContainer = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 1, 9)),
        ],
      );
      addTearDown(nextDayContainer.dispose);
      expect(nextDayContainer.read(dismissedRecommendationsProvider), isEmpty);
    });
  });

  group('LearningJourney', () {
    test('covers days 1 through 30 with no gaps or overlaps', () {
      for (var day = 1; day <= 30; day++) {
        final matches = LearningJourney.weeks
            .where((w) => w.containsDay(day))
            .toList();
        expect(matches.length, 1);
      }
      expect(LearningJourney.weekForDay(1).weekNumber, 1);
      expect(LearningJourney.weekForDay(10).weekNumber, 2);
      expect(LearningJourney.weekForDay(18).weekNumber, 3);
      expect(LearningJourney.weekForDay(28).weekNumber, 4);
    });
  });

  group('ProgressAnalyticsCalculator', () {
    test('filters 7d, 30d, and all-time cleanly and deduplicates attempts', () {
      final now = DateTime(2026, 12, 31, 12);
      final quizzes = [
        _quiz('q_today', DateTime(2026, 12, 31, 9), score: 2, total: 2),
        _quiz('q_today', DateTime(2026, 12, 31, 9), score: 2, total: 2), // dup
        _quiz('q_15d', DateTime(2026, 12, 16, 9), score: 1, total: 2),
        _quiz('q_60d', DateTime(2026, 11, 1, 9), score: 0, total: 2),
      ];
      final speaking = [
        _speaking(
          's_1',
          DateTime(2026, 12, 30, 8),
          durationMs: 30000,
          sessionId: 'ss1',
        ),
        _speaking(
          's_2',
          DateTime(2026, 12, 30, 8, 5),
          durationMs: 45000,
          sessionId: 'ss1',
        ),
        _speaking(
          's_old',
          DateTime(2026, 10, 1, 8),
          durationMs: 60000,
          sessionId: 'ss_old',
        ),
      ];

      final d7 = ProgressAnalyticsCalculator.compute(
        range: AnalyticsRange.sevenDays,
        now: now,
        quizAttempts: quizzes,
        speakingAttempts: speaking,
      );
      expect(d7.practiceSessions, 1);
      expect(d7.accuracyPercent, 100);
      expect(d7.speakingAttempts, 2);
      expect(d7.speakingSessions, 1);
      expect(d7.formattedSpeakingDuration, '1m 15s');
      expect(d7.activeDays, 2);

      final d30 = ProgressAnalyticsCalculator.compute(
        range: AnalyticsRange.thirtyDays,
        now: now,
        quizAttempts: quizzes,
        speakingAttempts: speaking,
      );
      expect(d30.practiceSessions, 2);
      expect(d30.accuracyPercent, 75);

      final all = ProgressAnalyticsCalculator.compute(
        range: AnalyticsRange.allTime,
        now: now,
        quizAttempts: quizzes,
        speakingAttempts: speaking,
      );
      expect(all.practiceSessions, 3);
      expect(all.accuracyPercent, 50);
      expect(all.speakingSessions, 2);
      expect(all.formattedSpeakingDuration, '2m 15s');
    });
  });

  group('Task 09 widgets', () {
    testWidgets('Challenge screen shows 4-week journey and daily focus', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(hasCompletedOnboarding: true),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 31, 10)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ThirtyDayChallengeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Focus:'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('4-week learning journey'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('4-week learning journey'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Week 1 — Foundations & habit'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Week 1 — Foundations & habit'), findsOneWidget);
    });

    testWidgets('Progress dashboard displays mastery card and range chips', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(hasCompletedOnboarding: true),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            speechRecognitionServiceProvider.overrideWithValue(
              FakeSpeechRecognitionService(),
            ),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 31, 10)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ProgressDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Vocabulary mastery'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Vocabulary mastery'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Practice analytics'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Practice analytics'), findsOneWidget);
      expect(find.text('7 days'), findsOneWidget);
      expect(find.text('30 days'), findsOneWidget);
      expect(find.text('All time'), findsOneWidget);

      await tester.ensureVisible(find.text('30 days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Speaking time'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Speaking time'), findsOneWidget);
    });

    testWidgets('Today screen shows and dismisses suggested next step', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(hasCompletedOnboarding: true),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 31, 10)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const TodayScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Suggested next step'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss suggestion'));
      await tester.pumpAndSettle();
      expect(find.text('Suggested next step'), findsNothing);
    });
  });
}
