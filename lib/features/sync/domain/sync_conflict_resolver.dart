import '../../onboarding/domain/placement_assessment.dart';
import '../../practice/domain/achievements_and_weekly.dart';
import '../../practice/domain/learning_streak_and_challenge.dart';
import '../../practice/domain/quiz_models.dart';
import '../../practice/domain/review_record.dart';
import '../../practice/domain/vocabulary_exposure.dart';
import '../../speaking/domain/speaking_models.dart';
import 'sync_models.dart';

/// Pure, deterministic conflict resolver merging local guest data and remote
/// Firestore state without losing learning progress or duplicating records.
class SyncConflictResolver {
  const SyncConflictResolver._();

  static UserSyncSnapshot merge({
    required UserSyncSnapshot local,
    required UserSyncSnapshot remote,
  }) {
    return UserSyncSnapshot(
      preferences: mergePreferences(local.preferences, remote.preferences),
      dailySessions: mergeDailySessions(
        local.dailySessions,
        remote.dailySessions,
      ),
      reviewRecords: mergeReviewRecords(
        local.reviewRecords,
        remote.reviewRecords,
      ),
      quizAttempts: mergeQuizAttempts(local.quizAttempts, remote.quizAttempts),
      speakingAttempts: mergeSpeakingAttempts(
        local.speakingAttempts,
        remote.speakingAttempts,
      ),
      exposureRecords: mergeExposureRecords(
        local.exposureRecords,
        remote.exposureRecords,
      ),
      streak: mergeStreaks(local.streak, remote.streak),
      thirtyDayChallenge: mergeThirtyDayChallenges(
        local.thirtyDayChallenge,
        remote.thirtyDayChallenge,
      ),
      weeklyChallenge: mergeWeeklyChallenges(
        local.weeklyChallenge,
        remote.weeklyChallenge,
      ),
      achievements: mergeAchievements(local.achievements, remote.achievements),
      placementAssessment: mergePlacementAssessments(
        local.placementAssessment,
        remote.placementAssessment,
      ),
    );
  }

  /// Latest `updatedAt` wins for scalar preferences while never erasing
  /// explicit onboarding completion or overwriting newer cloud settings with
  /// unset local values.
  static SyncedPreferences mergePreferences(
    SyncedPreferences local,
    SyncedPreferences remote,
  ) {
    final localTime = local.updatedAt?.toUtc();
    final remoteTime = remote.updatedAt?.toUtc();

    final SyncedPreferences primary;
    final SyncedPreferences secondary;
    if (localTime == null && remoteTime != null) {
      primary = remote;
      secondary = local;
    } else if (remoteTime == null && localTime != null) {
      primary = local;
      secondary = remote;
    } else if (localTime != null &&
        remoteTime != null &&
        remoteTime.isAfter(localTime)) {
      primary = remote;
      secondary = local;
    } else {
      primary = local;
      secondary = remote;
    }

    return SyncedPreferences(
      hasCompletedOnboarding:
          local.hasCompletedOnboarding || remote.hasCompletedOnboarding,
      displayName: primary.displayName.isNotEmpty
          ? primary.displayName
          : secondary.displayName,
      learningFocusKey: primary.learningFocusKey.isNotEmpty
          ? primary.learningFocusKey
          : secondary.learningFocusKey,
      learningLevelKey: primary.learningLevelKey ?? secondary.learningLevelKey,
      preferredAccentLocale:
          primary.preferredAccentLocale ?? secondary.preferredAccentLocale,
      preferredTtsVoiceName:
          primary.preferredTtsVoiceName ?? secondary.preferredTtsVoiceName,
      preferredTtsVoiceLocale:
          primary.preferredTtsVoiceLocale ?? secondary.preferredTtsVoiceLocale,
      preferredMeaningLanguage:
          primary.preferredMeaningLanguage ??
          secondary.preferredMeaningLanguage,
      updatedAt: primary.updatedAt ?? secondary.updatedAt,
    );
  }

