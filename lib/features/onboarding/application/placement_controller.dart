import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/services/speech_recognition_service.dart';
import '../../../shared/providers/app_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../practice/domain/learning_level.dart';
import '../../practice/domain/quiz_models.dart';
import '../../vocabulary/domain/daily_session.dart';
import '../../vocabulary/domain/vocabulary_word.dart';
import '../data/local_placement_repository.dart';
import '../domain/placement_assessment.dart';
import 'onboarding_controller.dart';

/// Phases of the onboarding placement assessment flow.
enum PlacementStep { intro, vocabulary, speaking, result, goals }

/// Immutable state for the active onboarding placement assessment session.
class PlacementSessionState {
  PlacementSessionState({
    this.step = PlacementStep.intro,
    List<QuizQuestion> questions = const [],
    this.currentIndex = 0,
    Map<String, String> submittedAnswers = const {},
    this.speakingStatus = SpeakingCheckStatus.notAttempted,
    this.speakingTranscript = '',
    this.speakingMessage,
    this.isListening = false,
    this.isTtsPlaying = false,
    this.recommendation,
    this.selectedLevel,
    this.hasManualLevelOverride = false,
    this.dailyCommitment = DailyCommitment.tenMinutes,
    this.isSubmitting = false,
    this.savedRecord,
    this.errorMessage,
  }) : questions = List<QuizQuestion>.unmodifiable(questions),
       submittedAnswers = Map<String, String>.unmodifiable(submittedAnswers);

  static const String speakingSamplePhrase = 'I learn ten new words every day.';

  final PlacementStep step;
  final List<QuizQuestion> questions;
  final int currentIndex;
  final Map<String, String> submittedAnswers;
  final SpeakingCheckStatus speakingStatus;
  final String speakingTranscript;
  final String? speakingMessage;
  final bool isListening;
  final bool isTtsPlaying;
  final PlacementRecommendation? recommendation;
  final LearningLevel? selectedLevel;
  final bool hasManualLevelOverride;
  final DailyCommitment dailyCommitment;
  final bool isSubmitting;
  final PlacementAssessmentRecord? savedRecord;
  final String? errorMessage;

  int get totalQuestions => questions.length;
  int get answeredCount => submittedAnswers.length;
  QuizQuestion? get currentQuestion =>
      currentIndex >= 0 && currentIndex < questions.length
      ? questions[currentIndex]
      : null;
  String? get currentSelectedOptionId {
    final q = currentQuestion;
    if (q == null) return null;
    return submittedAnswers[q.id];
  }

  bool get isLastQuestion =>
      questions.isNotEmpty && currentIndex >= questions.length - 1;
  double get vocabularyProgress =>
      totalQuestions == 0 ? 0.0 : (answeredCount / totalQuestions).clamp(0, 1);

