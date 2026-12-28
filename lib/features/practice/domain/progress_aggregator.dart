import '../../../core/utils/date_key.dart';
import '../../speaking/domain/speaking_models.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import 'quiz_models.dart';
import 'review_record.dart';
import 'spaced_repetition_scheduler.dart';

/// Practice exercise category derived from a persisted attempt's `quizId`.
enum PracticeActivityType {
  mcq('Multiple-choice quiz'),
  matching('Word matching'),
  sentenceCompletion('Sentence completion'),
  unknown('Practice session');

  const PracticeActivityType(this.label);

  final String label;

  static PracticeActivityType fromQuizId(String quizId) {
    final normalized = quizId.trim().toLowerCase();
    if (normalized.startsWith('mcq_')) return PracticeActivityType.mcq;
    if (normalized.startsWith('match_')) return PracticeActivityType.matching;
    if (normalized.startsWith('sentence_')) {
      return PracticeActivityType.sentenceCompletion;
    }
    return PracticeActivityType.unknown;
  }
}

/// Aggregated statistics for a single practice activity type.
class ActivityPerformance {
  const ActivityPerformance({
    required this.type,
    required this.sessionCount,
    required this.totalScore,
    required this.totalQuestions,
  });

  final PracticeActivityType type;
  final int sessionCount;
  final int totalScore;
  final int totalQuestions;

  /// Overall accuracy ratio in `[0.0, 1.0]`, or `null` when no questions have
  /// been attempted yet (avoids displaying misleading `0%` values).
  double? get accuracy => totalQuestions == 0
      ? null
      : (totalScore / totalQuestions).clamp(0.0, 1.0);

  /// Rounded percentage `[0, 100]`, or `null` when [totalQuestions] is `0`.
  int? get accuracyPercent =>
      accuracy == null ? null : (accuracy! * 100).round();
}

/// Persisted session count for a single local calendar day.
class DailyActivityCount {
  const DailyActivityCount({
    required this.dateKey,
    required this.date,
    required this.sessionCount,
  });

  final String dateKey;
  final DateTime date;
  final int sessionCount;
}

/// Flashcard spaced-repetition summary kept strictly separate from quiz
/// attempts.
class FlashcardStats {
  const FlashcardStats({
    required this.totalCatalogWords,
    required this.reviewedWords,
    required this.totalReviews,
    required this.totalLapses,
    required this.newCount,
    required this.dueCount,
    required this.overdueCount,
    required this.scheduledCount,
  });

  final int totalCatalogWords;
  final int reviewedWords;
  final int totalReviews;
  final int totalLapses;
  final int newCount;
  final int dueCount;
  final int overdueCount;
  final int scheduledCount;

  int get dueNowCount => dueCount + overdueCount;
}

/// Immutable snapshot of all real learner progress metrics derived from
/// persisted local records.
class ProgressSnapshot {
  ProgressSnapshot({
    required this.todayLearnedCount,
    required this.flashcardStats,
    required this.mcqPerformance,
    required this.matchingPerformance,
    required this.sentencePerformance,
    required this.totalSessions,
    required this.totalScoredQuestions,
    required this.totalCorrectAnswers,
    required List<DailyActivityCount> recentDailyActivity,
    required List<QuizAttempt> accuracyTrend,
    required List<QuizAttempt> sessionHistory,
    this.speakingStats = SpeakingStats.empty,
    List<SpeakingAttempt> recentSpeakingAttempts = const [],
  }) : recentDailyActivity = List<DailyActivityCount>.unmodifiable(
         recentDailyActivity,
       ),
       accuracyTrend = List<QuizAttempt>.unmodifiable(accuracyTrend),
       sessionHistory = List<QuizAttempt>.unmodifiable(sessionHistory),
       recentSpeakingAttempts = List<SpeakingAttempt>.unmodifiable(
         recentSpeakingAttempts,
       );

