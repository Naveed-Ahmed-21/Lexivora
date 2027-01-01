import 'dart:async';
import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/learning_streak_and_challenge.dart';

/// FIFO-serialized local repository for learning streaks and the 30-day
/// learning challenge backed by [PreferencesService].
///
/// Corrupt stored payloads throw [StorageFailure] without overwriting the
/// original saved JSON.
class LocalStreakChallengeRepository {
  LocalStreakChallengeRepository({
    required PreferencesService preferencesService,
  }) : _preferences = preferencesService;

  final PreferencesService _preferences;
  Future<void> _streakWriteChain = Future<void>.value();
  Future<void> _challengeWriteChain = Future<void>.value();

  LearningStreakState readStreakSync() {
    final rawJson = _preferences.getLearningStreakJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return LearningStreakState.empty;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved learning streak data could not be read. Original data has been '
        'preserved.',
      );
    }

    final parsed = LearningStreakState.tryFromMap(decoded);
    if (parsed == null) {
      throw const StorageFailure(
        'Saved learning streak format is invalid. Original data has been '
        'preserved.',
      );
    }
    return parsed;
  }

  Future<LearningStreakState> recordQualifyingDate(DateTime activityDate) {
    final completer = Completer<LearningStreakState>();

    _streakWriteChain = _streakWriteChain.then((_) async {
      try {
        final current = readStreakSync();
        final updated = LearningStreakCalculator.recordQualifyingDate(
          current: current,
          activityDate: activityDate,
        );
        if (!identical(updated, current)) {
          await _preferences.saveLearningStreakJson(
            jsonEncode(updated.toMap()),
          );
        }
        completer.complete(updated);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }

  ThirtyDayChallengeState readChallengeSync() {
    final rawJson = _preferences.getThirtyDayChallengeJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return ThirtyDayChallengeState.empty;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved 30-day challenge data could not be read. Original data has been '
        'preserved.',
      );
    }

    final parsed = ThirtyDayChallengeState.tryFromMap(decoded);
    if (parsed == null) {
      throw const StorageFailure(
        'Saved 30-day challenge format is invalid. Original data has been '
        'preserved.',
      );
    }
    return parsed;
  }

  Future<ThirtyDayChallengeState> completeChallengeDayIfQualified({
    required DateTime activityDate,
    required int completedWordCount,
    int targetWordCount = ThirtyDayChallengeState.dailyWordTarget,
  }) {
    final completer = Completer<ThirtyDayChallengeState>();

    _challengeWriteChain = _challengeWriteChain.then((_) async {
      try {
        final current = readChallengeSync();
        final updated = ThirtyDayChallengeCalculator.completeDayIfQualified(
          current: current,
          activityDate: activityDate,
          completedWordCount: completedWordCount,
          targetWordCount: targetWordCount,
        );
        if (!identical(updated, current)) {
          await _preferences.saveThirtyDayChallengeJson(
            jsonEncode(updated.toMap()),
          );
        }
        completer.complete(updated);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }
}