  /// Unions daily word IDs (preserving order) and completed word IDs so no
  /// daily learning progress is ever dropped.
  static Map<String, DailySessionSnapshot> mergeDailySessions(
    Map<String, DailySessionSnapshot> local,
    Map<String, DailySessionSnapshot> remote,
  ) {
    final allKeys = {...local.keys, ...remote.keys}.toList()..sort();
    final merged = <String, DailySessionSnapshot>{};

    for (final dateKey in allKeys) {
      final a = local[dateKey];
      final b = remote[dateKey];
      if (a == null && b != null) {
        merged[dateKey] = b;
        continue;
      }
      if (b == null && a != null) {
        merged[dateKey] = a;
        continue;
      }

      final wordIds = <String>[];
      final seenWords = <String>{};
      for (final id in [...b!.wordIds, ...a!.wordIds]) {
        if (seenWords.add(id)) wordIds.add(id);
      }

      final completedIds = <String>[];
      final seenCompleted = <String>{};
      for (final id in [...b.completedWordIds, ...a.completedWordIds]) {
        if (seenCompleted.add(id)) completedIds.add(id);
      }

      merged[dateKey] = DailySessionSnapshot(
        dateKey: dateKey,
        wordIds: wordIds,
        completedWordIds: completedIds,
      );
    }
    return merged;
  }

  /// Prefers the record with more total reviews, breaking ties by latest
  /// `lastReviewedAt` and latest `nextReviewAt`.
  static Map<String, ReviewRecord> mergeReviewRecords(
    Map<String, ReviewRecord> local,
    Map<String, ReviewRecord> remote,
  ) {
    final merged = Map<String, ReviewRecord>.from(remote);
    for (final entry in local.entries) {
      final existing = merged[entry.key];
      if (existing == null || _shouldReplaceReview(entry.value, existing)) {
        merged[entry.key] = entry.value;
      }
    }
    return merged;
  }

  static bool _shouldReplaceReview(
    ReviewRecord candidate,
    ReviewRecord current,
  ) {
    if (candidate.timesReviewed != current.timesReviewed) {
      return candidate.timesReviewed > current.timesReviewed;
    }
    final candReviewed = candidate.lastReviewedAt?.toUtc();
    final currReviewed = current.lastReviewedAt?.toUtc();
    if (candReviewed != null && currReviewed != null) {
      if (!candReviewed.isAtSameMomentAs(currReviewed)) {
        return candReviewed.isAfter(currReviewed);
      }
    } else if (candReviewed != null && currReviewed == null) {
      return true;
    }
    final candNext = candidate.nextReviewAt?.toUtc();
    final currNext = current.nextReviewAt?.toUtc();
    if (candNext != null && currNext != null) {
      return candNext.isAfter(currNext);
    }
    return false;
  }

  /// Deduplicated append-only merge by stable `attemptId`.
  static List<QuizAttempt> mergeQuizAttempts(
    List<QuizAttempt> local,
    List<QuizAttempt> remote,
  ) {
    final byId = <String, QuizAttempt>{};
    for (final item in [...remote, ...local]) {
      byId.putIfAbsent(item.attemptId, () => item);
    }
    final result = byId.values.toList()
      ..sort((a, b) => b.completedAt.compareTo(a.completedAt));
    return result;
  }

  /// Deduplicated append-only merge by stable `attemptId`.
  static List<SpeakingAttempt> mergeSpeakingAttempts(
    List<SpeakingAttempt> local,
    List<SpeakingAttempt> remote,
  ) {
    final byId = <String, SpeakingAttempt>{};
    for (final item in [...remote, ...local]) {
      byId.putIfAbsent(item.attemptId, () => item);
    }
    final result = byId.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return result;
  }

  /// Keeps the latest exposure timestamp and outcome while preserving the
  /// highest recorded exposure count.
  static Map<String, VocabularyExposureRecord> mergeExposureRecords(
    Map<String, VocabularyExposureRecord> local,
    Map<String, VocabularyExposureRecord> remote,
  ) {
    final merged = Map<String, VocabularyExposureRecord>.from(remote);
    for (final entry in local.entries) {
      final existing = merged[entry.key];
      if (existing == null) {
        merged[entry.key] = entry.value;
        continue;
      }

      final candidate = entry.value;
      final candIsNewer = candidate.lastExposedAt.isAfter(
        existing.lastExposedAt,
      );
      final latestCompleted = _latestDate(
        candidate.lastCompletedAt,
        existing.lastCompletedAt,
      );
      final maxCount =
          candidate.recentExposureCount > existing.recentExposureCount
          ? candidate.recentExposureCount
          : existing.recentExposureCount;

      merged[entry.key] = (candIsNewer ? candidate : existing).copyWith(
        recentExposureCount: maxCount,
        lastCompletedAt: latestCompleted,
      );
    }
    return merged;
  }

