import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/utils/date_key.dart';
import '../../../shared/providers/app_providers.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../data/local_quiz_attempt_repository.dart';
import '../domain/learning_level.dart';
import '../domain/quiz_attempt_repository.dart';
import '../domain/quiz_generator.dart';
import '../domain/quiz_models.dart';
import '../domain/achievements_and_weekly.dart';
import '../domain/vocabulary_exposure.dart';
import 'achievement_providers.dart';
import 'streak_challenge_providers.dart';
import 'vocabulary_exposure_providers.dart';

/// Pure deterministic MCQ generator instance.
final quizGeneratorProvider = Provider<QuizGenerator>(
  (ref) => const QuizGenerator(),
);

/// Provides the active [QuizAttemptRepository].
final quizAttemptRepositoryProvider = Provider<QuizAttemptRepository>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalQuizAttemptRepository(preferencesService: prefs);
});

/// Loads and updates persisted quiz attempts (newest-first).
class QuizAttemptsNotifier extends AsyncNotifier<List<QuizAttempt>> {
  @override
  Future<List<QuizAttempt>> build() {
    return ref.watch(quizAttemptRepositoryProvider).getAttempts();
  }

  /// Persists [attempt] idempotently by `attemptId` and refreshes state.
  Future<List<QuizAttempt>> saveAttempt(QuizAttempt attempt) async {
    final updated = await ref
        .read(quizAttemptRepositoryProvider)
        .saveAttempt(attempt);
    state = AsyncData(updated);
    return updated;
  }
}

final quizAttemptsProvider =
    AsyncNotifierProvider<QuizAttemptsNotifier, List<QuizAttempt>>(
      QuizAttemptsNotifier.new,
    );

/// Immutable state for an active or completed MCQ quiz session.
class QuizSessionState {
  QuizSessionState({
    this.attemptId = '',
    this.quizId = '',
    List<QuizQuestion> questions = const [],
    this.currentIndex = 0,
    List<QuizAnswer> answers = const [],
    this.isSubmitting = false,
    this.isComplete = false,
    this.savedAttempt,
    this.errorMessage,
  }) : questions = List<QuizQuestion>.unmodifiable(questions),
       answers = List<QuizAnswer>.unmodifiable(answers);

  static const int defaultQuestionCount = 10;

  final String attemptId;
  final String quizId;
  final List<QuizQuestion> questions;
  final int currentIndex;
  final List<QuizAnswer> answers;
  final bool isSubmitting;
  final bool isComplete;
  final QuizAttempt? savedAttempt;
  final String? errorMessage;

  int get totalQuestions => questions.length;
  int get score => answers.where((answer) => answer.isCorrect).length;

  QuizQuestion? get currentQuestion {
    if (isComplete || currentIndex < 0 || currentIndex >= questions.length) {
      return null;
    }
    return questions[currentIndex];
  }

  /// Submitted answer for the active question, if already answered.
  QuizAnswer? get currentAnswer {
    final question = currentQuestion;
    if (question == null) return null;
    for (final answer in answers) {
      if (answer.questionId == question.id) return answer;
    }
    return null;
  }

  bool get hasAnsweredCurrent => currentAnswer != null;
  bool get isLastQuestion =>
      questions.isNotEmpty && currentIndex >= questions.length - 1;

  double get progress {
    if (totalQuestions == 0) return 0.0;
    return (answers.length / totalQuestions).clamp(0.0, 1.0);
  }

