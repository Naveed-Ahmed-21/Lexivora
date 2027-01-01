import '../../../core/utils/date_key.dart';

/// Categories for Lexivora local achievements.
enum AchievementCategory {
  vocabulary('Vocabulary'),
  consistency('Consistency'),
  practice('Practice'),
  challenge('30-day challenge');

  const AchievementCategory(this.label);

  final String label;
}

/// Immutable static definition of a measurable achievement.
class AchievementDefinition {
  const AchievementDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.unlockCondition,
    required this.category,
    required this.target,
  });

  final String id;
  final String title;
  final String description;
  final String unlockCondition;
  final AchievementCategory category;
  final int target;
}

/// Persisted record marking an achievement as permanently unlocked.
class UnlockedAchievement {
  const UnlockedAchievement({
    required this.achievementId,
    required this.unlockedAt,
  });

  final String achievementId;
  final DateTime unlockedAt;

  Map<String, Object?> toMap() => {
    'achievementId': achievementId,
    'unlockedAt': unlockedAt.toIso8601String(),
  };

  static UnlockedAchievement? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawId = raw['achievementId'];
    if (rawId is! String || rawId.trim().isEmpty) return null;

    final rawDate = raw['unlockedAt'];
    if (rawDate is! String) return null;
    final unlockedAt = DateTime.tryParse(rawDate)?.toLocal();
    if (unlockedAt == null) return null;

    return UnlockedAchievement(
      achievementId: rawId.trim(),
      unlockedAt: unlockedAt,
    );
  }
}

/// Live computed progress view for a single achievement.
class AchievementProgress {
  const AchievementProgress({
    required this.definition,
    required this.current,
    required this.isUnlocked,
    this.unlockedAt,
  });

  final AchievementDefinition definition;
  final int current;
  final bool isUnlocked;
  final DateTime? unlockedAt;

  int get target => definition.target;
  int get clampedCurrent => current.clamp(0, target);
  double get ratio => target <= 0 ? 0.0 : (clampedCurrent / target).clamp(0, 1);
}

/// Real, verified learning metrics used to evaluate achievements without
/// fabricating unsupported statistics.
class AchievementMetrics {
  const AchievementMetrics({
    required this.dailyVocabSessionsCompleted,
    required this.reviewedWordsCount,
    required this.qualifyingDaysCount,
    required this.bestStreak,
    required this.mcqSessionsCompleted,
    required this.matchingSessionsCompleted,
    required this.sentenceSessionsCompleted,
    required this.speakingExercisesCompleted,
    required this.challengeDaysCompleted,
  });

  static const AchievementMetrics zero = AchievementMetrics(
    dailyVocabSessionsCompleted: 0,
    reviewedWordsCount: 0,
    qualifyingDaysCount: 0,
    bestStreak: 0,
    mcqSessionsCompleted: 0,
    matchingSessionsCompleted: 0,
    sentenceSessionsCompleted: 0,
    speakingExercisesCompleted: 0,
    challengeDaysCompleted: 0,
  );

  final int dailyVocabSessionsCompleted;
  final int reviewedWordsCount;
  final int qualifyingDaysCount;
  final int bestStreak;
  final int mcqSessionsCompleted;
  final int matchingSessionsCompleted;
  final int sentenceSessionsCompleted;
  final int speakingExercisesCompleted;
  final int challengeDaysCompleted;

  int valueFor(String achievementId) {
    return switch (achievementId) {
      'vocab_first_session' => dailyVocabSessionsCompleted,
      'vocab_reviewed_50' ||
      'vocab_reviewed_100' ||
      'vocab_reviewed_250' => reviewedWordsCount,
      'streak_1' => qualifyingDaysCount,
      'streak_3' || 'streak_7' || 'streak_14' || 'streak_30' => bestStreak,
      'practice_first_quiz' || 'practice_quiz_10' => mcqSessionsCompleted,
      'practice_matching_10' => matchingSessionsCompleted,
      'practice_sentence_10' => sentenceSessionsCompleted,
      'practice_first_speaking' ||
      'practice_speaking_10' => speakingExercisesCompleted,
      'challenge_first_day' ||
      'challenge_complete_30' => challengeDaysCompleted,
      _ => 0,
    };
  }
}

