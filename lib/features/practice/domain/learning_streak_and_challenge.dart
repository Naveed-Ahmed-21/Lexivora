import 'dart:math';

import '../../../core/utils/date_key.dart';

/// Persisted daily learning streak state derived strictly from real completed
/// learning events across local calendar days.
class LearningStreakState {
  LearningStreakState({
    this.currentStreak = 0,
    this.bestStreak = 0,
    this.lastQualifyingDateKey,
    Set<String> qualifyingDateKeys = const {},
  }) : qualifyingDateKeys = Set<String>.unmodifiable(qualifyingDateKeys);

  static final LearningStreakState empty = LearningStreakState();

  final int currentStreak;
  final int bestStreak;
  final String? lastQualifyingDateKey;
  final Set<String> qualifyingDateKeys;

  Map<String, Object?> toMap() {
    final sortedDates = qualifyingDateKeys.toList()..sort();
    return {
      'currentStreak': currentStreak,
      'bestStreak': bestStreak,
      'lastQualifyingDateKey': lastQualifyingDateKey,
      'qualifyingDateKeys': sortedDates,
    };
  }

  /// Strictly deserializes a stored map, returning `null` if invalid.
  static LearningStreakState? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawCurrent = raw['currentStreak'];
    final rawBest = raw['bestStreak'];
    if (rawCurrent is! int || rawCurrent < 0) return null;
    if (rawBest is! int || rawBest < 0) return null;

    final rawLast = raw['lastQualifyingDateKey'];
    String? lastKey;
    if (rawLast != null) {
      if (rawLast is! String || DateKey.tryParseLocalDate(rawLast) == null) {
        return null;
      }
      lastKey = rawLast.trim();
    }

    final validDates = <String>{};
    final rawDates = raw['qualifyingDateKeys'];
    if (rawDates is List) {
      for (final entry in rawDates) {
        if (entry is String && DateKey.tryParseLocalDate(entry) != null) {
          validDates.add(entry.trim());
        }
      }
    } else if (rawDates != null) {
      return null;
    }

    if (lastKey != null) {
      validDates.add(lastKey);
    }

    final recomputed = LearningStreakCalculator.recomputeStats(
      qualifyingDateKeys: validDates,
      storedBestStreak: rawBest,
    );

    return LearningStreakState(
      currentStreak: recomputed.latestRun,
      bestStreak: recomputed.bestStreak,
      lastQualifyingDateKey: recomputed.lastDateKey,
      qualifyingDateKeys: validDates,
    );
  }
}

/// Live streak snapshot evaluated against a specific local calendar day.
class EffectiveStreak {
  const EffectiveStreak({
    required this.currentStreak,
    required this.bestStreak,
    required this.lastQualifyingDateKey,
    required this.qualifiedToday,
  });

  final int currentStreak;
  final int bestStreak;
  final String? lastQualifyingDateKey;
  final bool qualifiedToday;

  bool get hasHistory => bestStreak > 0;
}

/// Pure Dart calculator for consecutive local calendar-day learning streaks.
class LearningStreakCalculator {
  const LearningStreakCalculator._();

  /// Records a qualifying learning activity on [activityDate] idempotently and
  /// returns updated persisted streak metrics relative to [now].
  static LearningStreakState recordQualifyingDate({
    required LearningStreakState current,
    required DateTime activityDate,
  }) {
    final dateKey = DateKey.fromLocalDate(activityDate);
    if (current.qualifyingDateKeys.contains(dateKey)) {
      return current;
    }

    final updatedDates = Set<String>.from(current.qualifyingDateKeys)
      ..add(dateKey);
    final stats = recomputeStats(
      qualifyingDateKeys: updatedDates,
      storedBestStreak: current.bestStreak,
    );

    return LearningStreakState(
      currentStreak: stats.latestRun,
      bestStreak: stats.bestStreak,
      lastQualifyingDateKey: stats.lastDateKey,
      qualifyingDateKeys: updatedDates,
    );
  }