  /// Unions all qualifying calendar dates and recomputes streak stats safely.
  static LearningStreakState mergeStreaks(
    LearningStreakState local,
    LearningStreakState remote,
  ) {
    final dates = <String>{
      ...local.qualifyingDateKeys,
      ...remote.qualifyingDateKeys,
    };
    final storedBest = local.bestStreak > remote.bestStreak
        ? local.bestStreak
        : remote.bestStreak;
    final stats = LearningStreakCalculator.recomputeStats(
      qualifyingDateKeys: dates,
      storedBestStreak: storedBest,
    );
    return LearningStreakState(
      currentStreak: stats.latestRun,
      bestStreak: stats.bestStreak,
      lastQualifyingDateKey: stats.lastDateKey,
      qualifyingDateKeys: dates,
    );
  }

  /// Unions unique challenge completion dates chronologically and assigns
  /// sequential day numbers (`1..30`).
  static ThirtyDayChallengeState mergeThirtyDayChallenges(
    ThirtyDayChallengeState local,
    ThirtyDayChallengeState remote,
  ) {
    final uniqueDates = <String>{
      for (final day in local.completedDays) day.completedDateKey,
      for (final day in remote.completedDays) day.completedDateKey,
    }.toList()..sort();

    final cappedDates = uniqueDates.take(ThirtyDayChallengeState.totalDays);
    final mergedDays = <ChallengeDayRecord>[];
    var dayNumber = 1;
    for (final dateKey in cappedDates) {
      mergedDays.add(
        ChallengeDayRecord(dayNumber: dayNumber++, completedDateKey: dateKey),
      );
    }

    final startCandidates = [
      if (local.startedDateKey != null) local.startedDateKey!,
      if (remote.startedDateKey != null) remote.startedDateKey!,
    ]..sort();

    return ThirtyDayChallengeState(
      startedDateKey: startCandidates.isEmpty ? null : startCandidates.first,
      completedDays: mergedDays,
    );
  }

  /// Selects the newest week; if both match the same week, unions counted
  /// event IDs and preserves the earliest completion timestamp.
  static WeeklyChallengeState? mergeWeeklyChallenges(
    WeeklyChallengeState? local,
    WeeklyChallengeState? remote,
  ) {
    if (local == null) return remote;
    if (remote == null) return local;

    if (local.weekStartDateKey != remote.weekStartDateKey) {
      return local.weekStartDateKey.compareTo(remote.weekStartDateKey) >= 0
          ? local
          : remote;
    }

    final events = <String>{
      ...local.countedEventIds,
      ...remote.countedEventIds,
    };
    return WeeklyChallengeState(
      weekId: local.weekId,
      weekStartDateKey: local.weekStartDateKey,
      challengeId: local.challengeId,
      countedEventIds: events,
      completedAt: _earliestDate(local.completedAt, remote.completedAt),
    );
  }

  /// Permanent union preserving each achievement's earliest unlock timestamp.
  static Map<String, UnlockedAchievement> mergeAchievements(
    Map<String, UnlockedAchievement> local,
    Map<String, UnlockedAchievement> remote,
  ) {
    final merged = Map<String, UnlockedAchievement>.from(remote);
    for (final entry in local.entries) {
      final existing = merged[entry.key];
      if (existing == null ||
          entry.value.unlockedAt.isBefore(existing.unlockedAt)) {
        merged[entry.key] = entry.value;
      }
    }
    return merged;
  }

  /// Keeps the most recent placement assessment (preferring non-null).
  static PlacementAssessmentRecord? mergePlacementAssessments(
    PlacementAssessmentRecord? local,
    PlacementAssessmentRecord? remote,
  ) {
    if (local == null) return remote;
    if (remote == null) return local;
    if (local.submissionId == remote.submissionId) return local;
    return local.completedAt.isAfter(remote.completedAt) ? local : remote;
  }

  static DateTime? _latestDate(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  static DateTime? _earliestDate(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isBefore(b) ? a : b;
  }
}
