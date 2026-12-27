import 'dart:async';
import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/quiz_attempt_repository.dart';
import '../domain/quiz_models.dart';

/// Local [QuizAttemptRepository] backed by [PreferencesService].
///
/// - Writes are serialized in FIFO order to prevent lost updates.
/// - Saving an already-persisted `attemptId` is a safe no-op (prevents
///   duplicate history entries from rapid taps or retries).
/// - Malformed individual entries inside a valid JSON list are skipped.
/// - Corrupted root JSON throws [StorageFailure] without overwriting the
///   original stored payload.
class LocalQuizAttemptRepository implements QuizAttemptRepository {
  LocalQuizAttemptRepository({required PreferencesService preferencesService})
    : _preferences = preferencesService;

  final PreferencesService _preferences;
  Future<void> _writeChain = Future<void>.value();

  @override
  Future<List<QuizAttempt>> getAttempts() async {
    final rawJson = _preferences.getPracticeAttemptsJson();
    if (rawJson == null || rawJson.trim().isEmpty) {
      return const [];
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const StorageFailure(
        'Saved quiz history could not be read. Your original data has been '
        'preserved.',
      );
    }

    if (decoded is! List) {
      throw const StorageFailure(
        'Saved quiz history format is invalid. Your original data has been '
        'preserved.',
      );
    }

    final attempts = <QuizAttempt>[];
    for (final item in decoded) {
      final parsed = QuizAttempt.tryFromMap(item);
      if (parsed != null) {
        attempts.add(parsed);
      }
    }

    attempts.sort((a, b) => b.completedAt.compareTo(a.completedAt));
    return List<QuizAttempt>.unmodifiable(attempts);
  }

  @override
  Future<List<QuizAttempt>> saveAttempt(QuizAttempt attempt) {
    final completer = Completer<List<QuizAttempt>>();

    _writeChain = _writeChain.then((_) async {
      try {
        final current = List<QuizAttempt>.from(await getAttempts());
        if (current.any(
          (existing) => existing.attemptId == attempt.attemptId,
        )) {
          completer.complete(List<QuizAttempt>.unmodifiable(current));
          return;
        }

        current.add(attempt);
        current.sort((a, b) => b.completedAt.compareTo(a.completedAt));

        final encoded = jsonEncode(
          current.map((item) => item.toMap()).toList(),
        );
        await _preferences.savePracticeAttemptsJson(encoded);

        completer.complete(List<QuizAttempt>.unmodifiable(current));
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }
}
