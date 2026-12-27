import 'quiz_models.dart';

/// Repository contract isolating quiz attempt persistence from controllers
/// and UI widgets.
abstract interface class QuizAttemptRepository {
  /// Returns persisted quiz attempts ordered newest-first.
  Future<List<QuizAttempt>> getAttempts();

  /// Persists [attempt] idempotently by `attemptId` and returns the updated
  /// newest-first list.
  Future<List<QuizAttempt>> saveAttempt(QuizAttempt attempt);
}