/// Curated, strictly measurable local achievement definitions.
const List<AchievementDefinition> kAchievementDefinitions = [
  // Vocabulary
  AchievementDefinition(
    id: 'vocab_first_session',
    title: 'First Words',
    description: 'Completed your first full 10-word daily vocabulary session.',
    unlockCondition: 'Complete 1 daily vocabulary session (10 words).',
    category: AchievementCategory.vocabulary,
    target: 1,
  ),
  AchievementDefinition(
    id: 'vocab_reviewed_50',
    title: 'Word Builder',
    description: 'Reviewed 50 distinct words in spaced-repetition flashcards.',
    unlockCondition: 'Review 50 distinct words in flashcards.',
    category: AchievementCategory.vocabulary,
    target: 50,
  ),
  AchievementDefinition(
    id: 'vocab_reviewed_100',
    title: 'Vocabulary Explorer',
    description: 'Reviewed 100 distinct words in spaced-repetition flashcards.',
    unlockCondition: 'Review 100 distinct words in flashcards.',
    category: AchievementCategory.vocabulary,
    target: 100,
  ),
  AchievementDefinition(
    id: 'vocab_reviewed_250',
    title: 'Vocabulary Master',
    description: 'Reviewed 250 distinct words in spaced-repetition flashcards.',
    unlockCondition: 'Review 250 distinct words in flashcards.',
    category: AchievementCategory.vocabulary,
    target: 250,
  ),
  // Consistency
  AchievementDefinition(
    id: 'streak_1',
    title: 'First Step',
    description: 'Completed a qualifying learning activity on your first day.',
    unlockCondition: 'Complete learning activity on 1 day.',
    category: AchievementCategory.consistency,
    target: 1,
  ),
  AchievementDefinition(
    id: 'streak_3',
    title: 'Three-Day Streak',
    description: 'Practiced English for 3 consecutive calendar days.',
    unlockCondition: 'Reach a 3-day learning streak.',
    category: AchievementCategory.consistency,
    target: 3,
  ),
  AchievementDefinition(
    id: 'streak_7',
    title: 'Seven-Day Streak',
    description: 'Practiced English for 7 consecutive calendar days.',
    unlockCondition: 'Reach a 7-day learning streak.',
    category: AchievementCategory.consistency,
    target: 7,
  ),
  AchievementDefinition(
    id: 'streak_14',
    title: 'Fourteen-Day Streak',
    description: 'Maintained a steady 14-day learning habit.',
    unlockCondition: 'Reach a 14-day learning streak.',
    category: AchievementCategory.consistency,
    target: 14,
  ),
  AchievementDefinition(
    id: 'streak_30',
    title: 'Thirty-Day Streak',
    description: 'Built a full 30-day consecutive learning streak.',
    unlockCondition: 'Reach a 30-day learning streak.',
    category: AchievementCategory.consistency,
    target: 30,
  ),
  // Practice
  AchievementDefinition(
    id: 'practice_first_quiz',
    title: 'First Quiz',
    description: 'Completed your first multiple-choice vocabulary quiz.',
    unlockCondition: 'Complete 1 multiple-choice quiz.',
    category: AchievementCategory.practice,
    target: 1,
  ),
  AchievementDefinition(
    id: 'practice_quiz_10',
    title: 'Quiz Explorer',
    description: 'Completed 10 multiple-choice vocabulary quizzes.',
    unlockCondition: 'Complete 10 multiple-choice quizzes.',
    category: AchievementCategory.practice,
    target: 10,
  ),
  AchievementDefinition(
    id: 'practice_matching_10',
    title: 'Matching Master',
    description: 'Completed 10 word-to-meaning matching rounds.',
    unlockCondition: 'Complete 10 matching sessions.',
    category: AchievementCategory.practice,
    target: 10,
  ),
  AchievementDefinition(
    id: 'practice_sentence_10',
    title: 'Sentence Builder',
    description: 'Completed 10 sentence-completion sessions.',
    unlockCondition: 'Complete 10 sentence-completion sessions.',
    category: AchievementCategory.practice,
    target: 10,
  ),
  AchievementDefinition(
    id: 'practice_first_speaking',
    title: 'Speaking Starter',
    description: 'Completed your first speaking practice exercise.',
    unlockCondition: 'Complete 1 speaking exercise.',
    category: AchievementCategory.practice,
    target: 1,
  ),
  AchievementDefinition(
    id: 'practice_speaking_10',
    title: 'Speaking Regular',
    description: 'Completed 10 speaking practice exercises.',
    unlockCondition: 'Complete 10 speaking exercises.',
    category: AchievementCategory.practice,
    target: 10,
  ),
  // Challenge
  AchievementDefinition(
    id: 'challenge_first_day',
    title: 'Challenge Starter',
    description: 'Completed Day 1 of the 30-day vocabulary challenge.',
    unlockCondition: 'Complete 1 day in the 30-day challenge.',
    category: AchievementCategory.challenge,
    target: 1,
  ),
  AchievementDefinition(
    id: 'challenge_complete_30',
    title: 'Challenge Finisher',
    description: 'Completed all 30 days of the 30-day vocabulary challenge.',
    unlockCondition: 'Complete all 30 days of the 30-day challenge.',
    category: AchievementCategory.challenge,
    target: 30,
  ),
];