  final int todayLearnedCount;
  final FlashcardStats flashcardStats;
  final ActivityPerformance mcqPerformance;
  final ActivityPerformance matchingPerformance;
  final ActivityPerformance sentencePerformance;
  final int totalSessions;
  final int totalScoredQuestions;
  final int totalCorrectAnswers;

  /// Speaking practice summary kept strictly separate from quiz accuracy.
  final SpeakingStats speakingStats;

  /// Up to the 5 most recent completed speaking attempts (newest -> oldest).
  final List<SpeakingAttempt> recentSpeakingAttempts;

  /// Exactly 7 entries ending on today's local calendar day (oldest -> newest).
  final List<DailyActivityCount> recentDailyActivity;

  /// Up to the 7 most recent completed attempts ordered oldest -> newest.
  final List<QuizAttempt> accuracyTrend;

  /// Deduplicated persisted practice attempts ordered newest -> oldest.
  final List<QuizAttempt> sessionHistory;

  /// Overall accuracy across all quiz/matching/sentence attempts, or `null`
  /// when no scored attempts exist yet.
  double? get overallAccuracy => totalScoredQuestions == 0
      ? null
      : (totalCorrectAnswers / totalScoredQuestions).clamp(0.0, 1.0);

  int? get overallAccuracyPercent =>
      overallAccuracy == null ? null : (overallAccuracy! * 100).round();

  bool get hasAnyActivity =>
      todayLearnedCount > 0 ||
      flashcardStats.totalReviews > 0 ||
      totalSessions > 0 ||
      speakingStats.totalAttempts > 0;
}

/// Pure Dart aggregator computing progress strictly from real persisted data.
class ProgressAggregator {
  const ProgressAggregator();

  static const int recentDaysWindow = 7;
  static const int maxTrendPoints = 7;

