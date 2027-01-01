import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../shared/providers/app_providers.dart';
import '../../speaking/application/speaking_providers.dart';
import '../data/local_achievement_repository.dart';
import '../domain/achievements_and_weekly.dart';
import '../domain/progress_aggregator.dart';
import 'quiz_providers.dart';
import 'review_providers.dart';
import 'streak_challenge_providers.dart';

final achievementRepositoryProvider = Provider<AchievementRepository>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalAchievementRepository(preferencesService: prefs);
});

/// Computes strictly real [AchievementMetrics] from existing persisted data.
final achievementMetricsProvider = Provider<AchievementMetrics>((ref) {
  final challenge = ref.watch(thirtyDayChallengeProvider);
  final streakState = ref.watch(learningStreakProvider);
  final effectiveStreak = ref.watch(effectiveStreakProvider);

  final reviewRecords =
      ref.watch(reviewRecordsProvider).asData?.value ?? const {};
  final reviewedWords = reviewRecords.values
      .where((r) => r.timesReviewed > 0)
      .length;

  final attempts = ref.watch(quizAttemptsProvider).asData?.value ?? const [];
  final uniqueAttemptIds = <String>{};
  var mcqCount = 0;
  var matchCount = 0;
  var sentenceCount = 0;
  for (final attempt in attempts) {
    if (attempt.totalQuestions <= 0) continue;
    if (!uniqueAttemptIds.add(attempt.attemptId)) continue;
    switch (PracticeActivityType.fromQuizId(attempt.quizId)) {
      case PracticeActivityType.mcq:
        mcqCount++;
      case PracticeActivityType.matching:
        matchCount++;
      case PracticeActivityType.sentenceCompletion:
        sentenceCount++;
      case PracticeActivityType.unknown:
        break;
    }
  }

  final speakingAttempts =
      ref.watch(speakingAttemptsProvider).asData?.value ?? const [];
  final uniqueSpeakingIds = <String>{};
  for (final attempt in speakingAttempts) {
    if (attempt.completed) {
      uniqueSpeakingIds.add(attempt.attemptId);
    }
  }

  return AchievementMetrics(
    dailyVocabSessionsCompleted: challenge.completedCount,
    reviewedWordsCount: reviewedWords,
    qualifyingDaysCount: streakState.qualifyingDateKeys.length,
    bestStreak: effectiveStreak.bestStreak,
    mcqSessionsCompleted: mcqCount,
    matchingSessionsCompleted: matchCount,
    sentenceSessionsCompleted: sentenceCount,
    speakingExercisesCompleted: uniqueSpeakingIds.length,
    challengeDaysCompleted: challenge.completedCount,
  );
});

/// Stores permanently unlocked achievements idempotently.
class UnlockedAchievementsNotifier
    extends Notifier<Map<String, UnlockedAchievement>> {
  bool _storageCorrupt = false;

  @override
  Map<String, UnlockedAchievement> build() {
    _storageCorrupt = false;
    final repo = ref.watch(achievementRepositoryProvider);
    try {
      return repo.readUnlockedSync();
    } on StorageFailure {
      _storageCorrupt = true;
      return const {};
    }
  }

  /// Evaluates [kAchievementDefinitions] against current real metrics and
  /// persists only newly unlocked achievements. Never alters learning progress,
  /// streaks, challenge state, or spaced-repetition history.
  Future<void> evaluateAndPersist() async {
    final metrics = ref.read(achievementMetricsProvider);
    final now = ref.read(clockProvider)();
    final updated = AchievementEvaluator.computeUpdatedUnlocks(
      existing: state,
      metrics: metrics,
      now: now,
    );
    if (identical(updated, state)) return;

    state = updated;
    if (_storageCorrupt) return;

    final repo = ref.read(achievementRepositoryProvider);
    try {
      final persisted = await repo.saveUnlocked(updated);
      if (ref.mounted) {
        state = persisted;
      }
    } on StorageFailure {
      // Preserve original corrupt payload without crashing UI.
    }
  }

  void notifyEvaluate() {
    unawaited(evaluateAndPersist());
  }
}

final unlockedAchievementsProvider =
    NotifierProvider<
      UnlockedAchievementsNotifier,
      Map<String, UnlockedAchievement>
    >(UnlockedAchievementsNotifier.new);

/// Live list of all achievements with locked/unlocked state and real progress.
final achievementProgressListProvider = Provider<List<AchievementProgress>>((
  ref,
) {
  final unlocked = ref.watch(unlockedAchievementsProvider);
  final metrics = ref.watch(achievementMetricsProvider);
  return AchievementEvaluator.buildProgressList(
    unlocked: unlocked,
    metrics: metrics,
  );
});

/// Active local calendar-week challenge tracker with deterministic DST-safe
/// rollover and duplicate-event protection.
class WeeklyChallengeNotifier extends Notifier<WeeklyChallengeState> {
  bool _storageCorrupt = false;

  @override
  WeeklyChallengeState build() {
    _storageCorrupt = false;
    final repo = ref.watch(achievementRepositoryProvider);
    final now = ref.watch(clockProvider)();
    try {
      return WeeklyChallengeEvaluator.ensureCurrentWeek(
        current: repo.readWeeklyChallengeSync(),
        now: now,
      );
    } on StorageFailure {
      _storageCorrupt = true;
      return WeeklyChallengeEvaluator.createForDate(now);
    }
  }

  Future<void> recordEvent({
    required WeeklyChallengeEventType eventType,
    required String eventId,
    required DateTime activityDate,
  }) async {
    final now = ref.read(clockProvider)();
    final updated = WeeklyChallengeEvaluator.recordEvent(
      current: state,
      eventType: eventType,
      eventId: eventId,
      activityDate: activityDate,
      now: now,
    );
    if (updated.weekId != state.weekId ||
        updated.countedEventIds.length != state.countedEventIds.length ||
        updated.completedAt != state.completedAt) {
      state = updated;
    }
    if (_storageCorrupt) return;

    final repo = ref.read(achievementRepositoryProvider);
    try {
      final persisted = await repo.recordWeeklyEvent(
        eventType: eventType,
        eventId: eventId,
        activityDate: activityDate,
        now: now,
      );
      if (ref.mounted) {
        state = persisted;
      }
    } on StorageFailure {
      // Preserve original payload safely.
    }
  }

  void notifyEvent({
    required WeeklyChallengeEventType eventType,
    required String eventId,
    required DateTime activityDate,
  }) {
    unawaited(
      recordEvent(
        eventType: eventType,
        eventId: eventId,
        activityDate: activityDate,
      ),
    );
  }
}

final weeklyChallengeProvider =
    NotifierProvider<WeeklyChallengeNotifier, WeeklyChallengeState>(
      WeeklyChallengeNotifier.new,
    );