/// Looks up an [AchievementDefinition] by its stable [id].
AchievementDefinition? findAchievementById(String id) {
  for (final def in kAchievementDefinitions) {
    if (def.id == id) return def;
  }
  return null;
}

/// Pure Dart achievement evaluator guaranteeing idempotent unlocks.
class AchievementEvaluator {
  const AchievementEvaluator._();

  /// Returns a map containing existing [unlocked] records plus any newly
  /// unlocked achievements (preserving original `unlockedAt` timestamps).
  static Map<String, UnlockedAchievement> computeUpdatedUnlocks({
    required Map<String, UnlockedAchievement> existing,
    required AchievementMetrics metrics,
    required DateTime now,
  }) {
    final next = Map<String, UnlockedAchievement>.from(existing);
    var changed = false;

    for (final def in kAchievementDefinitions) {
      if (next.containsKey(def.id)) continue;
      final value = metrics.valueFor(def.id);
      if (value >= def.target) {
        next[def.id] = UnlockedAchievement(
          achievementId: def.id,
          unlockedAt: now.toLocal(),
        );
        changed = true;
      }
    }

    if (!changed) return existing;
    return Map<String, UnlockedAchievement>.unmodifiable(next);
  }

  /// Builds progress snapshots for every achievement definition.
  static List<AchievementProgress> buildProgressList({
    required Map<String, UnlockedAchievement> unlocked,
    required AchievementMetrics metrics,
  }) {
    return List<AchievementProgress>.unmodifiable(
      kAchievementDefinitions.map((def) {
        final unlock = unlocked[def.id];
        return AchievementProgress(
          definition: def,
          current: metrics.valueFor(def.id),
          isUnlocked: unlock != null,
          unlockedAt: unlock?.unlockedAt,
        );
      }),
    );
  }
}

/// Supported event types counted by curated weekly challenges.
enum WeeklyChallengeEventType {
  dailyVocabSession('daily_vocab'),
  practiceSession('practice'),
  speakingExercise('speaking'),
  activeDay('active_day');

  const WeeklyChallengeEventType(this.key);

  final String key;
}

/// Static definition of a curated weekly challenge.
class WeeklyChallengeDefinition {
  const WeeklyChallengeDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.eventType,
    required this.target,
  });

  final String id;
  final String title;
  final String description;
  final WeeklyChallengeEventType eventType;
  final int target;
}