  /// Evaluates the live streak relative to [now]'s local calendar day.
  ///
  /// - If the latest qualifying day is today (`diff == 0`) or yesterday
  ///   (`diff == 1`), the active streak is preserved.
  /// - If at least one full calendar day has been missed (`diff >= 2`),
  ///   `currentStreak` resets to `0` while `bestStreak` is preserved.
  static EffectiveStreak evaluate({
    required LearningStreakState state,
    required DateTime now,
  }) {
    final todayKey = DateKey.fromLocalDate(now);
    final today = DateKey.tryParseLocalDate(todayKey)!;
    final qualifiedToday = state.qualifyingDateKeys.contains(todayKey);

    final stats = recomputeStats(
      qualifyingDateKeys: state.qualifyingDateKeys,
      storedBestStreak: state.bestStreak,
    );
    final lastKey = stats.lastDateKey;
    if (lastKey == null) {
      return EffectiveStreak(
        currentStreak: 0,
        bestStreak: stats.bestStreak,
        lastQualifyingDateKey: null,
        qualifiedToday: false,
      );
    }

    final lastDate = DateKey.tryParseLocalDate(lastKey)!;
    final gapDays = DateKey.calendarDayDifference(today, lastDate);
    final effectiveCurrent = gapDays <= 1 ? stats.latestRun : 0;

    return EffectiveStreak(
      currentStreak: max(0, effectiveCurrent),
      bestStreak: max(effectiveCurrent, stats.bestStreak),
      lastQualifyingDateKey: lastKey,
      qualifiedToday: qualifiedToday,
    );
  }

  /// Recomputes the longest run ending at the most recent date and the all-time
  /// best run using DST-safe calendar-day arithmetic.
  static ({int latestRun, int bestStreak, String? lastDateKey}) recomputeStats({
    required Set<String> qualifyingDateKeys,
    required int storedBestStreak,
  }) {
    final parsed = <DateTime>[];
    for (final key in qualifyingDateKeys) {
      final date = DateKey.tryParseLocalDate(key);
      if (date != null) parsed.add(date);
    }
    if (parsed.isEmpty) {
      return (
        latestRun: 0,
        bestStreak: max(0, storedBestStreak),
        lastDateKey: null,
      );
    }

    parsed.sort();
    var bestRun = 1;
    var activeRun = 1;
    for (var i = 1; i < parsed.length; i++) {
      final diff = DateKey.calendarDayDifference(parsed[i], parsed[i - 1]);
      if (diff == 1) {
        activeRun++;
        if (activeRun > bestRun) bestRun = activeRun;
      } else if (diff > 1) {
        activeRun = 1;
      }
    }

    return (
      latestRun: activeRun,
      bestStreak: max(storedBestStreak, bestRun),
      lastDateKey: DateKey.fromLocalDate(parsed.last),
    );
  }
}

/// Persisted completion entry for a single day slot (`1..30`) in the 30-day
/// learning challenge.
class ChallengeDayRecord {
  const ChallengeDayRecord({
    required this.dayNumber,
    required this.completedDateKey,
  });

  final int dayNumber;
  final String completedDateKey;

  Map<String, Object?> toMap() => {
    'dayNumber': dayNumber,
    'completedDateKey': completedDateKey,
  };

  static ChallengeDayRecord? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawDay = raw['dayNumber'];
    if (rawDay is! int ||
        rawDay < 1 ||
        rawDay > ThirtyDayChallengeState.totalDays) {
      return null;
    }

    final rawDate = raw['completedDateKey'];
    if (rawDate is! String || DateKey.tryParseLocalDate(rawDate) == null) {
      return null;
    }

    return ChallengeDayRecord(
      dayNumber: rawDay,
      completedDateKey: rawDate.trim(),
    );
  }
}

/// Persistent 30-day vocabulary challenge state (10 learned words per day).
///
/// Challenge-day numbers (`1..30`) are strictly decoupled from calendar dates:
/// missing a day never deletes completed days, and learners resume seamlessly
/// at the next uncompleted challenge day.
class ThirtyDayChallengeState {
  ThirtyDayChallengeState({
    this.startedDateKey,
    List<ChallengeDayRecord> completedDays = const [],
  }) : completedDays = List<ChallengeDayRecord>.unmodifiable(completedDays);

  static const int totalDays = 30;
  static const int dailyWordTarget = 10;

