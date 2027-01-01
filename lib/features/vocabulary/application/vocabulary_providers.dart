import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/utils/date_key.dart';
import '../../../shared/providers/app_providers.dart';
import '../../practice/application/achievement_providers.dart';
import '../../practice/application/learning_level_controller.dart';
import '../../practice/application/streak_challenge_providers.dart';
import '../../practice/domain/achievements_and_weekly.dart';
import '../../practice/domain/learning_streak_and_challenge.dart';
import '../../speaking/application/accent_controller.dart';
import '../data/local_vocabulary_repository.dart';
import '../domain/daily_session.dart';
import '../domain/vocabulary_repository.dart';
import '../domain/vocabulary_search.dart';
import '../domain/vocabulary_word.dart';

/// Provides the active [VocabularyRepository].
final vocabularyRepositoryProvider = Provider<VocabularyRepository>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalVocabularyRepository(preferencesService: prefs);
});

/// Loads and mutates the learner's stable 10-word session for today,
/// reacting immediately when the selected learning level changes.
class DailySessionNotifier extends AsyncNotifier<DailySession> {
  @override
  Future<DailySession> build() {
    final repository = ref.watch(vocabularyRepositoryProvider);
    final now = ref.watch(clockProvider)();
    final level = ref.watch(learningLevelProvider).level;
    return repository.getOrCreateDailySession(
      now: now,
      preferredDifficulty: level.wordDifficulty,
    );
  }

  /// Toggles completion state for [wordId] and persists it locally.
  Future<void> toggleWordCompleted(String wordId) async {
    final current = state.asData?.value;
    if (current == null) return;

    final repository = ref.read(vocabularyRepositoryProvider);
    final updatedIds = await repository.toggleWordCompleted(
      dateKey: current.dateKey,
      wordId: wordId,
    );

    final updated = current.copyWith(completedWordIds: updatedIds);
    state = AsyncData(updated);

    // Qualify streak and 30-day challenge strictly when the full daily target
    // (10 words) is completed for that local calendar date.
    if (updated.isComplete) {
      final activityDate =
          DateKey.tryParseLocalDate(current.dateKey) ??
          ref.read(clockProvider)();
      await ref
          .read(learningStreakProvider.notifier)
          .recordQualifyingActivity(activityDate);
      await ref
          .read(thirtyDayChallengeProvider.notifier)
          .recordDailyGoalCompleted(
            activityDate: activityDate,
            completedWordCount: updated.completedCount,
            targetWordCount: ThirtyDayChallengeState.dailyWordTarget,
          );
      await ref
          .read(weeklyChallengeProvider.notifier)
          .recordEvent(
            eventType: WeeklyChallengeEventType.dailyVocabSession,
            eventId: 'daily_vocab_${current.dateKey}',
            activityDate: activityDate,
          );
      await ref
          .read(weeklyChallengeProvider.notifier)
          .recordEvent(
            eventType: WeeklyChallengeEventType.activeDay,
            eventId: 'active_day_${current.dateKey}',
            activityDate: activityDate,
          );
      await ref
          .read(unlockedAchievementsProvider.notifier)
          .evaluateAndPersist();
    }
  }

  /// Reloads today's session from the repository.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      final repository = ref.read(vocabularyRepositoryProvider);
      final now = ref.read(clockProvider)();
      final level = ref.read(learningLevelProvider).level;
      return repository.getOrCreateDailySession(
        now: now,
        preferredDifficulty: level.wordDifficulty,
      );
    });
  }
}

final dailySessionProvider =
    AsyncNotifierProvider<DailySessionNotifier, DailySession>(
      DailySessionNotifier.new,
    );

/// Holds the current vocabulary search query string.
class VocabularySearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void update(String value) => state = value;

  void clear() => state = '';
}

final vocabularySearchQueryProvider =
    NotifierProvider<VocabularySearchQueryNotifier, String>(
      VocabularySearchQueryNotifier.new,
    );

/// Returns all published vocabulary entries without search filtering.
final allPublishedWordsProvider = FutureProvider<List<VocabularyWord>>((ref) {
  return ref.watch(vocabularyRepositoryProvider).getAllPublishedWords();
});

