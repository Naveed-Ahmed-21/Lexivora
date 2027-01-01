import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../shared/providers/app_providers.dart';
import '../data/local_streak_challenge_repository.dart';
import '../domain/learning_streak_and_challenge.dart';

final streakChallengeRepositoryProvider =
    Provider<LocalStreakChallengeRepository>((ref) {
      final prefs = ref.watch(preferencesServiceProvider);
      return LocalStreakChallengeRepository(preferencesService: prefs);
    });

/// Persistent daily learning streak state updated strictly by real completed
/// learning events.
class LearningStreakNotifier extends Notifier<LearningStreakState> {
  bool _storageCorrupt = false;

  @override
  LearningStreakState build() {
    _storageCorrupt = false;
    final repo = ref.watch(streakChallengeRepositoryProvider);
    try {
      return repo.readStreakSync();
    } on StorageFailure {
      _storageCorrupt = true;
      return LearningStreakState.empty;
    }
  }

  /// Records a qualifying completed learning event on [activityDate].
  /// Idempotent per local calendar day.
  Future<void> recordQualifyingActivity(DateTime activityDate) async {
    final updated = LearningStreakCalculator.recordQualifyingDate(
      current: state,
      activityDate: activityDate,
    );
    if (!identical(updated, state)) {
      state = updated;
    }
    if (_storageCorrupt) return;

    final repo = ref.read(streakChallengeRepositoryProvider);
    try {
      final persisted = await repo.recordQualifyingDate(activityDate);
      if (ref.mounted) {
        state = persisted;
      }
    } on StorageFailure {
      // Never lose the already-persisted state or crash the active session.
    }
  }

  /// Non-blocking fire-and-forget wrapper used when completing sessions.
  void notifyQualifyingActivity(DateTime activityDate) {
    unawaited(recordQualifyingActivity(activityDate));
  }
}

final learningStreakProvider =
    NotifierProvider<LearningStreakNotifier, LearningStreakState>(
      LearningStreakNotifier.new,
    );

/// Live evaluated streak accounting for missed calendar days relative to
/// [clockProvider].
final effectiveStreakProvider = Provider<EffectiveStreak>((ref) {
  final streakState = ref.watch(learningStreakProvider);
  final now = ref.watch(clockProvider)();
  return LearningStreakCalculator.evaluate(state: streakState, now: now);
});

/// Persistent 30-day vocabulary challenge tracker (10 learned words per day).
class ThirtyDayChallengeNotifier extends Notifier<ThirtyDayChallengeState> {
  bool _storageCorrupt = false;

  @override
  ThirtyDayChallengeState build() {
    _storageCorrupt = false;
    final repo = ref.watch(streakChallengeRepositoryProvider);
    try {
      return repo.readChallengeSync();
    } on StorageFailure {
      _storageCorrupt = true;
      return ThirtyDayChallengeState.empty;
    }
  }

  /// Marks the next challenge day complete if [completedWordCount] reaches
  /// [targetWordCount] (`10`). Strictly idempotent per date and capped at 30.
  Future<void> recordDailyGoalCompleted({
    required DateTime activityDate,
    required int completedWordCount,
    int targetWordCount = ThirtyDayChallengeState.dailyWordTarget,
  }) async {
    final updated = ThirtyDayChallengeCalculator.completeDayIfQualified(
      current: state,
      activityDate: activityDate,
      completedWordCount: completedWordCount,
      targetWordCount: targetWordCount,
    );
    if (!identical(updated, state)) {
      state = updated;
    }
    if (_storageCorrupt) return;

    final repo = ref.read(streakChallengeRepositoryProvider);
    try {
      final persisted = await repo.completeChallengeDayIfQualified(
        activityDate: activityDate,
        completedWordCount: completedWordCount,
        targetWordCount: targetWordCount,
      );
      if (ref.mounted) {
        state = persisted;
      }
    } on StorageFailure {
      // Preserve existing data and keep the UI usable.
    }
  }
}

final thirtyDayChallengeProvider =
    NotifierProvider<ThirtyDayChallengeNotifier, ThirtyDayChallengeState>(
      ThirtyDayChallengeNotifier.new,
    );