  static final ThirtyDayChallengeState empty = ThirtyDayChallengeState();

  final String? startedDateKey;
  final List<ChallengeDayRecord> completedDays;

  int get completedCount => completedDays.length;
  int get remainingDays => max(0, totalDays - completedCount);
  bool get isComplete => completedCount >= totalDays;
  double get progress => (completedCount / totalDays).clamp(0.0, 1.0);

  /// Returns `true` if a challenge day has already been completed on [dateKey].
  bool hasCompletedOnDate(String dateKey) {
    final normalized = dateKey.trim();
    return completedDays.any((day) => day.completedDateKey == normalized);
  }

  /// Looks up the completed record for challenge [dayNumber] (`1..30`), if any.
  ChallengeDayRecord? recordForDay(int dayNumber) {
    for (final day in completedDays) {
      if (day.dayNumber == dayNumber) return day;
    }
    return null;
  }

  /// Current active challenge day number (`1..30`).
  int currentDayNumber({required String todayDateKey}) {
    if (isComplete) return totalDays;
    if (hasCompletedOnDate(todayDateKey)) return completedCount;
    return min(totalDays, completedCount + 1);
  }

  Map<String, Object?> toMap() => {
    'startedDateKey': startedDateKey,
    'completedDays': completedDays.map((day) => day.toMap()).toList(),
  };

  /// Strictly deserializes a stored challenge map, skipping malformed entries
  /// and enforcing unique day numbers and completion dates.
  static ThirtyDayChallengeState? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawStarted = raw['startedDateKey'];
    String? startedKey;
    if (rawStarted != null) {
      if (rawStarted is! String ||
          DateKey.tryParseLocalDate(rawStarted) == null) {
        return null;
      }
      startedKey = rawStarted.trim();
    }

    final rawDays = raw['completedDays'];
    if (rawDays is! List) return null;

    final seenNumbers = <int>{};
    final seenDates = <String>{};
    final parsedDays = <ChallengeDayRecord>[];

    for (final item in rawDays) {
      final record = ChallengeDayRecord.tryFromMap(item);
      if (record == null) continue;
      if (seenNumbers.contains(record.dayNumber) ||
          seenDates.contains(record.completedDateKey)) {
        continue;
      }
      seenNumbers.add(record.dayNumber);
      seenDates.add(record.completedDateKey);
      parsedDays.add(record);
    }

    parsedDays.sort((a, b) => a.dayNumber.compareTo(b.dayNumber));
    return ThirtyDayChallengeState(
      startedDateKey: startedKey,
      completedDays: parsedDays,
    );
  }
}

/// Pure Dart progression logic for the 30-day vocabulary learning challenge.
class ThirtyDayChallengeCalculator {
  const ThirtyDayChallengeCalculator._();

  /// Marks the next challenge day complete when the learner meets the 10-word
  /// daily vocabulary target on [activityDate].
  ///
  /// Strictly idempotent:
  /// - Does nothing if [completedWordCount] < [targetWordCount].
  /// - Does nothing if [activityDate] already completed a challenge day.
  /// - Does nothing once all 30 challenge days are complete.
  static ThirtyDayChallengeState completeDayIfQualified({
    required ThirtyDayChallengeState current,
    required DateTime activityDate,
    required int completedWordCount,
    int targetWordCount = ThirtyDayChallengeState.dailyWordTarget,
  }) {
    if (completedWordCount < targetWordCount || targetWordCount <= 0) {
      return current;
    }
    if (current.isComplete) {
      return current;
    }

    final dateKey = DateKey.fromLocalDate(activityDate);
    if (current.hasCompletedOnDate(dateKey)) {
      return current;
    }

    final nextDayNumber = current.completedCount + 1;
    if (nextDayNumber > ThirtyDayChallengeState.totalDays) {
      return current;
    }

    final nextDays = [
      ...current.completedDays,
      ChallengeDayRecord(dayNumber: nextDayNumber, completedDateKey: dateKey),
    ];

    return ThirtyDayChallengeState(
      startedDateKey: current.startedDateKey ?? dateKey,
      completedDays: nextDays,
    );
  }
}