/// Returns published vocabulary filtered by [vocabularySearchQueryProvider].
final vocabularySearchResultsProvider = FutureProvider<List<VocabularyWord>>((
  ref,
) {
  final repository = ref.watch(vocabularyRepositoryProvider);
  final query = ref.watch(vocabularySearchQueryProvider);
  return repository.searchWords(query);
});

/// Returns ranked typo-tolerant spelling suggestions when a query has no
/// direct matches in the curated vocabulary library.
final vocabularySearchSuggestionsProvider =
    FutureProvider<List<VocabularyWord>>((ref) async {
      final query = ref.watch(vocabularySearchQueryProvider);
      final trimmed = query.trim();
      if (trimmed.length < VocabularySearch.minSuggestionQueryLength) {
        return const [];
      }
      final directMatches = await ref.watch(
        vocabularySearchResultsProvider.future,
      );
      if (directMatches.isNotEmpty) return const [];
      final allWords = await ref.watch(allPublishedWordsProvider.future);
      return VocabularySearch.suggestCorrections(allWords, trimmed);
    });

/// Loads a single published word by its ID.
final wordDetailProvider = FutureProvider.family<VocabularyWord?, String>((
  ref,
  wordId,
) {
  final repository = ref.watch(vocabularyRepositoryProvider);
  return repository.getWordById(wordId);
});

/// Playback status for device text-to-speech.
enum TtsStatus { idle, speaking, error }

/// Immutable state for the pronunciation playback controller.
class TtsPlaybackState {
  const TtsPlaybackState({
    this.status = TtsStatus.idle,
    this.activeWordId,
    this.errorMessage,
  });

  final TtsStatus status;
  final String? activeWordId;
  final String? errorMessage;

  bool isSpeakingWord(String wordId) =>
      status == TtsStatus.speaking && activeWordId == wordId;

  String? errorForWord(String wordId) =>
      status == TtsStatus.error && activeWordId == wordId ? errorMessage : null;
}

/// Coordinates device TTS playback and surfaces user-safe error messages.
class TtsPlaybackNotifier extends Notifier<TtsPlaybackState> {
  int _playbackGeneration = 0;

  @override
  TtsPlaybackState build() {
    // Keep the shared accent controller alive and applied whenever playback is
    // used from Today, Word Details, or Flashcards.
    ref.listen(accentSelectionProvider, (_, _) {});
    ref.onDispose(() => _playbackGeneration++);
    return const TtsPlaybackState();
  }

  /// Speaks [word] aloud, or stops if the same word is already speaking.
  Future<void> toggleSpeak(VocabularyWord word) async {
    final service = ref.read(ttsServiceProvider);

    if (state.isSpeakingWord(word.id)) {
      await stop();
      return;
    }

    final gen = ++_playbackGeneration;

    if (state.status == TtsStatus.speaking) {
      await service.stop();
      if (!ref.mounted || gen != _playbackGeneration) return;
    }

    state = TtsPlaybackState(status: TtsStatus.speaking, activeWordId: word.id);

    try {
      await service.speak(word.word);
      if (!ref.mounted || gen != _playbackGeneration) return;
      if (state.activeWordId == word.id && state.status == TtsStatus.speaking) {
        state = const TtsPlaybackState();
      }
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _playbackGeneration) return;
      state = TtsPlaybackState(
        status: TtsStatus.error,
        activeWordId: word.id,
        errorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted || gen != _playbackGeneration) return;
      state = TtsPlaybackState(
        status: TtsStatus.error,
        activeWordId: word.id,
        errorMessage: 'Unable to play pronunciation right now.',
      );
    }
  }

  /// Stops active speech playback and resets state to idle.
  Future<void> stop() async {
    _playbackGeneration++;
    state = const TtsPlaybackState();
    await ref.read(ttsServiceProvider).stop();
  }
}

final ttsPlaybackProvider =
    NotifierProvider<TtsPlaybackNotifier, TtsPlaybackState>(
      TtsPlaybackNotifier.new,
    );