  ProgressSnapshot build({
    required List<VocabularyWord> allWords,
    required Map<String, ReviewRecord> reviewRecords,
    required List<QuizAttempt> attempts,
    required int todayLearnedCount,
    required DateTime now,
    List<SpeakingAttempt> speakingAttempts = const [],
    SpacedRepetitionScheduler scheduler = const SpacedRepetitionScheduler(),
  }) {
    final flashcardStats = _computeFlashcardStats(
      allWords: allWords,
      reviewRecords: reviewRecords,
      now: now,
      scheduler: scheduler,
    );

    // Deduplicate attempts by attemptId and skip empty zero-question entries
    // so totals and trends only reflect genuinely scored sessions.
    final uniqueById = <String, QuizAttempt>{};
    for (final attempt in attempts) {
      if (attempt.totalQuestions <= 0) continue;
      uniqueById.putIfAbsent(attempt.attemptId, () => attempt);
    }
    final sortedHistory = uniqueById.values.toList()
      ..sort((a, b) => b.completedAt.compareTo(a.completedAt));

    var mcqSessions = 0;
    var mcqScore = 0;
    var mcqTotal = 0;

    var matchSessions = 0;
    var matchScore = 0;
    var matchTotal = 0;

    var sentenceSessions = 0;
    var sentenceScore = 0;
    var sentenceTotal = 0;

    var totalScore = 0;
    var totalQuestions = 0;

    final sessionsByDateKey = <String, int>{};

    for (final attempt in sortedHistory) {
      totalScore += attempt.score;
      totalQuestions += attempt.totalQuestions;

      final dayKey = DateKey.fromLocalDate(attempt.completedAt);
      sessionsByDateKey[dayKey] = (sessionsByDateKey[dayKey] ?? 0) + 1;

      switch (PracticeActivityType.fromQuizId(attempt.quizId)) {
        case PracticeActivityType.mcq:
          mcqSessions++;
          mcqScore += attempt.score;
          mcqTotal += attempt.totalQuestions;
        case PracticeActivityType.matching:
          matchSessions++;
          matchScore += attempt.score;
          matchTotal += attempt.totalQuestions;
        case PracticeActivityType.sentenceCompletion:
          sentenceSessions++;
          sentenceScore += attempt.score;
          sentenceTotal += attempt.totalQuestions;
        case PracticeActivityType.unknown:
          break;
      }
    }

    final today = SpacedRepetitionScheduler.localDay(now);
    final recentDailyActivity = <DailyActivityCount>[];
    for (var offset = recentDaysWindow - 1; offset >= 0; offset--) {
      final date = DateTime(today.year, today.month, today.day - offset);
      final key = DateKey.fromLocalDate(date);
      recentDailyActivity.add(
        DailyActivityCount(
          dateKey: key,
          date: date,
          sessionCount: sessionsByDateKey[key] ?? 0,
        ),
      );
    }

    final accuracyTrend = sortedHistory
        .take(maxTrendPoints)
        .toList()
        .reversed
        .toList();

    final sortedSpeaking =
        speakingAttempts.where((attempt) => attempt.completed).toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final uniqueSpeakingById = <String, SpeakingAttempt>{};
    for (final attempt in sortedSpeaking) {
      uniqueSpeakingById.putIfAbsent(attempt.attemptId, () => attempt);
    }
    final dedupedSpeaking = uniqueSpeakingById.values.toList();
    final speakingStats = SpeakingStats.fromAttempts(dedupedSpeaking);

    return ProgressSnapshot(
      todayLearnedCount: todayLearnedCount < 0 ? 0 : todayLearnedCount,
      flashcardStats: flashcardStats,
      speakingStats: speakingStats,
      recentSpeakingAttempts: dedupedSpeaking.take(5).toList(),
      mcqPerformance: ActivityPerformance(
        type: PracticeActivityType.mcq,
        sessionCount: mcqSessions,
        totalScore: mcqScore,
        totalQuestions: mcqTotal,
      ),
      matchingPerformance: ActivityPerformance(
        type: PracticeActivityType.matching,
        sessionCount: matchSessions,
        totalScore: matchScore,
        totalQuestions: matchTotal,
      ),
      sentencePerformance: ActivityPerformance(
        type: PracticeActivityType.sentenceCompletion,
        sessionCount: sentenceSessions,
        totalScore: sentenceScore,
        totalQuestions: sentenceTotal,
      ),
      totalSessions: sortedHistory.length,
      totalScoredQuestions: totalQuestions,
      totalCorrectAnswers: totalScore,
      recentDailyActivity: recentDailyActivity,
      accuracyTrend: accuracyTrend,
      sessionHistory: sortedHistory,
    );
  }

  FlashcardStats _computeFlashcardStats({
    required List<VocabularyWord> allWords,
    required Map<String, ReviewRecord> reviewRecords,
    required DateTime now,
    required SpacedRepetitionScheduler scheduler,
  }) {
    final uniqueWords = <String, VocabularyWord>{};
    for (final word in allWords) {
      if (word.isPublished && word.id.trim().isNotEmpty) {
        uniqueWords.putIfAbsent(word.id, () => word);
      }
    }

    var newCount = 0;
    var dueCount = 0;
    var overdueCount = 0;
    var scheduledCount = 0;
    var reviewedWords = 0;
    var totalReviews = 0;
    var totalLapses = 0;

    for (final word in uniqueWords.values) {
      final record = reviewRecords[word.id];
      if (record != null && record.timesReviewed > 0) {
        reviewedWords++;
        totalReviews += record.timesReviewed;
        totalLapses += record.lapses;
      }

      switch (scheduler.classify(record: record, now: now)) {
        case ReviewDueState.isNew:
          newCount++;
        case ReviewDueState.due:
          dueCount++;
        case ReviewDueState.overdue:
          overdueCount++;
        case ReviewDueState.scheduled:
          scheduledCount++;
      }
    }

    return FlashcardStats(
      totalCatalogWords: uniqueWords.length,
      reviewedWords: reviewedWords,
      totalReviews: totalReviews,
      totalLapses: totalLapses,
      newCount: newCount,
      dueCount: dueCount,
      overdueCount: overdueCount,
      scheduledCount: scheduledCount,
    );
  }
}
