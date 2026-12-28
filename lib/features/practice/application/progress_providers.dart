import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_providers.dart';
import '../../speaking/application/speaking_providers.dart';
import '../../vocabulary/application/vocabulary_providers.dart';
import '../domain/progress_aggregator.dart';
import '../domain/quiz_models.dart';
import 'quiz_providers.dart';
import 'review_providers.dart';

final progressAggregatorProvider = Provider<ProgressAggregator>(
  (ref) => const ProgressAggregator(),
);

/// Computes a live, fully real [ProgressSnapshot] across daily vocabulary,
/// flashcard reviews, speaking practice, and persisted practice attempts.
final progressSnapshotProvider = FutureProvider<ProgressSnapshot>((ref) async {
  final allWords = await ref.watch(allPublishedWordsProvider.future);
  final reviewRecords = await ref.watch(reviewRecordsProvider.future);
  final attempts = await ref.watch(quizAttemptsProvider.future);
  final speakingAttempts = await ref.watch(speakingAttemptsProvider.future);
  final dailySession = await ref.watch(dailySessionProvider.future);
  final scheduler = ref.watch(spacedRepetitionSchedulerProvider);
  final aggregator = ref.watch(progressAggregatorProvider);
  final now = ref.watch(clockProvider)();

  return aggregator.build(
    allWords: allWords,
    reviewRecords: reviewRecords,
    attempts: attempts,
    speakingAttempts: speakingAttempts,
    todayLearnedCount: dailySession.completedCount,
    now: now,
    scheduler: scheduler,
  );
});

/// Looks up a persisted [QuizAttempt] by its unique [attemptId].
final attemptByIdProvider = FutureProvider.family<QuizAttempt?, String>((
  ref,
  attemptId,
) async {
  final attempts = await ref.watch(quizAttemptsProvider.future);
  for (final attempt in attempts) {
    if (attempt.attemptId == attemptId) return attempt;
  }
  return null;
});
