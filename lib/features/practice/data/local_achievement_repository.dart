import 'dart:async';
import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/achievements_and_weekly.dart';

/// FIFO-serialized local implementation of [AchievementRepository] backed by
/// [PreferencesService].
///
/// Corrupt root JSON throws [StorageFailure] without overwriting original data.
class LocalAchievementRepository implements AchievementRepository {
  LocalAchievementRepository({required PreferencesService preferencesService})
    : _preferences = preferencesService;

  final PreferencesService _preferences;
  Future<void> _unlockedWriteChain = Future<void>.value();
  Future<void> _weeklyWriteChain = Future<void>.value();

  @override
  Map<String, UnlockedAchievement> readUnlockedSync() {
    final rawJson = _preferences.getAchievementsJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return const {};
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved achievements could not be read. Original data has been '
        'preserved.',
      );
    }

    if (decoded is! List) {
      throw const StorageFailure(
        'Saved achievements format is invalid. Original data has been '
        'preserved.',
      );
    }

    final unlocked = <String, UnlockedAchievement>{};
    for (final entry in decoded) {
      final parsed = UnlockedAchievement.tryFromMap(entry);
      if (parsed == null) continue;
      unlocked.putIfAbsent(parsed.achievementId, () => parsed);
    }
    return Map<String, UnlockedAchievement>.unmodifiable(unlocked);
  }

  @override
  Future<Map<String, UnlockedAchievement>> saveUnlocked(
    Map<String, UnlockedAchievement> unlocked,
  ) {
    final completer = Completer<Map<String, UnlockedAchievement>>();

    _unlockedWriteChain = _unlockedWriteChain.then((_) async {
      try {
        final existing = Map<String, UnlockedAchievement>.from(
          readUnlockedSync(),
        );
        var changed = false;
        for (final entry in unlocked.entries) {
          if (!existing.containsKey(entry.key)) {
            existing[entry.key] = entry.value;
            changed = true;
          }
        }

        final immutable = Map<String, UnlockedAchievement>.unmodifiable(
          existing,
        );
        if (changed) {
          final encoded = jsonEncode(
            immutable.values.map((item) => item.toMap()).toList(),
          );
          await _preferences.saveAchievementsJson(encoded);
        }
        completer.complete(immutable);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }

  @override
  WeeklyChallengeState? readWeeklyChallengeSync() {
    final rawJson = _preferences.getWeeklyChallengeJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return null;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved weekly challenge could not be read. Original data has been '
        'preserved.',
      );
    }

    final parsed = WeeklyChallengeState.tryFromMap(decoded);
    if (parsed == null) {
      throw const StorageFailure(
        'Saved weekly challenge format is invalid. Original data has been '
        'preserved.',
      );
    }
    return parsed;
  }

  @override
  Future<WeeklyChallengeState> recordWeeklyEvent({
    required WeeklyChallengeEventType eventType,
    required String eventId,
    required DateTime activityDate,
    required DateTime now,
  }) {
    final completer = Completer<WeeklyChallengeState>();

    _weeklyWriteChain = _weeklyWriteChain.then((_) async {
      try {
        final current = readWeeklyChallengeSync();
        final updated = WeeklyChallengeEvaluator.recordEvent(
          current: current,
          eventType: eventType,
          eventId: eventId,
          activityDate: activityDate,
          now: now,
        );
        if (current == null ||
            current.weekId != updated.weekId ||
            current.countedEventIds.length != updated.countedEventIds.length ||
            current.completedAt != updated.completedAt) {
          await _preferences.saveWeeklyChallengeJson(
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
