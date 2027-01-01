import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lexivora/app/theme/app_theme.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/practice/presentation/flashcard_session_screen.dart';
import 'package:lexivora/features/practice/presentation/quiz_session_screen.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/application/speaking_session_controller.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/presentation/speaking_session_screen.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/features/vocabulary/domain/word_pronunciation.dart';
import 'package:lexivora/features/vocabulary/presentation/widgets/pronunciation_display.dart';
import 'package:lexivora/features/vocabulary/presentation/word_detail_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

class _GatedSpeakCall {
  _GatedSpeakCall(this.text);

  final String text;
  final Completer<void> completer = Completer<void>();
}

class _GatedTtsService extends FakeTtsService {
  final List<_GatedSpeakCall> calls = [];
  final List<String> events = [];
  bool autoComplete = false;
  Object? errorOnNextStop;

  @override
  Future<void> speak(String text) async {
    spokenTexts.add(text);
    events.add('speak:$text');
    final call = _GatedSpeakCall(text);
    calls.add(call);
    if (autoComplete) {
      call.completer.complete();
    }
    await call.completer.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    events.add('stop');
    final err = errorOnNextStop;
    errorOnNextStop = null;
    if (err != null) {
      throw err;
    }
  }
}

const _sampleWord = VocabularyWord(
  id: 'word_abate',
  word: 'abate',
  normalizedWord: 'abate',
  partOfSpeech: 'verb',
  definition: 'To become less intense or widespread.',
  examples: ['The storm began to abate after midnight.'],
  synonyms: ['subside', 'diminish'],
  antonyms: ['intensify'],
  phonetic: 'uh-BAYT',
  pronunciation: WordPronunciation(
    ipa: '/əˈbeɪt/',
    ipaAlternative: '/əˈbeɪt/',
    learnerFriendly: 'uh-BAYT',
    locale: 'en-US',
  ),
);

const _sentenceExercise = SpeakingExercise(
  id: 'sent_abruptly',
  type: SpeakingExerciseType.sentenceSpeaking,
  difficulty: LearningLevel.intermediate,
  title: 'abruptly',
  targetText: 'The meeting ended abruptly before lunch.',
  instruction: 'Read the complete sentence aloud.',
  wordId: 'word_abruptly',
  phonetic: 'uh-BRUHP-tlee',
  ipa: '/əˈbɹʌptɫi/',
  ipaAlternative: '/əˈbɹʌptɫi/',
  pronunciationLocale: 'en-US',
);

const _wordExercise = SpeakingExercise(
  id: 'word_aberration',
  type: SpeakingExerciseType.wordPronunciation,
  difficulty: LearningLevel.advanced,
  title: 'aberration',
  targetText: 'aberration',
  instruction: 'Pronounce the word clearly.',
  wordId: 'word_aberration',
  phonetic: 'ab-uh-RAY-shun',
  ipa: '/ˌæbəˈɹeɪʃən/',
  pronunciationLocale: 'en-US',
  partOfSpeech: 'noun',
  meaning: 'A departure from what is normal or expected.',
);