const List<WeeklyChallengeDefinition> kWeeklyChallengeDefinitions = [
  WeeklyChallengeDefinition(
    id: 'weekly_daily_vocab_5',
    title: 'Complete 5 daily sessions',
    description:
        'Finish your 10-word daily vocabulary goal on 5 days this week.',
    eventType: WeeklyChallengeEventType.dailyVocabSession,
    target: 5,
  ),
  WeeklyChallengeDefinition(
    id: 'weekly_practice_3',
    title: 'Complete 3 practice sessions',
    description:
        'Finish 3 quiz, matching, or sentence-completion sessions this week.',
    eventType: WeeklyChallengeEventType.practiceSession,
    target: 3,
  ),
  WeeklyChallengeDefinition(
    id: 'weekly_speaking_3',
    title: 'Complete 3 speaking exercises',
    description: 'Finish and save 3 speaking practice exercises this week.',
    eventType: WeeklyChallengeEventType.speakingExercise,
    target: 3,
  ),
  WeeklyChallengeDefinition(
    id: 'weekly_active_days_5',
    title: 'Learn on 5 distinct days',
    description:
        'Complete qualifying learning activity on 5 different days this week.',
    eventType: WeeklyChallengeEventType.activeDay,
    target: 5,
  ),
];

/// DST-safe local calendar week helpers (Monday 00:00 through Sunday 23:59).
class LocalWeekHelper {
  const LocalWeekHelper._();

  /// Returns local midnight of the Monday starting [date]'s calendar week.
  static DateTime weekStartMonday(DateTime date) {
    final local = date.toLocal();
    final offsetFromMonday = local.weekday - DateTime.monday;
    return DateTime(local.year, local.month, local.day - offsetFromMonday);
  }

  /// Stable week identifier keyed by the Monday local date (`week_yyyy-MM-dd`).
  /// Immune to ISO-year vs calendar-year boundary edge cases.
  static String weekIdFor(DateTime date) {
    return 'week_${DateKey.fromLocalDate(weekStartMonday(date))}';
  }

  /// Number of remaining calendar days *after* today in the current week
  /// (`Monday = 6`, ..., `Sunday = 0`).
  static int remainingDaysAfterToday(DateTime date) {
    final local = date.toLocal();
    return DateTime.sunday - local.weekday;
  }

  /// Checks whether [activityDate] falls inside [weekStartDateKey]'s Monday–Sunday week.
  static bool isDateInWeek({
    required DateTime activityDate,
    required String weekStartDateKey,
  }) {
    final monday = DateKey.tryParseLocalDate(weekStartDateKey);
    if (monday == null) return false;
    final diff = DateKey.calendarDayDifference(activityDate, monday);
    return diff >= 0 && diff <= 6;
  }

  /// Deterministically selects one of the curated weekly challenges for [weekStart].
  static WeeklyChallengeDefinition challengeForWeek(DateTime weekStart) {
    final hash = DateKey.stableHash(weekIdFor(weekStart));
    return kWeeklyChallengeDefinitions[hash %
        kWeeklyChallengeDefinitions.length];
  }
}

/// Persisted state for the active local calendar week's challenge.
class WeeklyChallengeState {
  WeeklyChallengeState({
    required this.weekId,
    required this.weekStartDateKey,
    required this.challengeId,
    Set<String> countedEventIds = const {},
    this.completedAt,
  }) : countedEventIds = Set<String>.unmodifiable(countedEventIds);

  final String weekId;
  final String weekStartDateKey;
  final String challengeId;
  final Set<String> countedEventIds;
  final DateTime? completedAt;

  WeeklyChallengeDefinition get definition {
    for (final def in kWeeklyChallengeDefinitions) {
      if (def.id == challengeId) return def;
    }
    return kWeeklyChallengeDefinitions.first;
  }

  int get currentCount => countedEventIds.length;
  int get targetCount => definition.target;
  int get clampedCount => currentCount.clamp(0, targetCount);
  bool get isComplete => completedAt != null || currentCount >= targetCount;
  double get progress =>
      targetCount <= 0 ? 0.0 : (clampedCount / targetCount).clamp(0, 1);

  Map<String, Object?> toMap() {
    final sortedIds = countedEventIds.toList()..sort();
    return {
      'weekId': weekId,
      'weekStartDateKey': weekStartDateKey,
      'challengeId': challengeId,
      'countedEventIds': sortedIds,
      'completedAt': completedAt?.toIso8601String(),
    };
  }

