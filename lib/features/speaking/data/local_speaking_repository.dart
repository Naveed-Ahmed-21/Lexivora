import 'dart:async';
import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/speaking_models.dart';
import '../domain/speaking_repository.dart';

/// Local [SpeakingRepository] backed by [PreferencesService].
///
/// - Writes are serialized in FIFO order to prevent lost updates.
/// - Saving an already-persisted `attemptId` is a safe no-op.
/// - Malformed individual records inside a valid JSON list are skipped.
/// - Corrupted root JSON throws [StorageFailure] without overwriting the
///   original stored payload.
/// - Raw microphone audio is never persisted.
class LocalSpeakingRepository implements SpeakingRepository {
  LocalSpeakingRepository({required PreferencesService preferencesService})
    : _preferences = preferencesService;

  final PreferencesService _preferences;
  Future<void> _writeChain = Future<void>.value();

  @override
  Future<List<SpeakingAttempt>> getAttempts() async {
    final rawJson = _preferences.getSpeakingAttemptsJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return const [];
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved speaking history could not be read. Your original data has been '
        'preserved.',
      );
    }

    if (decoded is! List) {
      throw const StorageFailure(
        'Saved speaking history format is invalid. Your original data has been '
        'preserved.',
      );
    }

    final attempts = <SpeakingAttempt>[];
    final seenIds = <String>{};
    for (final item in decoded) {
      final parsed = SpeakingAttempt.tryFromMap(item);
      if (parsed != null && seenIds.add(parsed.attemptId)) {
        attempts.add(parsed);
      }
    }

    attempts.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return List<SpeakingAttempt>.unmodifiable(attempts);
  }

  @override
  Future<List<SpeakingAttempt>> saveAttempt(SpeakingAttempt attempt) {
    final completer = Completer<List<SpeakingAttempt>>();

    _writeChain = _writeChain.then((_) async {
      try {
        final current = List<SpeakingAttempt>.from(await getAttempts());
        if (current.any(
          (existing) => existing.attemptId == attempt.attemptId,
        )) {
          completer.complete(List<SpeakingAttempt>.unmodifiable(current));
          return;
        }

        current.add(attempt);
        current.sort((a, b) => b.timestamp.compareTo(a.timestamp));

        final encoded = jsonEncode(
          current.map((item) => item.toMap()).toList(),
        );
        await _preferences.saveSpeakingAttemptsJson(encoded);

        completer.complete(List<SpeakingAttempt>.unmodifiable(current));
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }

  @override
  Future<List<SpeakingAttempt>> getRecentAttempts({int limit = 10}) async {
    if (limit <= 0) return const [];
    final all = await getAttempts();
    if (all.length <= limit) return all;
    return List<SpeakingAttempt>.unmodifiable(all.take(limit));
  }

  @override
  SpeakingStats computeStats(List<SpeakingAttempt> attempts) {
    return SpeakingStats.fromAttempts(attempts);
  }
}