  PlacementSessionState copyWith({
    PlacementStep? step,
    List<QuizQuestion>? questions,
    int? currentIndex,
    Map<String, String>? submittedAnswers,
    SpeakingCheckStatus? speakingStatus,
    String? speakingTranscript,
    String? speakingMessage,
    bool clearSpeakingMessage = false,
    bool? isListening,
    bool? isTtsPlaying,
    PlacementRecommendation? recommendation,
    LearningLevel? selectedLevel,
    bool? hasManualLevelOverride,
    DailyCommitment? dailyCommitment,
    bool? isSubmitting,
    PlacementAssessmentRecord? savedRecord,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlacementSessionState(
      step: step ?? this.step,
      questions: questions ?? this.questions,
      currentIndex: currentIndex ?? this.currentIndex,
      submittedAnswers: submittedAnswers ?? this.submittedAnswers,
      speakingStatus: speakingStatus ?? this.speakingStatus,
      speakingTranscript: speakingTranscript ?? this.speakingTranscript,
      speakingMessage: clearSpeakingMessage
          ? null
          : (speakingMessage ?? this.speakingMessage),
      isListening: isListening ?? this.isListening,
      isTtsPlaying: isTtsPlaying ?? this.isTtsPlaying,
      recommendation: recommendation ?? this.recommendation,
      selectedLevel: selectedLevel ?? this.selectedLevel,
      hasManualLevelOverride:
          hasManualLevelOverride ?? this.hasManualLevelOverride,
      dailyCommitment: dailyCommitment ?? this.dailyCommitment,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      savedRecord: savedRecord ?? this.savedRecord,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final placementRepositoryProvider =
    Provider<LocalPlacementAssessmentRepository>((ref) {
      final prefs = ref.watch(preferencesServiceProvider);
      return LocalPlacementAssessmentRepository(preferencesService: prefs);
    });

/// Exposes the persisted placement assessment record, if completed.
class SavedPlacementRecordNotifier
    extends Notifier<PlacementAssessmentRecord?> {
  @override
  PlacementAssessmentRecord? build() {
    final repo = ref.watch(placementRepositoryProvider);
    try {
      return repo.readRecordSync();
    } on StorageFailure {
      return null;
    }
  }

  void setSaved(PlacementAssessmentRecord record) {
    state = record;
  }
}

final savedPlacementRecordProvider =
    NotifierProvider<SavedPlacementRecordNotifier, PlacementAssessmentRecord?>(
      SavedPlacementRecordNotifier.new,
    );

/// Manages the interactive onboarding placement check and goal confirmation.
class PlacementSessionController extends Notifier<PlacementSessionState> {
  static final Random _secureRandom = Random.secure();

  String? _submissionId;
  int _listenGeneration = 0;
  int _assessmentCounter = 0;

  @override
  PlacementSessionState build() {
    final speech = ref.watch(speechRecognitionServiceProvider);
    final tts = ref.watch(ttsServiceProvider);
    ref.onDispose(() {
      _listenGeneration++;
      unawaited(speech.cancelListening());
      unawaited(tts.stop());
    });
    return PlacementSessionState();
  }

  /// Clears any completed or stale in-memory placement session back to intro
  /// without touching the persisted record in [savedPlacementRecordProvider].
  void reset() {
    _cancelMedia();
    _submissionId = null;
    state = PlacementSessionState();
  }

  /// Prepares the 9-question vocabulary assessment using existing words.
  ///
  /// Uses a fresh seed on each retake when [seedKey] is omitted so learners
  /// see varied questions across retakes instead of the same fixed set.
  void startAssessment(List<VocabularyWord> words, {String? seedKey}) {
    _cancelMedia();
    final effectiveSeed =
        seedKey ??
        'lexivora_placement_${++_assessmentCounter}_'
            '${ref.read(clockProvider)().microsecondsSinceEpoch}_'
            '${_secureRandom.nextInt(1 << 20)}';
    final questions = const PlacementQuestionGenerator().generate(
      words: words,
      seedKey: effectiveSeed,
    );
    _submissionId = null;
    state = PlacementSessionState(
      step: PlacementStep.vocabulary,
      questions: questions,
      currentIndex: 0,
    );
  }

  void returnToIntro() {
    _cancelMedia();
    state = state.copyWith(step: PlacementStep.intro, clearError: true);
  }

  /// Records the learner's choice for the active question.
  /// Never exposes whether the choice is correct before finalizing.
  void selectOption(String optionId) {
    final question = state.currentQuestion;
    if (question == null) return;
    if (!question.options.any((opt) => opt.id == optionId)) return;

    final updated = Map<String, String>.from(state.submittedAnswers)
      ..[question.id] = optionId;
    state = state.copyWith(submittedAnswers: updated, clearError: true);
  }

  void previousQuestion() {
    if (state.currentIndex <= 0) {
      state = state.copyWith(step: PlacementStep.intro);
      return;
    }
    state = state.copyWith(currentIndex: state.currentIndex - 1);
  }

  void nextQuestionOrSpeaking() {
    if (!state.isLastQuestion) {
      state = state.copyWith(currentIndex: state.currentIndex + 1);
      return;
    }
    final rec = PlacementCalculator.evaluate(
      questions: state.questions,
      submittedOptionByQuestionId: state.submittedAnswers,
    );
    // Keep a manual user override intact, otherwise refresh selectedLevel so
    // going back, changing the last answer, and continuing never keeps a stale
    // recommendation.
    final nextSelected = state.hasManualLevelOverride
        ? (state.selectedLevel ?? rec.recommendedLevel)
        : rec.recommendedLevel;
    state = state.copyWith(
      step: PlacementStep.speaking,
      recommendation: rec,
      selectedLevel: nextSelected,
      clearSpeakingMessage: true,
    );
  }

  void backFromSpeaking() {
    _cancelMedia();
    state = state.copyWith(
      step: PlacementStep.vocabulary,
      currentIndex: state.questions.isEmpty ? 0 : state.questions.length - 1,
    );
  }

  Future<void> playSampleTts() async {
    if (state.isListening) {
      await _stopListeningQuietly();
    }
    final tts = ref.read(ttsServiceProvider);
    state = state.copyWith(isTtsPlaying: true, clearSpeakingMessage: true);
    try {
      await tts.speak(PlacementSessionState.speakingSamplePhrase);
    } on AppFailure catch (failure) {
      if (ref.mounted) {
        state = state.copyWith(speakingMessage: failure.message);
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          speakingMessage: 'Audio playback is unavailable right now.',
        );
      }
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isTtsPlaying: false);
      }
    }
  }

  Future<void> startSpeakingCheck() async {
    if (state.isListening) return;
    final tts = ref.read(ttsServiceProvider);
    final speech = ref.read(speechRecognitionServiceProvider);
    final gen = ++_listenGeneration;

    if (state.isTtsPlaying) {
      await tts.stop();
      if (!ref.mounted || gen != _listenGeneration) return;
      state = state.copyWith(isTtsPlaying: false);
    }

    state = state.copyWith(
      isListening: true,
      speakingTranscript: '',
      clearSpeakingMessage: true,
    );

    try {
      final ready = await speech.initialize();
      if (!ref.mounted || gen != _listenGeneration) return;
      if (!ready) {
        state = state.copyWith(
          isListening: false,
          speakingStatus: SpeakingCheckStatus.unavailable,
          speakingMessage: 'Speech recognition is unavailable on this device. You can skip this step.',
        );
        return;
      }

      await speech.startListening(
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 3),
        onResult: (event) {
          if (!ref.mounted || gen != _listenGeneration) return;
          final text = event.recognizedWords.trim();
          if (text.isNotEmpty) {
            state = state.copyWith(
              speakingTranscript: text,
              speakingStatus: event.isFinal
                  ? SpeakingCheckStatus.completed
                  : state.speakingStatus,
              isListening: !event.isFinal,
            );
          } else if (event.isFinal) {
            state = state.copyWith(isListening: false);
          }
        },
        onError: (event) {
          if (!ref.mounted || gen != _listenGeneration) return;
          final status = switch (event.kind) {
            SpeechRecognitionErrorKind.permissionDenied =>
              SpeakingCheckStatus.permissionDenied,
            SpeechRecognitionErrorKind.unavailable =>
              SpeakingCheckStatus.unavailable,
            _ => state.speakingStatus,
          };
          state = state.copyWith(
            isListening: false,
            speakingStatus: status,
            speakingMessage: event.message,
          );
        },
        onStatus: (status) {
          if (!ref.mounted || gen != _listenGeneration) return;
          if (status == SpeechRecognitionStatus.done) {
            final hasTranscript = state.speakingTranscript.trim().isNotEmpty;
            state = state.copyWith(
              isListening: false,
              speakingStatus: hasTranscript
                  ? SpeakingCheckStatus.completed
                  : state.speakingStatus,
            );
          }
        },
      );
    } on SpeechRecognitionFailure catch (failure) {
      if (!ref.mounted || gen != _listenGeneration) return;
      final status = switch (failure.kind) {
        SpeechRecognitionErrorKind.permissionDenied =>
          SpeakingCheckStatus.permissionDenied,
        SpeechRecognitionErrorKind.unavailable =>
          SpeakingCheckStatus.unavailable,
        _ => SpeakingCheckStatus.notAttempted,
      };
      state = state.copyWith(
        isListening: false,
        speakingStatus: status,
        speakingMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted || gen != _listenGeneration) return;
      state = state.copyWith(
        isListening: false,
        speakingStatus: SpeakingCheckStatus.unavailable,
        speakingMessage: 'Speech recognition is unavailable right now. You can skip this step.',
      );
    }
  }

