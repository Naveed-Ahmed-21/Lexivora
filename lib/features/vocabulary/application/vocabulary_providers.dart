import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../shared/providers/app_providers.dart';
import '../data/local_vocabulary_repository.dart';
import '../domain/daily_session.dart';
import '../domain/vocabulary_repository.dart';
import '../domain/vocabulary_word.dart';

/// Provides the active [VocabularyRepository].
final vocabularyRepositoryProvider = Provider<VocabularyRepository>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  return LocalVocabularyRepository(preferencesService: prefs);
});

/// Loads and mutates the learner's stable 10-word session for today.
class DailySessionNotifier extends AsyncNotifier<DailySession> {
  @override
  Future<DailySession> build() {
    final repository = ref.watch(vocabularyRepositoryProvider);
    final now = ref.watch(clockProvider)();
    return repository.getOrCreateDailySession(now: now);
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

    state = AsyncData(current.copyWith(completedWordIds: updatedIds));
  }

  /// Reloads today's session from the repository.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      final repository = ref.read(vocabularyRepositoryProvider);
      final now = ref.read(clockProvider)();
      return repository.getOrCreateDailySession(now: now);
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
  @override
  TtsPlaybackState build() => const TtsPlaybackState();

  /// Speaks [word] aloud, or stops if the same word is already speaking.
  Future<void> toggleSpeak(VocabularyWord word) async {
    final service = ref.read(ttsServiceProvider);

    if (state.isSpeakingWord(word.id)) {
      await stop();
      return;
    }

    if (state.status == TtsStatus.speaking) {
      await service.stop();
    }

    state = TtsPlaybackState(status: TtsStatus.speaking, activeWordId: word.id);

    try {
      await service.speak(word.word);
      if (state.activeWordId == word.id && state.status == TtsStatus.speaking) {
        state = const TtsPlaybackState();
      }
    } on AppFailure catch (failure) {
      state = TtsPlaybackState(
        status: TtsStatus.error,
        activeWordId: word.id,
        errorMessage: failure.message,
      );
    } catch (_) {
      state = TtsPlaybackState(
        status: TtsStatus.error,
        activeWordId: word.id,
        errorMessage: 'Unable to play pronunciation right now.',
      );
    }
  }

  /// Stops active speech playback and resets state to idle.
  Future<void> stop() async {
    await ref.read(ttsServiceProvider).stop();
    state = const TtsPlaybackState();
  }
}

final ttsPlaybackProvider =
    NotifierProvider<TtsPlaybackNotifier, TtsPlaybackState>(
      TtsPlaybackNotifier.new,
    );
