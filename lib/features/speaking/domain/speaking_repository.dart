import 'speaking_models.dart';

/// Persistence contract for completed speaking practice attempts.
abstract interface class SpeakingRepository {
  /// Returns all valid persisted attempts ordered newest-first.
  Future<List<SpeakingAttempt>> getAttempts();

  /// Persists [attempt] idempotently by `attemptId` and returns the updated
  /// newest-first history.
  Future<List<SpeakingAttempt>> saveAttempt(SpeakingAttempt attempt);

  /// Returns up to [limit] most recent attempts.
  Future<List<SpeakingAttempt>> getRecentAttempts({int limit = 10});

  /// Computes honest speaking statistics from [attempts].
  SpeakingStats computeStats(List<SpeakingAttempt> attempts);
}