  QuizSessionState copyWith({
    String? attemptId,
    String? quizId,
    List<QuizQuestion>? questions,
    int? currentIndex,
    List<QuizAnswer>? answers,
    bool? isSubmitting,
    bool? isComplete,
    QuizAttempt? savedAttempt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return QuizSessionState(
      attemptId: attemptId ?? this.attemptId,
      quizId: quizId ?? this.quizId,
      questions: questions ?? this.questions,
      currentIndex: currentIndex ?? this.currentIndex,
      answers: answers ?? this.answers,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isComplete: isComplete ?? this.isComplete,
      savedAttempt: savedAttempt ?? this.savedAttempt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Coordinates a deterministic MCQ session with strict duplicate-answer and
/// duplicate-submission guards.
class QuizSessionController extends Notifier<QuizSessionState> {
  static final Random _secureRandom = Random.secure();
  int _sessionSeedCounter = 0;

  @override
  QuizSessionState build() => QuizSessionState();

  /// Generates a collision-resistant attempt ID using 128 bits of
  /// cryptographically secure entropy so IDs remain unique across app restarts
  /// and identical clock timestamps.
  static String _generateAttemptId(String quizId, DateTime now) {
    final buffer = StringBuffer('${quizId}_${now.microsecondsSinceEpoch}_');
    for (var i = 0; i < 16; i++) {
      buffer.write(
        _secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'),
      );
    }
    return buffer.toString();
  }

  /// Builds a fresh rotated quiz snapshot from [words].
  void startQuiz({
    required List<VocabularyWord> words,
    required LearningLevel preferredLevel,
    int maxQuestions = QuizSessionState.defaultQuestionCount,
  }) {
    final now = ref.read(clockProvider)();
    final dateKey = DateKey.fromLocalDate(now);

    final quizId = 'mcq_${dateKey}_${preferredLevel.name}';
    final attemptId = _generateAttemptId(quizId, now);
    final seedKey =
        '${quizId}_${++_sessionSeedCounter}_${_secureRandom.nextInt(1 << 20)}';
    final exposureNotifier = ref.read(vocabularyExposureProvider.notifier);
    final exposureRecords = ref.read(vocabularyExposureProvider);
    final dueWordIds = exposureNotifier.readDueOrOverdueWordIds();
    final questions = ref
        .read(quizGeneratorProvider)
        .generateWordToMeaningQuiz(
          words: words,
          seedKey: seedKey,
          preferredLevel: preferredLevel,
          maxQuestions: maxQuestions,
          exposureRecords: exposureRecords,
          now: now,
          dueWordIds: dueWordIds,
        );

    exposureNotifier.recordSessionStarted(
      itemIds: questions.map((q) => q.word.id),
      activityType: ExposureActivityType.mcq,
      now: now,
      sessionId: attemptId,
    );

    state = QuizSessionState(
      attemptId: attemptId,
      quizId: quizId,
      questions: questions,
    );
  }

  /// Submits [optionId] for the active question.
  ///
  /// Returns `false` if the question was already answered, the quiz is
  /// complete, or a submission is already in flight.
  bool submitAnswer(String optionId) {
    final question = state.currentQuestion;
    if (question == null ||
        state.hasAnsweredCurrent ||
        state.isSubmitting ||
        state.isComplete) {
      return false;
    }

    QuizOption? selected;
    for (final option in question.options) {
      if (option.id == optionId) {
        selected = option;
        break;
      }
    }
    if (selected == null) return false;

    final answer = QuizAnswer(
      questionId: question.id,
      wordId: question.word.id,
      word: question.word.word,
      selectedOptionId: selected.id,
      selectedLabel: selected.label,
      correctOptionId: question.correctOptionId,
      correctLabel: question.correctOption.label,
      isCorrect: selected.id == question.correctOptionId,
      explanation: question.explanation,
    );

    state = state.copyWith(
      answers: [...state.answers, answer],
      clearError: true,
    );
    return true;
  }

  /// Advances to the next question, or finishes and persists the attempt once
  /// on the final question.
  Future<bool> advanceOrFinish() async {
    if (!state.hasAnsweredCurrent || state.isSubmitting || state.isComplete) {
      return false;
    }

    if (!state.isLastQuestion) {
      state = state.copyWith(
        currentIndex: state.currentIndex + 1,
        clearError: true,
      );
      return true;
    }

    return _finishAndPersist();
  }

  /// Retries persisting the completed attempt if a previous save failed.
  Future<bool> retryPersist() async {
    if (state.savedAttempt != null ||
        state.isSubmitting ||
        state.answers.length != state.totalQuestions ||
        state.totalQuestions == 0) {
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
          answers: state.answers,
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
      final correctIds = state.answers
          .where((a) => a.isCorrect)
          .map((a) => a.wordId);
      final incorrectIds = state.answers
          .where((a) => !a.isCorrect)
          .map((a) => a.wordId);
      final exposureNotifier = ref.read(vocabularyExposureProvider.notifier);
      exposureNotifier.recordSessionCompleted(
        itemIds: correctIds,
        activityType: ExposureActivityType.mcq,
        now: now,
        sessionId: state.attemptId,
        outcome: ExposureOutcome.correct,
      );
      exposureNotifier.recordSessionCompleted(
        itemIds: incorrectIds,
        activityType: ExposureActivityType.mcq,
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
        errorMessage: 'Could not save quiz results. Please try again.',
      );
      return false;
    }
  }
}

final quizSessionProvider =
    NotifierProvider<QuizSessionController, QuizSessionState>(
      QuizSessionController.new,
    );
