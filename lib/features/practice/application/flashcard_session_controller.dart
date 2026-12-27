import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../shared/providers/app_providers.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../domain/review_record.dart';
import '../domain/spaced_repetition_scheduler.dart';
import 'review_providers.dart';

/// Immutable state for an active or completed flashcard session.
class FlashcardSessionState {
  FlashcardSessionState({
    List<VocabularyWord> cards = const [],
    this.currentIndex = 0,
    this.isRevealed = false,
    this.isSubmitting = false,
    this.isComplete = false,
    this.errorMessage,
    Map<ReviewRating, int> ratingCounts = const {},
    List<DateTime> nextReviewDates = const [],
  }) : cards = List<VocabularyWord>.unmodifiable(cards),
       ratingCounts = Map<ReviewRating, int>.unmodifiable(ratingCounts),
       nextReviewDates = List<DateTime>.unmodifiable(nextReviewDates);

  static const int defaultSessionLimit = 10;

  final List<VocabularyWord> cards;
  final int currentIndex;
  final bool isRevealed;
  final bool isSubmitting;
  final bool isComplete;
  final String? errorMessage;
  final Map<ReviewRating, int> ratingCounts;
  final List<DateTime> nextReviewDates;

  int get totalCount => cards.length;
  int get reviewedCount =>
      ratingCounts.values.fold<int>(0, (sum, value) => sum + value);

  VocabularyWord? get currentCard {
    if (isComplete || currentIndex < 0 || currentIndex >= cards.length) {
      return null;
    }
    return cards[currentIndex];
  }

  double get progress {
    if (totalCount == 0) return 0.0;
    return (reviewedCount / totalCount).clamp(0.0, 1.0);
  }

  int countForRating(ReviewRating rating) => ratingCounts[rating] ?? 0;

  /// Number of cards rated `Again` that are due again on the same local day.
  int dueAgainTodayCount(DateTime now) {
    final today = SpacedRepetitionScheduler.localDay(now);
    return nextReviewDates.where((date) {
      final day = SpacedRepetitionScheduler.localDay(date);
      return !day.isAfter(today);
    }).length;
  }

  /// Earliest scheduled future review date produced during this session.
  DateTime? earliestFutureReviewDate(DateTime now) {
    final today = SpacedRepetitionScheduler.localDay(now);
    DateTime? earliest;
    for (final date in nextReviewDates) {
      final day = SpacedRepetitionScheduler.localDay(date);
      if (day.isAfter(today)) {
        if (earliest == null || day.isBefore(earliest)) {
          earliest = day;
        }
      }
    }
    return earliest;
  }

  FlashcardSessionState copyWith({
    List<VocabularyWord>? cards,
    int? currentIndex,
    bool? isRevealed,
    bool? isSubmitting,
    bool? isComplete,
    String? errorMessage,
    bool clearError = false,
    Map<ReviewRating, int>? ratingCounts,
    List<DateTime>? nextReviewDates,
  }) {
    return FlashcardSessionState(
      cards: cards ?? this.cards,
      currentIndex: currentIndex ?? this.currentIndex,
      isRevealed: isRevealed ?? this.isRevealed,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isComplete: isComplete ?? this.isComplete,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      ratingCounts: ratingCounts ?? this.ratingCounts,
      nextReviewDates: nextReviewDates ?? this.nextReviewDates,
    );
  }
}

/// Manages a snapshot-based flashcard session backed by [reviewRecordsProvider].
///
/// Capturing the queue snapshot on start ensures that rating a card and
/// updating `dueReviewQueueProvider` does not remove cards mid-session.
class FlashcardSessionController extends Notifier<FlashcardSessionState> {
  @override
  FlashcardSessionState build() => FlashcardSessionState();

  /// Initializes a fresh session from [queue], capped at [maxCards].
  void startSession(
    List<VocabularyWord> queue, {
    int maxCards = FlashcardSessionState.defaultSessionLimit,
  }) {
    final limit = max(0, min(maxCards, queue.length));
    final snapshot = queue.take(limit).toList();
    state = FlashcardSessionState(
      cards: snapshot,
      isComplete: snapshot.isEmpty,
    );
  }

  void revealAnswer() {
    if (state.isComplete || state.isRevealed) return;
    state = state.copyWith(isRevealed: true, clearError: true);
  }

  void hideAnswer() {
    if (state.isComplete || !state.isRevealed) return;
    state = state.copyWith(isRevealed: false);
  }

  /// Computes a preview interval label for [rating] on the active card using
  /// the real [SpacedRepetitionScheduler].
  String previewIntervalLabel({
    required ReviewRating rating,
    required ReviewRecord? currentRecord,
  }) {
    final scheduler = ref.read(spacedRepetitionSchedulerProvider);
    final now = ref.read(clockProvider)();
    final next = scheduler.scheduleNext(
      wordId: state.currentCard?.id ?? '',
      current: currentRecord,
      rating: rating,
      now: now,
    );
    return formatIntervalLabel(next.intervalDays);
  }

  static String formatIntervalLabel(int intervalDays) {
    if (intervalDays <= 0) return 'Today';
    if (intervalDays == 1) return '1 day';
    return '$intervalDays days';
  }

  /// Persists [rating] immediately for the active card and advances progress.
  Future<bool> submitRating(ReviewRating rating) async {
    final card = state.currentCard;
    if (card == null || state.isSubmitting || !state.isRevealed) {
      return false;
    }

    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final updatedRecord = await ref
          .read(reviewRecordsProvider.notifier)
          .recordReview(wordId: card.id, rating: rating);

      final updatedCounts = Map<ReviewRating, int>.from(state.ratingCounts);
      updatedCounts[rating] = (updatedCounts[rating] ?? 0) + 1;

      final updatedDates = List<DateTime>.from(state.nextReviewDates);
      if (updatedRecord.nextReviewAt != null) {
        updatedDates.add(updatedRecord.nextReviewAt!);
      }

      final nextIndex = state.currentIndex + 1;
      final done = nextIndex >= state.cards.length;

      state = state.copyWith(
        currentIndex: done ? state.currentIndex : nextIndex,
        isRevealed: false,
        isSubmitting: false,
        isComplete: done,
        clearError: true,
        ratingCounts: updatedCounts,
        nextReviewDates: updatedDates,
      );
      return true;
    } on AppFailure catch (failure) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: failure.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Could not save your rating. Please try again.',
      );
      return false;
    }
  }
}

final flashcardSessionProvider =
    NotifierProvider<FlashcardSessionController, FlashcardSessionState>(
      FlashcardSessionController.new,
    );
