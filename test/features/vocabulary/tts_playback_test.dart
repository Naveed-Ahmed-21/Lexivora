import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/vocabulary/application/vocabulary_providers.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  const sampleWord = VocabularyWord(
    id: 'word_001',
    word: 'articulate',
    normalizedWord: 'articulate',
    partOfSpeech: 'verb',
    definition: 'To express an idea clearly.',
  );

  group('TtsPlaybackNotifier', () {
    test('plays and returns to idle after completion', () async {
      final fakeTts = FakeTtsService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          ttsServiceProvider.overrideWithValue(fakeTts),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(ttsPlaybackProvider.notifier)
          .toggleSpeak(sampleWord);

      expect(fakeTts.spokenTexts, ['articulate']);
      expect(container.read(ttsPlaybackProvider).status, TtsStatus.idle);
    });

    test('stops playback when toggled while active', () async {
      final completer = Completer<void>();
      final fakeTts = FakeTtsService(speakFuture: completer.future);
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          ttsServiceProvider.overrideWithValue(fakeTts),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(ttsPlaybackProvider.notifier);
      final playFuture = notifier.toggleSpeak(sampleWord);

      expect(
        container.read(ttsPlaybackProvider).isSpeakingWord(sampleWord.id),
        isTrue,
      );

      await notifier.toggleSpeak(sampleWord);
      expect(fakeTts.stopCalls, 1);
      expect(container.read(ttsPlaybackProvider).status, TtsStatus.idle);

      completer.complete();
      await playFuture;
    });

    test('surfaces SpeechPlaybackFailure cleanly', () async {
      final fakeTts = FakeTtsService(
        failureToThrow: const SpeechPlaybackFailure(
          'No compatible English voice is available on this device.',
        ),
      );
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(),
          ),
          ttsServiceProvider.overrideWithValue(fakeTts),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(ttsPlaybackProvider.notifier)
          .toggleSpeak(sampleWord);

      final state = container.read(ttsPlaybackProvider);
      expect(state.status, TtsStatus.error);
      expect(
        state.errorForWord(sampleWord.id),
        'No compatible English voice is available on this device.',
      );
    });

    test(
      'ignores stale error from superseded word when switching playback',
      () async {
        final firstCompleter = Completer<void>();
        final fakeTts = _SwitchingTtsService(firstCompleter);
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            ttsServiceProvider.overrideWithValue(fakeTts),
          ],
        );
        addTearDown(container.dispose);

        const secondWord = VocabularyWord(
          id: 'word_002',
          word: 'concise',
          normalizedWord: 'concise',
          partOfSpeech: 'adjective',
          definition: 'Brief and clear.',
        );

        final notifier = container.read(ttsPlaybackProvider.notifier);
        final firstFuture = notifier.toggleSpeak(sampleWord);
        await Future<void>.delayed(Duration.zero);

        final secondFuture = notifier.toggleSpeak(secondWord);
        await Future<void>.delayed(Duration.zero);

        firstCompleter.completeError(
          const SpeechPlaybackFailure('Interrupted old utterance'),
        );
        await firstFuture;
        await secondFuture;

        final state = container.read(ttsPlaybackProvider);
        expect(state.status, TtsStatus.idle);
        expect(state.errorMessage, isNull);
      },
    );

    test(
      'ignores stale error from superseded word when switching playback',
      () async {
        final firstCompleter = Completer<void>();
        final fakeTts = _SwitchingTtsService(firstCompleter);
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            ttsServiceProvider.overrideWithValue(fakeTts),
          ],
        );
        addTearDown(container.dispose);

        const secondWord = VocabularyWord(
          id: 'word_002',
          word: 'concise',
          normalizedWord: 'concise',
          partOfSpeech: 'adjective',
          definition: 'Brief and clear.',
        );

        final notifier = container.read(ttsPlaybackProvider.notifier);
        final firstFuture = notifier.toggleSpeak(sampleWord);
        await Future<void>.delayed(Duration.zero);

        final secondFuture = notifier.toggleSpeak(secondWord);
        await Future<void>.delayed(Duration.zero);

        firstCompleter.completeError(
          const SpeechPlaybackFailure('Interrupted old utterance'),
        );
        await firstFuture;
        await secondFuture;

        final state = container.read(ttsPlaybackProvider);
        expect(state.status, TtsStatus.idle);
        expect(state.errorMessage, isNull);
      },
    );
  });
}

class _SwitchingTtsService extends FakeTtsService {
  _SwitchingTtsService(this.firstSpeak);

  final Completer<void> firstSpeak;
  int _speakCount = 0;

  @override
  Future<void> speak(String text) {
    _speakCount++;
    spokenTexts.add(text);
    if (_speakCount == 1) return firstSpeak.future;
    return Future<void>.value();
  }
}
