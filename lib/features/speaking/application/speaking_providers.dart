import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_providers.dart';
import '../data/local_speaking_repository.dart';
import '../domain/speaking_exercise_generator.dart';
import '../domain/speaking_feedback.dart';
import '../domain/speaking_models.dart';
import '../domain/speaking_repository.dart';
import '../domain/transcription_comparator.dart';
import 'speaking_session_controller.dart';

/// Deterministic transcript normalizer/comparator provider.
final transcriptionComparatorProvider = Provider<TranscriptionComparator>(
  (ref) => const TranscriptionComparator(),
);

/// Deterministic honest speaking feedback evaluator provider.
final speakingFeedbackEvaluatorProvider = Provider<SpeakingFeedbackEvaluator>(
  (ref) => const SpeakingFeedbackEvaluator(),
);

/// Deterministic exercise generator backed by the curated vocabulary library.
final speakingExerciseGeneratorProvider = Provider<SpeakingExerciseGenerator>(
  (ref) => const SpeakingExerciseGenerator(),
);

/// Active [SpeakingRepository] backed by local `SharedPreferences`.
final speakingRepositoryProvider = Provider<SpeakingRepository>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalSpeakingRepository(preferencesService: prefs);
});

/// Loads and updates persisted speaking practice attempts (newest-first).
class SpeakingAttemptsNotifier extends AsyncNotifier<List<SpeakingAttempt>> {
  @override
  Future<List<SpeakingAttempt>> build() {
    return ref.watch(speakingRepositoryProvider).getAttempts();
  }

  /// Persists [attempt] idempotently by `attemptId` and refreshes state.
  Future<List<SpeakingAttempt>> saveAttempt(SpeakingAttempt attempt) async {
    final updated = await ref
        .read(speakingRepositoryProvider)
        .saveAttempt(attempt);
    state = AsyncData(updated);
    return updated;
  }
}

final speakingAttemptsProvider =
    AsyncNotifierProvider<SpeakingAttemptsNotifier, List<SpeakingAttempt>>(
      SpeakingAttemptsNotifier.new,
    );

/// Live speaking statistics derived strictly from persisted attempts.
final speakingStatsProvider = FutureProvider<SpeakingStats>((ref) async {
  final attempts = await ref.watch(speakingAttemptsProvider.future);
  return ref.watch(speakingRepositoryProvider).computeStats(attempts);
});

/// Active speaking session controller provider.
final speakingSessionProvider =
    NotifierProvider<SpeakingSessionController, SpeakingSessionState>(
      SpeakingSessionController.new,
    );
