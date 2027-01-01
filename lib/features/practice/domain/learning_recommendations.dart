import '../../../app/router.dart';
import '../../../core/utils/date_key.dart';
import '../../speaking/domain/speaking_models.dart';
import 'quiz_models.dart';
import 'review_record.dart';
import 'spaced_repetition_scheduler.dart';

/// Categories of deterministic offline learning recommendations.
enum RecommendationKind {
  continueDailySession('continue_daily'),
  reviseOverdue('revise_overdue'),
  reviewWeakWords('review_weak'),
  practiceSpeaking('practice_speaking'),
  reviewDueToday('review_due_today'),
  tryQuiz('try_quiz');

  const RecommendationKind(this.key);

  final String key;
}

/// Explainable, offline next-step recommendation derived solely from actual
/// local learning records.
class LearningRecommendation {
  const LearningRecommendation({
    required this.id,
    required this.kind,
    required this.title,
    required this.reason,
    required this.actionLabel,
    required this.route,
    required this.priority,
  });

  final String id;
  final RecommendationKind kind;
  final String title;
  final String reason;
  final String actionLabel;
  final String route;

  /// Lower number = higher priority.
  final int priority;
}

/// Pure Dart recommendation engine returning up to [maxResults] unique,
/// explainable recommendations for [now]'s local calendar day.
class LearningRecommendationEngine {
  const LearningRecommendationEngine._();

  static const int defaultMaxResults = 3;

  static List<LearningRecommendation> generate({
    required DateTime now,
    required int todayLearnedCount,
    required int dailyTarget,
    required ReviewQueueSummary reviewSummary,
    required Map<String, ReviewRecord> reviewRecords,
    required List<QuizAttempt> quizAttempts,
    required List<SpeakingAttempt> speakingAttempts,
    Set<String> dismissedIds = const {},
    int maxResults = defaultMaxResults,
  }) {
    final dateKey = DateKey.fromLocalDate(now);
    final today = SpacedRepetitionScheduler.localDay(now);
    final candidates = <LearningRecommendation>[];

    // 1. Overdue reviews take highest urgency.
    if (reviewSummary.overdueCount > 0) {
      final count = reviewSummary.overdueCount;
      candidates.add(
        LearningRecommendation(
          id: '${RecommendationKind.reviseOverdue.key}_$dateKey',
          kind: RecommendationKind.reviseOverdue,
          title: count == 1
              ? 'Revise 1 overdue word'
              : 'Revise $count overdue words',
          reason:
              'Scheduled reviews passed their due date — quick recall keeps '
              'them fresh.',
          actionLabel: 'Start flashcards',
          route: AppRoutes.flashcards,
          priority: 1,
        ),
      );
    }

    // 2. Incomplete daily 10-word session.
    final remainingDaily = dailyTarget - todayLearnedCount;
    if (remainingDaily > 0 && todayLearnedCount > 0) {
      candidates.add(
        LearningRecommendation(
          id: '${RecommendationKind.continueDailySession.key}_$dateKey',
          kind: RecommendationKind.continueDailySession,
          title: remainingDaily == 1
              ? 'Finish your last daily word'
              : 'Finish $remainingDaily remaining daily words',
          reason:
              'You already learned $todayLearnedCount of $dailyTarget words '
              'today.',
          actionLabel: 'Open vocabulary',
          route: AppRoutes.vocabulary,
          priority: 2,
        ),
      );
    }

    // 3. Repeated lapses or recent incorrect quiz answers.
    final lapsedWordCount = reviewRecords.values
        .where((record) => record.lapses > 0)
        .length;
    final recentCutoff = DateTime(today.year, today.month, today.day - 6);
    final recentIncorrectCount = quizAttempts
        .where(
          (attempt) =>
              !SpacedRepetitionScheduler.localDay(attempt.completedAt)
                  .isBefore(recentCutoff),
        )
        .fold<int>(0, (sum, attempt) => sum + attempt.incorrectAnswers.length);

    if (lapsedWordCount > 0 || recentIncorrectCount > 0) {
      final reason = lapsedWordCount > 0
          ? '$lapsedWordCount reviewed '
                '${lapsedWordCount == 1 ? "word needs" : "words need"} extra '
                'recall after a missed rating.'
          : 'You missed $recentIncorrectCount '
                '${recentIncorrectCount == 1 ? "question" : "questions"} in '
                'the last 7 days.';
      candidates.add(
        LearningRecommendation(
          id: '${RecommendationKind.reviewWeakWords.key}_$dateKey',
          kind: RecommendationKind.reviewWeakWords,
          title: lapsedWordCount > 0
              ? 'Practice tricky words'
              : 'Review missed quiz meanings',
          reason: reason,
          actionLabel: lapsedWordCount > 0 ? 'Start flashcards' : 'Start quiz',
          route: lapsedWordCount > 0 ? AppRoutes.flashcards : AppRoutes.quiz,
          priority: 3,
        ),
      );
    }

    // 4. Low speaking practice frequency (none in last 3 calendar days).
    final speakingCutoff = DateTime(today.year, today.month, today.day - 2);
    final hasRecentSpeaking = speakingAttempts.any(
      (attempt) =>
          attempt.completed &&
          !SpacedRepetitionScheduler.localDay(attempt.timestamp)
              .isBefore(speakingCutoff),
    );
    if (!hasRecentSpeaking) {
      candidates.add(
        LearningRecommendation(
          id: '${RecommendationKind.practiceSpeaking.key}_$dateKey',
          kind: RecommendationKind.practiceSpeaking,
          title: 'Complete a short speaking exercise',
          reason:
              'No speaking practice recorded in the last 3 days — reading '
              'aloud builds confidence.',
          actionLabel: 'Open speaking',
          route: AppRoutes.speaking,
          priority: 4,
        ),
      );
    }

    // 5. Due today reviews.
    if (reviewSummary.dueCount > 0) {
      final count = reviewSummary.dueCount;
      candidates.add(
        LearningRecommendation(
          id: '${RecommendationKind.reviewDueToday.key}_$dateKey',
          kind: RecommendationKind.reviewDueToday,
          title: count == 1
              ? 'Review 1 word due today'
              : 'Review $count words due today',
          reason: 'Timed recall today extends your next review interval.',
          actionLabel: 'Start flashcards',
          route: AppRoutes.flashcards,
          priority: 5,
        ),
      );
    }

    // 6. Gentle quiz suggestion when learner has reviewed words but few quizzes.
    if (reviewSummary.totalReviewedWords >= 5 && quizAttempts.isEmpty) {
      candidates.add(
        LearningRecommendation(
          id: '${RecommendationKind.tryQuiz.key}_$dateKey',
          kind: RecommendationKind.tryQuiz,
          title: 'Check your recall with a quick quiz',
          reason:
              'You have reviewed ${reviewSummary.totalReviewedWords} words — '
              'try a multiple-choice quiz.',
          actionLabel: 'Start quiz',
          route: AppRoutes.quiz,
          priority: 6,
        ),
      );
    }

    // Filter dismissed, sort deterministically, and deduplicate by kind.
    candidates.sort((a, b) => a.priority.compareTo(b.priority));
    final seenKinds = <RecommendationKind>{};
    final result = <LearningRecommendation>[];
    for (final rec in candidates) {
      if (dismissedIds.contains(rec.id)) continue;
      if (!seenKinds.add(rec.kind)) continue;
      result.add(rec);
      if (result.length >= maxResults) break;
    }
    return List<LearningRecommendation>.unmodifiable(result);
  }
}