  Future<void> stopSpeakingCheck() async {
    await _stopListeningQuietly();
    if (!ref.mounted) return;
    final hasTranscript = state.speakingTranscript.trim().isNotEmpty;
    state = state.copyWith(
      isListening: false,
      speakingStatus: hasTranscript
          ? SpeakingCheckStatus.completed
          : state.speakingStatus,
    );
  }

  void skipSpeakingAndShowResult() {
    _cancelMedia();
    final nextStatus =
        state.speakingStatus == SpeakingCheckStatus.permissionDenied ||
            state.speakingStatus == SpeakingCheckStatus.unavailable
        ? state.speakingStatus
        : SpeakingCheckStatus.skipped;
    final rec =
        state.recommendation ??
        PlacementCalculator.evaluate(
          questions: state.questions,
          submittedOptionByQuestionId: state.submittedAnswers,
        );
    state = state.copyWith(
      step: PlacementStep.result,
      speakingStatus: nextStatus,
      recommendation: rec,
      selectedLevel: state.selectedLevel ?? rec.recommendedLevel,
    );
  }

  void continueFromSpeakingToResult() {
    _cancelMedia();
    final rec =
        state.recommendation ??
        PlacementCalculator.evaluate(
          questions: state.questions,
          submittedOptionByQuestionId: state.submittedAnswers,
        );
    final resolvedStatus =
        state.speakingStatus == SpeakingCheckStatus.notAttempted
        ? (state.speakingTranscript.trim().isNotEmpty
              ? SpeakingCheckStatus.completed
              : SpeakingCheckStatus.skipped)
        : state.speakingStatus;
    state = state.copyWith(
      step: PlacementStep.result,
      speakingStatus: resolvedStatus,
      recommendation: rec,
      selectedLevel: state.selectedLevel ?? rec.recommendedLevel,
    );
  }