void main() {
  group('Task 23 — IPA removal from user-facing screens', () {
    testWidgets(
      'WordDetailScreen shows learner-friendly pronunciation and hides IPA and locale',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final tts = FakeTtsService();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(tts),
              clockProvider.overrideWithValue(
                () => DateTime(2027, 1, 2, 10, 0),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const WordDetailScreen(wordId: 'word_001'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('articulate'), findsOneWidget);
        expect(find.text('ar-TIK-yuh-layt'), findsOneWidget);
        expect(find.text('/ɑɹˈtɪkjəˌɫeɪt/'), findsNothing);
        expect(find.text('en-US'), findsNothing);
      },
    );

    testWidgets(
      'FlashcardSessionScreen hides IPA on front and shows learner-friendly respelling on both sides',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final tts = FakeTtsService();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(tts),
              clockProvider.overrideWithValue(
                () => DateTime(2027, 1, 2, 10, 0),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const FlashcardSessionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Check no rendered Text widget contains IPA slash delimiters or locale.
        final frontTexts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .toList();
        expect(frontTexts.any((s) => s.contains('ˈ')), isFalse);
        expect(frontTexts.any((s) => s.contains('ˌ')), isFalse);
        expect(frontTexts.any((s) => s == 'en-US'), isFalse);

        // Flip to back and verify again.
        await tester.tap(find.text('Show answer'));
        await tester.pumpAndSettle();

        final backTexts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .toList();
        expect(backTexts.any((s) => s.contains('ˈ')), isFalse);
        expect(backTexts.any((s) => s.contains('ˌ')), isFalse);
        expect(backTexts.any((s) => s == 'en-US'), isFalse);
      },
    );

    testWidgets(
      'QuizSessionScreen displays learner-friendly pronunciation without IPA or locale',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final tts = FakeTtsService();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(tts),
              clockProvider.overrideWithValue(
                () => DateTime(2027, 1, 2, 10, 0),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const QuizSessionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PronunciationDisplay), findsOneWidget);
        final texts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .toList();
        expect(texts.any((s) => s.contains('ˈ')), isFalse);
        expect(texts.any((s) => s.contains('ˌ')), isFalse);
        expect(texts.any((s) => s == 'en-US'), isFalse);
      },
    );

    testWidgets(
      'PronunciationDisplay.fromPronunciation renders learner-friendly respelling and ignores IPA/locale',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: PronunciationDisplay.fromPronunciation(
                pronunciation: _sampleWord.pronunciation,
                fallbackPhonetic: _sampleWord.phonetic,
                showAlternative: true,
                showMissingFallback: true,
              ),
            ),
          ),
        );

        expect(find.text('uh-BAYT'), findsOneWidget);
        expect(find.text('/əˈbeɪt/'), findsNothing);
        expect(find.text('en-US'), findsNothing);
      },
    );
  });

  group('Task 23 — SpeakingSessionController single-active-playback', () {
    ProviderContainer makeContainer({required _GatedTtsService tts}) {
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(hasCompletedOnboarding: true),
          ),
          speechRecognitionServiceProvider.overrideWithValue(
            FakeSpeechRecognitionService(),
          ),
          ttsServiceProvider.overrideWithValue(tts),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 10, 0)),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('sentence and target-word requests switch cleanly with stop-before-start and stale callback protection', () async {
      final tts = _GatedTtsService();
      final container = makeContainer(tts: tts);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(_sentenceExercise);
      tts.events.clear();
      expect(container.read(speakingSessionProvider).activePlayback, isNull);

      // Scenario 1: start sentence playback.
      final sentenceFuture = controller.toggleReferenceTts(
        source: SpeakingPlaybackSource.sentence,
      );
      await Future<void>.delayed(Duration.zero);
      var state = container.read(speakingSessionProvider);
      expect(state.activePlayback, SpeakingPlaybackSource.sentence);
      expect(state.isSentenceTtsPlaying, isTrue);
      expect(state.isTargetWordTtsPlaying, isFalse);
      expect(tts.calls.length, 1);
      expect(tts.calls.first.text, _sentenceExercise.targetText);

      // Scenario 2: while sentence plays, start target-word playback.
      final wordFuture = controller.toggleReferenceTts(
        source: SpeakingPlaybackSource.targetWord,
        overrideText: _sentenceExercise.title,
      );
      await Future<void>.delayed(Duration.zero);
      state = container.read(speakingSessionProvider);
      expect(state.activePlayback, SpeakingPlaybackSource.targetWord);
      expect(state.isSentenceTtsPlaying, isFalse);
      expect(state.isTargetWordTtsPlaying, isTrue);
      // Stop was invoked before the new speak call.
      expect(tts.events, [
        'speak:${_sentenceExercise.targetText}',
        'stop',
        'speak:${_sentenceExercise.title}',
      ]);

      // Stale sentence completion must NOT clear target-word state.
      tts.calls[0].completer.complete();
      await sentenceFuture;
      state = container.read(speakingSessionProvider);
      expect(state.activePlayback, SpeakingPlaybackSource.targetWord);
      expect(state.isTargetWordTtsPlaying, isTrue);

      // Scenario 3: while target word plays, switch back to sentence.
      final sentenceFuture2 = controller.toggleReferenceTts(
        source: SpeakingPlaybackSource.sentence,
      );
      await Future<void>.delayed(Duration.zero);
      state = container.read(speakingSessionProvider);
      expect(state.activePlayback, SpeakingPlaybackSource.sentence);
      expect(state.isSentenceTtsPlaying, isTrue);
      expect(state.isTargetWordTtsPlaying, isFalse);

      // Stale target-word error must NOT overwrite sentence state.
      tts.calls[1].completer.completeError(
        const SpeechPlaybackFailure('Interrupted.'),
      );
      await wordFuture;
      state = container.read(speakingSessionProvider);
      expect(state.activePlayback, SpeakingPlaybackSource.sentence);
      expect(state.ttsErrorMessage, isNull);

      // Natural completion restores both controls to idle.
      tts.calls[2].completer.complete();
      await sentenceFuture2;
      state = container.read(speakingSessionProvider);
      expect(state.activePlayback, isNull);
      expect(state.isTtsPlaying, isFalse);
    });

    test(
      'stopping active playback and playback errors restore idle state',
      () async {
        final tts = _GatedTtsService();
        final container = makeContainer(tts: tts);
        final controller = container.read(speakingSessionProvider.notifier);

        await controller.startSingleExercise(_sentenceExercise);

        // Start target word, then tap stop on the same control.
        final wordFuture = controller.toggleReferenceTts(
          source: SpeakingPlaybackSource.targetWord,
          overrideText: _sentenceExercise.title,
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          container.read(speakingSessionProvider).isTargetWordTtsPlaying,
          isTrue,
        );

        final stopCountBefore = tts.stopCalls;
        await controller.toggleReferenceTts(
          source: SpeakingPlaybackSource.targetWord,
          overrideText: _sentenceExercise.title,
        );
        expect(tts.stopCalls, stopCountBefore + 1);
        expect(container.read(speakingSessionProvider).activePlayback, isNull);

        tts.calls[0].completer.complete();
        await wordFuture;
        expect(container.read(speakingSessionProvider).activePlayback, isNull);

        // Error during playback clears activePlayback and reports message.
        final errorFuture = controller.toggleReferenceTts(
          source: SpeakingPlaybackSource.sentence,
        );
        await Future<void>.delayed(Duration.zero);
        tts.calls[1].completer.completeError(
          const SpeechPlaybackFailure('Voice unavailable.'),
        );
        await errorFuture;
        final state = container.read(speakingSessionProvider);
        expect(state.activePlayback, isNull);
        expect(state.ttsErrorMessage, 'Voice unavailable.');
      },
    );

    test('handleScreenDisposed stops active playback and clears state without affecting newer playback', () async {
      final tts = _GatedTtsService();
      final container = makeContainer(tts: tts);
      final controller = container.read(speakingSessionProvider.notifier);

      await controller.startSingleExercise(_sentenceExercise);

      final speakFuture = controller.toggleReferenceTts(
        source: SpeakingPlaybackSource.sentence,
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(speakingSessionProvider).isSentenceTtsPlaying,
        isTrue,
      );

      final stopsBefore = tts.stopCalls;
      controller.handleScreenDisposed(tts);
      expect(tts.stopCalls, stopsBefore + 1);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(speakingSessionProvider).activePlayback, isNull);

      tts.calls[0].completer.complete();
      await speakFuture;
      expect(container.read(speakingSessionProvider).activePlayback, isNull);
    });
  });

  group('Task 23 — SpeakingSessionScreen audio controls & IPA hiding', () {
    Future<void> pumpSpeakingRoute(
      WidgetTester tester, {
      required _GatedTtsService tts,
      required SpeakingExercise exercise,
    }) async {
      final prefs = FakePreferencesService(hasCompletedOnboarding: true);
      final speech = FakeSpeechRecognitionService();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(tts),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 10, 0)),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(speakingSessionProvider.notifier)
          .startSingleExercise(exercise);

      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => context.push('/speaking'),
                  child: const Text('Open speaking'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/speaking',
            builder: (_, _) => const SpeakingSessionScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open speaking'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'sentence speaking hides IPA, shows learner-friendly pronunciation, and manages independent Stop states',
      (tester) async {
        final tts = _GatedTtsService();
        await pumpSpeakingRoute(tester, tts: tts, exercise: _sentenceExercise);

        // IPA & locale hidden; learner-friendly visible.
        expect(find.text('uh-BRUHP-tlee'), findsOneWidget);
        expect(find.text('/əˈbɹʌptɫi/'), findsNothing);
        expect(find.text('en-US'), findsNothing);

        // Both controls start idle.
        expect(find.text('Listen (device TTS)'), findsOneWidget);
        expect(find.text('Listen to “abruptly”'), findsOneWidget);
        expect(find.byIcon(Icons.stop_rounded), findsNothing);

        // Scenario 1: tap Sentence Listen.
        tts.events.clear();
        await tester.tap(find.text('Listen (device TTS)'));
        await tester.pump();
        expect(find.text('Stop speech'), findsOneWidget);
        expect(find.text('Listen to “abruptly”'), findsOneWidget);
        expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

        // Scenario 2: tap Target Word Listen while sentence plays.
        await tester.tap(find.text('Listen to “abruptly”'));
        await tester.pump();
        expect(find.text('Listen (device TTS)'), findsOneWidget);
        expect(find.text('Stop “abruptly”'), findsOneWidget);
        expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
        expect(tts.events, [
          'speak:${_sentenceExercise.targetText}',
          'stop',
          'speak:abruptly',
        ]);

        // Scenario 3: tap Sentence Listen while target word plays.
        await tester.tap(find.text('Listen (device TTS)'));
        await tester.pump();
        expect(find.text('Stop speech'), findsOneWidget);
        expect(find.text('Listen to “abruptly”'), findsOneWidget);
        expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

        // Scenario 4: tap active Stop control restores both to idle.
        await tester.tap(find.text('Stop speech'));
        await tester.pump();
        expect(find.text('Listen (device TTS)'), findsOneWidget);
        expect(find.text('Listen to “abruptly”'), findsOneWidget);
        expect(find.byIcon(Icons.stop_rounded), findsNothing);

        // Start playback again, then complete stale earlier calls + navigate back.
        await tester.tap(find.text('Listen to “abruptly”'));
        await tester.pump();
        expect(find.text('Stop “abruptly”'), findsOneWidget);

        final stopCountBeforeBack = tts.stopCalls;
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // Scenario 5: navigating away stopped active playback.
        expect(tts.stopCalls, stopCountBeforeBack + 1);
        expect(find.text('Open speaking'), findsOneWidget);

        for (final call in tts.calls) {
          if (!call.completer.isCompleted) call.completer.complete();
        }
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'word pronunciation exercise hides IPA and keeps learner-friendly respelling visible',
      (tester) async {
        final tts = _GatedTtsService();
        await pumpSpeakingRoute(tester, tts: tts, exercise: _wordExercise);

        expect(find.text('aberration'), findsOneWidget);
        expect(find.text('ab-uh-RAY-shun'), findsOneWidget);
        expect(find.text('/ˌæbəˈɹeɪʃən/'), findsNothing);
        expect(find.text('en-US'), findsNothing);
      },
    );
  });
}
