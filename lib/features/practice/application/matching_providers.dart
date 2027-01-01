import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/utils/date_key.dart';
import '../../../shared/providers/app_providers.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../domain/learning_level.dart';
import '../domain/matching_generator.dart';
import '../domain/quiz_models.dart';
import '../domain/achievements_and_weekly.dart';
import '../domain/vocabulary_exposure.dart';
import 'achievement_providers.dart';
import 'quiz_providers.dart';
import 'streak_challenge_providers.dart';
import 'vocabulary_exposure_providers.dart';

final matchingGeneratorProvider = Provider<MatchingGenerator>(
  (ref) => const MatchingGenerator(),
);

/// Immutable state for an active or completed word-to-meaning matching round.
class MatchingSessionState {
  MatchingSessionState({
    this.attemptId = '',
    this.quizId = '',
    MatchingRound? round,
    this.selectedWordId,
    this.selectedMeaningWordId,
    Set<String> matchedWordIds = const {},
    Map<String, QuizAnswer> firstAttemptAnswers = const {},
    this.incorrectAttempts = 0,
    this.lastFeedbackCorrect,
    this.lastFeedbackMessage,
    this.lastMatchedWordId,
    this.isSubmitting = false,
    this.isComplete = false,
    this.savedAttempt,
    this.errorMessage,
  }) : round = round ?? MatchingRound.empty,
       matchedWordIds = Set<String>.unmodifiable(matchedWordIds),
       firstAttemptAnswers = Map<String, QuizAnswer>.unmodifiable(
         firstAttemptAnswers,
       );

  final String attemptId;
  final String quizId;
  final MatchingRound round;
  final String? selectedWordId;
  final String? selectedMeaningWordId;
  final Set<String> matchedWordIds;
  final Map<String, QuizAnswer> firstAttemptAnswers;
  final int incorrectAttempts;
  final bool? lastFeedbackCorrect;
  final String? lastFeedbackMessage;
  final String? lastMatchedWordId;
  final bool isSubmitting;
  final bool isComplete;
  final QuizAttempt? savedAttempt;
  final String? errorMessage;

  int get totalPairs => round.pairCount;
  int get matchedCount => matchedWordIds.length;
  int get score => firstAttemptAnswers.values.where((a) => a.isCorrect).length;
  int get accuracyPercent =>
      totalPairs == 0 ? 0 : ((score / totalPairs) * 100).round();

  double get progress =>
      totalPairs == 0 ? 0.0 : (matchedCount / totalPairs).clamp(0.0, 1.0);

  List<QuizAnswer> get orderedAnswers => round.items
      .map((item) => firstAttemptAnswers[item.wordId])
      .whereType<QuizAnswer>()
      .toList();