  void selectLevel(LearningLevel level) {
    state = state.copyWith(selectedLevel: level, hasManualLevelOverride: true);
  }

  void selectCommitment(DailyCommitment commitment) {
    state = state.copyWith(dailyCommitment: commitment);
  }

  void openGoalSetup() {
    state = state.copyWith(step: PlacementStep.goals);
  }

  void backToResult() {
    state = state.copyWith(step: PlacementStep.result);
  }

  /// Persists the confirmed placement result, learning level, and goals
  /// idempotently without modifying streak, challenge, or review history.
  Future<bool> confirmAndPersist() async {
    if (state.isSubmitting) return false;
    if (state.savedRecord != null) return true;

    final rec =
        state.recommendation ??
        PlacementCalculator.evaluate(
          questions: state.questions,
          submittedOptionByQuestionId: state.submittedAnswers,
        );
    final confirmedLevel = state.selectedLevel ?? rec.recommendedLevel;
    final now = ref.read(clockProvider)();
    final prefs = ref.read(preferencesServiceProvider);
    final repo = ref.read(placementRepositoryProvider);

    state = state.copyWith(isSubmitting: true, clearError: true);

    final submissionId = _submissionId ??=
        PlacementCalculator.buildSubmissionId(now);
    final record = PlacementAssessmentRecord(
      submissionId: submissionId,
      completedAt: now,
      vocabularyScore: rec.totalCorrect,
      vocabularyTotal: rec.totalQuestions,
      recommendedLevel: rec.recommendedLevel,
      confirmedLevel: confirmedLevel,
      speakingStatus: state.speakingStatus,
      dailyWordTarget: DailySession.targetWordCount,
      dailyCommitmentMinutes: state.dailyCommitment.minutes,
      preferredAccentLocale: prefs.preferredAccentLocale,
    );

    try {
      final saved = await repo.saveRecord(record);
      await ref
          .read(learningLevelProvider.notifier)
          .selectLevel(confirmedLevel);
      if (!prefs.hasCompletedOnboarding) {
        await ref
            .read(onboardingControllerProvider.notifier)
            .completeOnboarding();
      }
      ref.read(savedPlacementRecordProvider.notifier).setSaved(saved);
      if (ref.mounted) {
        state = state.copyWith(
          isSubmitting: false,
          savedRecord: saved,
          clearError: true,
        );
      }
      return true;
    } on AppFailure catch (failure) {
      if (ref.mounted) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        );
      }
      return false;
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage:
              'Could not save your placement assessment. Please try again.',
        );
      }
      return false;
    }
  }

  Future<void> _stopListeningQuietly() async {
    _listenGeneration++;
    try {
      await ref.read(speechRecognitionServiceProvider).stopListening();
    } catch (_) {
      // Best-effort stop.
    }
  }

  void _cancelMedia() {
    _listenGeneration++;
    unawaited(ref.read(speechRecognitionServiceProvider).cancelListening());
    unawaited(ref.read(ttsServiceProvider).stop());
  }
}

final placementSessionProvider =
    NotifierProvider<PlacementSessionController, PlacementSessionState>(
      PlacementSessionController.new,
    );