  static WeeklyChallengeState? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawWeekId = raw['weekId'];
    final rawStartKey = raw['weekStartDateKey'];
    final rawChallengeId = raw['challengeId'];
    if (rawWeekId is! String || rawWeekId.trim().isEmpty) return null;
    if (rawStartKey is! String ||
        DateKey.tryParseLocalDate(rawStartKey) == null) {
      return null;
    }
    if (rawChallengeId is! String ||
        !kWeeklyChallengeDefinitions.any((d) => d.id == rawChallengeId)) {
      return null;
    }

    final events = <String>{};
    final rawEvents = raw['countedEventIds'];
    if (rawEvents is List) {
      for (final item in rawEvents) {
        if (item is String && item.trim().isNotEmpty) {
          events.add(item.trim());
        }
      }
    } else if (rawEvents != null) {
      return null;
    }

    DateTime? completedAt;
    final rawCompleted = raw['completedAt'];
    if (rawCompleted != null) {
      if (rawCompleted is! String) return null;
      completedAt = DateTime.tryParse(rawCompleted)?.toLocal();
      if (completedAt == null) return null;
    }

    return WeeklyChallengeState(
      weekId: rawWeekId.trim(),
      weekStartDateKey: rawStartKey.trim(),
      challengeId: rawChallengeId.trim(),
      countedEventIds: events,
      completedAt: completedAt,
    );
  }
}

/// Pure Dart rollover and idempotent event-counting logic for weekly challenges.
class WeeklyChallengeEvaluator {
  const WeeklyChallengeEvaluator._();

  static WeeklyChallengeState createForDate(DateTime now) {
    final monday = LocalWeekHelper.weekStartMonday(now);
    final def = LocalWeekHelper.challengeForWeek(monday);
    return WeeklyChallengeState(
      weekId: LocalWeekHelper.weekIdFor(monday),
      weekStartDateKey: DateKey.fromLocalDate(monday),
      challengeId: def.id,
    );
  }

  /// Ensures [current] matches [now]'s local calendar week, rolling over
  /// cleanly without altering achievements, streaks, or 30-day challenge data.
  static WeeklyChallengeState ensureCurrentWeek({
    required WeeklyChallengeState? current,
    required DateTime now,
  }) {
    final expectedWeekId = LocalWeekHelper.weekIdFor(now);
    if (current != null && current.weekId == expectedWeekId) {
      return current;
    }
    return createForDate(now);
  }

  /// Records [eventId] if it matches the active challenge's [eventType], falls
  /// within the active calendar week, and has not already been counted.
  static WeeklyChallengeState recordEvent({
    required WeeklyChallengeState? current,
    required WeeklyChallengeEventType eventType,
    required String eventId,
    required DateTime activityDate,
    required DateTime now,
  }) {
    final active = ensureCurrentWeek(current: current, now: now);
    if (active.definition.eventType != eventType) return active;

    final trimmedId = eventId.trim();
    if (trimmedId.isEmpty) return active;
    if (!LocalWeekHelper.isDateInWeek(
      activityDate: activityDate,
      weekStartDateKey: active.weekStartDateKey,
    )) {
      return active;
    }
    if (active.countedEventIds.contains(trimmedId)) return active;

    final nextEvents = Set<String>.from(active.countedEventIds)..add(trimmedId);
    final nextCompletedAt =
        active.completedAt ??
        (nextEvents.length >= active.targetCount ? now.toLocal() : null);

    return WeeklyChallengeState(
      weekId: active.weekId,
      weekStartDateKey: active.weekStartDateKey,
      challengeId: active.challengeId,
      countedEventIds: nextEvents,
      completedAt: nextCompletedAt,
    );
  }
}

/// Abstract repository contract for persisted achievements & weekly challenges.
abstract interface class AchievementRepository {
  Map<String, UnlockedAchievement> readUnlockedSync();
  Future<Map<String, UnlockedAchievement>> saveUnlocked(
    Map<String, UnlockedAchievement> unlocked,
  );
  WeeklyChallengeState? readWeeklyChallengeSync();
  Future<WeeklyChallengeState> recordWeeklyEvent({
    required WeeklyChallengeEventType eventType,
    required String eventId,
    required DateTime activityDate,
    required DateTime now,
  });
}