  MatchingSessionState copyWith({
    String? attemptId,
    String? quizId,
    MatchingRound? round,
    String? selectedWordId,
    bool clearSelectedWord = false,
    String? selectedMeaningWordId,
    bool clearSelectedMeaning = false,
    Set<String>? matchedWordIds,
    Map<String, QuizAnswer>? firstAttemptAnswers,
    int? incorrectAttempts,
    bool? lastFeedbackCorrect,
    String? lastFeedbackMessage,
    String? lastMatchedWordId,
    bool clearFeedback = false,
    bool? isSubmitting,
    bool? isComplete,
    QuizAttempt? savedAttempt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return MatchingSessionState(
      attemptId: attemptId ?? this.attemptId,
      quizId: quizId ?? this.quizId,
      round: round ?? this.round,
      selectedWordId: clearSelectedWord
          ? null
          : (selectedWordId ?? this.selectedWordId),
      selectedMeaningWordId: clearSelectedMeaning
          ? null
          : (selectedMeaningWordId ?? this.selectedMeaningWordId),
      matchedWordIds: matchedWordIds ?? this.matchedWordIds,
      firstAttemptAnswers: firstAttemptAnswers ?? this.firstAttemptAnswers,
      incorrectAttempts: incorrectAttempts ?? this.incorrectAttempts,
      lastFeedbackCorrect: clearFeedback
          ? null
          : (lastFeedbackCorrect ?? this.lastFeedbackCorrect),
      lastFeedbackMessage: clearFeedback
          ? null
          : (lastFeedbackMessage ?? this.lastFeedbackMessage),
      lastMatchedWordId: clearFeedback
          ? null
          : (lastMatchedWordId ?? this.lastMatchedWordId),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isComplete: isComplete ?? this.isComplete,
      savedAttempt: savedAttempt ?? this.savedAttempt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Coordinates pair selection, feedback, first-try scoring, and idempotent
/// persistence for word-to-meaning matching.
class MatchingSessionController extends Notifier<MatchingSessionState> {
  static final Random _secureRandom = Random.secure();
  int _sessionSeedCounter = 0;

  @override
  MatchingSessionState build() => MatchingSessionState();

  static String _generateAttemptId(String quizId, DateTime now) {
    final buffer = StringBuffer('${quizId}_${now.microsecondsSinceEpoch}_');
    for (var i = 0; i < 16; i++) {
      buffer.write(
        _secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'),
      );
    }
    return buffer.toString();
  }

  void startRound({
    required List<VocabularyWord> words,
    required LearningLevel preferredLevel,
    int pairCount = MatchingGenerator.defaultPairCount,
  }) {
    final now = ref.read(clockProvider)();
    final dateKey = DateKey.fromLocalDate(now);
    final quizId = 'match_${dateKey}_${preferredLevel.name}';
    final attemptId = _generateAttemptId(quizId, now);
    final seedKey =
        '${quizId}_${++_sessionSeedCounter}_${_secureRandom.nextInt(1 << 20)}';
    final exposureNotifier = ref.read(vocabularyExposureProvider.notifier);
    final exposureRecords = ref.read(vocabularyExposureProvider);
    final dueWordIds = exposureNotifier.readDueOrOverdueWordIds();
    final round = ref
        .read(matchingGeneratorProvider)
        .generateRound(
          words: words,
          seedKey: seedKey,
          preferredLevel: preferredLevel,
          pairCount: pairCount,
          exposureRecords: exposureRecords,
          now: now,
          dueWordIds: dueWordIds,
        );

    exposureNotifier.recordSessionStarted(
      itemIds: round.items.map((item) => item.wordId),
      activityType: ExposureActivityType.matching,
      now: now,
      sessionId: attemptId,
    );

    state = MatchingSessionState(
      attemptId: attemptId,
      quizId: quizId,
      round: round,
    );
  }

  Future<void> selectWord(String wordId) async {
    if (state.isComplete ||
        state.isSubmitting ||
        state.matchedWordIds.contains(wordId)) {
      return;
    }

    final toggled = state.selectedWordId == wordId ? null : wordId;
    state = state.copyWith(
      selectedWordId: toggled,
      clearSelectedWord: toggled == null,
      clearFeedback: true,
    );
    await _evaluateIfPairSelected();
  }

  Future<void> selectMeaning(String meaningWordId) async {
    if (state.isComplete ||
        state.isSubmitting ||
        state.matchedWordIds.contains(meaningWordId)) {
      return;
    }

    final toggled = state.selectedMeaningWordId == meaningWordId
        ? null
        : meaningWordId;
    state = state.copyWith(
      selectedMeaningWordId: toggled,
      clearSelectedMeaning: toggled == null,
      clearFeedback: true,
    );
    await _evaluateIfPairSelected();
  }

  Future<void> _evaluateIfPairSelected() async {
    final wordId = state.selectedWordId;
    final meaningWordId = state.selectedMeaningWordId;
    if (wordId == null || meaningWordId == null) return;

    final wordItem = state.round.itemByWordId(wordId);
    final meaningItem = state.round.itemByWordId(meaningWordId);
    if (wordItem == null || meaningItem == null) return;

    final isMatch = wordId == meaningWordId;
    final updatedAnswers = Map<String, QuizAnswer>.from(
      state.firstAttemptAnswers,
    );

    // Record the learner's first attempt for this word so score accurately
    // reflects first-try accuracy and incorrect answers can be reviewed.
    if (!updatedAnswers.containsKey(wordId)) {
      updatedAnswers[wordId] = QuizAnswer(
        questionId: 'm_$wordId',
        wordId: wordItem.wordId,
        word: wordItem.word,
        selectedOptionId: meaningItem.wordId,
        selectedLabel: meaningItem.definition,
        correctOptionId: wordItem.wordId,
        correctLabel: wordItem.definition,
        isCorrect: isMatch,
        explanation:
            '${wordItem.word} (${wordItem.partOfSpeech}): ${wordItem.definition}',
      );
    }

    if (isMatch) {
      final updatedMatched = Set<String>.from(state.matchedWordIds)
        ..add(wordId);
      final done = updatedMatched.length >= state.totalPairs;
      state = state.copyWith(
        clearSelectedWord: true,
        clearSelectedMeaning: true,
        matchedWordIds: updatedMatched,
        firstAttemptAnswers: updatedAnswers,
        lastFeedbackCorrect: true,
        lastFeedbackMessage: 'Matched “${wordItem.word}”.',
        lastMatchedWordId: wordId,
      );
      if (done) {
        await _finishAndPersist();
      }
    } else {
      state = state.copyWith(
        clearSelectedWord: true,
        clearSelectedMeaning: true,
        firstAttemptAnswers: updatedAnswers,
        incorrectAttempts: state.incorrectAttempts + 1,
        lastFeedbackCorrect: false,
        lastFeedbackMessage:
            'Not a match for “${wordItem.word}”. Try another meaning.',
      );
    }
  }

  Future<bool> retryPersist() async {
    if (state.savedAttempt != null ||
        state.isSubmitting ||
        state.matchedCount < state.totalPairs ||
        state.totalPairs == 0) {
      return false;
    }
    return _finishAndPersist();
  }

  Future<bool> _finishAndPersist() async {
    if (state.isSubmitting || state.savedAttempt != null) return false;

    state = state.copyWith(isSubmitting: true, clearError: true);

    final now = ref.read(clockProvider)();
    final attempt = ref
        .read(quizGeneratorProvider)
        .buildAttempt(
          attemptId: state.attemptId,
          quizId: state.quizId,
          answers: state.orderedAnswers,
          completedAt: now,
        );

    try {
      await ref.read(quizAttemptsProvider.notifier).saveAttempt(attempt);
      if (attempt.totalQuestions > 0) {
        ref.read(learningStreakProvider.notifier).notifyQualifyingActivity(now);
        final dayKey = DateKey.fromLocalDate(now);
        ref
            .read(weeklyChallengeProvider.notifier)
            .notifyEvent(
              eventType: WeeklyChallengeEventType.practiceSession,
              eventId: 'practice_${attempt.attemptId}',
              activityDate: now,
            );
        ref
            .read(weeklyChallengeProvider.notifier)
            .notifyEvent(
              eventType: WeeklyChallengeEventType.activeDay,
              eventId: 'active_day_$dayKey',
              activityDate: now,
            );
        ref.read(unlockedAchievementsProvider.notifier).notifyEvaluate();
      }
      final correctIds = state.orderedAnswers
          .where((a) => a.isCorrect)
          .map((a) => a.wordId);
      final incorrectIds = state.orderedAnswers
          .where((a) => !a.isCorrect)
          .map((a) => a.wordId);
      final exposureNotifier = ref.read(vocabularyExposureProvider.notifier);
      exposureNotifier.recordSessionCompleted(
        itemIds: correctIds,
        activityType: ExposureActivityType.matching,
        now: now,
        sessionId: state.attemptId,
        outcome: ExposureOutcome.correct,
      );
      exposureNotifier.recordSessionCompleted(
        itemIds: incorrectIds,
        activityType: ExposureActivityType.matching,
        now: now,
        sessionId: state.attemptId,
        outcome: ExposureOutcome.incorrect,
      );
      state = state.copyWith(
        isSubmitting: false,
        isComplete: true,
        savedAttempt: attempt,
        clearError: true,
      );
      return true;
    } on AppFailure catch (failure) {
      state = state.copyWith(
        isSubmitting: false,
        isComplete: true,
        errorMessage: failure.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        isComplete: true,
        errorMessage: 'Could not save matching results. Please try again.',
      );
      return false;
    }
  }
}

final matchingSessionProvider =
    NotifierProvider<MatchingSessionController, MatchingSessionState>(
      MatchingSessionController.new,
    );
