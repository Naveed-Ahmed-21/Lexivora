import '../../../core/utils/date_key.dart';
import '../../speaking/domain/speaking_models.dart';
import 'quiz_models.dart';
import 'spaced_repetition_scheduler.dart';

/// Time-window filter for Lexivora progress analytics.
enum AnalyticsRange {
  sevenDays('7 days', 7),
  thirtyDays('30 days', 30),
  allTime('All time', null);

  const AnalyticsRange(this.label, this.days);

  final String label;
  final int? days;
}

/// Real windowed analytics snapshot computed strictly from deduplicated
/// persisted records using local calendar-day boundaries.
class WindowedAnalyticsSnapshot {
  const WindowedAnalyticsSnapshot({
    required this.range,
    required this.practiceSessions,
    required this.scoredQuestions,
    required this.correctAnswers,
    required this.speakingAttempts,
    required this.speakingSessions,
    required this.speakingDurationMs,
    required this.activeDays,
  });

  final AnalyticsRange range;
  final int practiceSessions;
  final int scoredQuestions;
  final int correctAnswers;
  final int speakingAttempts;
  final int speakingSessions;
  final int speakingDurationMs;
  final int activeDays;

  double? get accuracy => scoredQuestions == 0
      ? null
      : (correctAnswers / scoredQuestions).clamp(0.0, 1.0);

  int? get accuracyPercent =>
      accuracy == null ? null : (accuracy! * 100).round();

  String get formattedSpeakingDuration {
    if (speakingDurationMs <= 0) return '0s';
    final totalSeconds = (speakingDurationMs / 1000).round();
    if (totalSeconds < 60) return '${totalSeconds}s';
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    if (minutes < 60) {
      return seconds == 0 ? '${minutes}m' : '${minutes}m ${seconds}s';
    }
    final hours = minutes ~/ 60;
    final remMinutes = minutes % 60;
    return remMinutes == 0 ? '${hours}h' : '${hours}h ${remMinutes}m';
  }
}

/// Pure Dart calculator for 7-day, 30-day, and all-time learning analytics.
class ProgressAnalyticsCalculator {
  const ProgressAnalyticsCalculator._();

  static WindowedAnalyticsSnapshot compute({
    required AnalyticsRange range,
    required DateTime now,
    required List<QuizAttempt> quizAttempts,
    required List<SpeakingAttempt> speakingAttempts,
  }) {
    final today = SpacedRepetitionScheduler.localDay(now);
    final cutoffDay = range.days == null
        ? null
        : DateTime(today.year, today.month, today.day - (range.days! - 1));

    bool isInRange(DateTime timestamp) {
      final day = SpacedRepetitionScheduler.localDay(timestamp);
      if (day.isAfter(today)) return false;
      if (cutoffDay == null) return true;
      return !day.isBefore(cutoffDay);
    }

    final uniqueQuiz = <String, QuizAttempt>{};
    for (final attempt in quizAttempts) {
      if (attempt.totalQuestions <= 0) continue;
      if (!isInRange(attempt.completedAt)) continue;
      uniqueQuiz.putIfAbsent(attempt.attemptId, () => attempt);
    }

    var scoredQuestions = 0;
    var correctAnswers = 0;
    final activeDateKeys = <String>{};
    for (final attempt in uniqueQuiz.values) {
      scoredQuestions += attempt.totalQuestions;
      correctAnswers += attempt.score;
      activeDateKeys.add(DateKey.fromLocalDate(attempt.completedAt));
    }

    final uniqueSpeaking = <String, SpeakingAttempt>{};
    for (final attempt in speakingAttempts) {
      if (!attempt.completed) continue;
      if (!isInRange(attempt.timestamp)) continue;
      uniqueSpeaking.putIfAbsent(attempt.attemptId, () => attempt);
    }

    final speakingSessionKeys = <String>{};
    var speakingDurationMs = 0;
    for (final attempt in uniqueSpeaking.values) {
      final sessionKey =
          (attempt.sessionId != null && attempt.sessionId!.trim().isNotEmpty)
          ? attempt.sessionId!.trim()
          : attempt.attemptId;
      speakingSessionKeys.add(sessionKey);
      if (attempt.durationMs != null && attempt.durationMs! > 0) {
        speakingDurationMs += attempt.durationMs!;
      }
      activeDateKeys.add(DateKey.fromLocalDate(attempt.timestamp));
    }

    return WindowedAnalyticsSnapshot(
      range: range,
      practiceSessions: uniqueQuiz.length,
      scoredQuestions: scoredQuestions,
      correctAnswers: correctAnswers,
      speakingAttempts: uniqueSpeaking.length,
      speakingSessions: speakingSessionKeys.length,
      speakingDurationMs: speakingDurationMs,
      activeDays: activeDateKeys.length,
    );
  }
}
