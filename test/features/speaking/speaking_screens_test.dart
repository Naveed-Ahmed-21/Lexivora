import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/features/practice/domain/learning_level.dart';
import 'package:lexivora/features/speaking/application/speaking_providers.dart';
import 'package:lexivora/features/speaking/domain/speaking_models.dart';
import 'package:lexivora/features/speaking/presentation/speaking_session_screen.dart';
import 'package:lexivora/features/vocabulary/application/vocabulary_providers.dart';
import 'package:lexivora/features/vocabulary/data/local_vocabulary_seed.dart';
import 'package:lexivora/features/vocabulary/domain/vocabulary_word.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../../fakes/fake_services.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    required FakePreferencesService prefs,
    required FakeSpeechRecognitionService speech,
    FakeTtsService? tts,
    Size size = const Size(412, 915),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          speechRecognitionServiceProvider.overrideWithValue(speech),
          ttsServiceProvider.overrideWithValue(tts ?? FakeTtsService()),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 10, 0)),
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const LexivoraApp(),
        ),
      ),
    );
    await tester.pump(AppMotion.splashDelay);
    await tester.pumpAndSettle();
  }

  Future<void> openSpeakingHome(WidgetTester tester) async {
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Open speaking practice'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open speaking practice'));
    await tester.pumpAndSettle();
  }

  group('Task 05 Speaking & Pronunciation UI flows', () {
    testWidgets(
      'completes word pronunciation flow with listening, match feedback, and history',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService();
        final tts = FakeTtsService();

        await pumpApp(tester, prefs: prefs, speech: speech, tts: tts);
        await openSpeakingHome(tester);

        expect(find.text('Speaking Practice'), findsOneWidget);
        expect(find.text('Word pronunciation'), findsOneWidget);
        expect(find.text('Sentence speaking'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Everyday conversation'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Everyday conversation'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('No speaking sessions yet'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('No speaking sessions yet'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Word pronunciation'),
          -150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        // Select Word pronunciation -> open first exercise.
        await tester.tap(find.text('Word pronunciation'));
        await tester.pumpAndSettle();
        expect(find.text('Start 5-item session'), findsOneWidget);

        // Tap first individual word exercise to test single-item completion flow.
        await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
        await tester.pumpAndSettle();

        expect(find.text('Exercise 1 of 1'), findsOneWidget);
        await tester.tap(find.text('Listen (device TTS)'));
        await tester.pumpAndSettle();
        expect(tts.spokenTexts.length, 1);

        final expectedWord = tts.spokenTexts.first;

        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pump();
        expect(find.text('Listening… speak now'), findsOneWidget);

        speech.emitPartial(expectedWord.substring(0, 3));
        await tester.pump();
        expect(find.text('Live transcript'), findsOneWidget);

        speech.emitFinal(expectedWord);
        await tester.pumpAndSettle();

        expect(find.text('Transcription matched'), findsOneWidget);
        expect(find.text('Finish session'), findsOneWidget);

        await tester.ensureVisible(find.text('Finish session'));
        await tester.tap(find.text('Finish session'));
        await tester.pumpAndSettle();

        expect(find.text('Session complete'), findsOneWidget);
        expect(find.text('View speaking history'), findsOneWidget);

        await tester.tap(find.text('View speaking history'));
        await tester.pumpAndSettle();

        expect(find.text('Speaking History'), findsOneWidget);
        expect(find.text(expectedWord), findsOneWidget);
        expect(find.text('Transcription matched'), findsOneWidget);
      },
    );

    testWidgets(
      'shows honest differs feedback for sentence speaking and open-ended conversation',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService();

        await pumpApp(tester, prefs: prefs, speech: speech);
        await openSpeakingHome(tester);

        // Sentence speaking mismatch flow.
        await tester.tap(find.text('Sentence speaking'));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pump();
        speech.emitFinal('completely different spoken words');
        await tester.pumpAndSettle();

        expect(find.text('Transcription differs'), findsOneWidget);
        expect(find.text('Retry speaking'), findsOneWidget);

        // Back to Speaking Home -> Everyday conversation.
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Everyday conversation'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Everyday conversation'));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Show sample response'));
        await tester.tap(find.text('Show sample response'));
        await tester.pumpAndSettle();
        expect(find.text('Hide sample response'), findsOneWidget);

        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pump();
        speech.emitFinal('My name is Alex and I enjoy learning English.');
        await tester.pump(const Duration(milliseconds: 50));
        // Conversation mode keeps listening across segment cuts until Stop.
        expect(
          find.text('My name is Alex and I enjoy learning English.'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Stop listening'));
        await tester.tap(find.text('Stop listening'));
        await tester.pumpAndSettle();

        expect(find.text('Response transcribed'), findsOneWidget);
        expect(find.text('Transcription differs'), findsNothing);
      },
    );

    testWidgets(
      'renders permission denied and unavailable recovery states cleanly',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService(permissionGranted: false);

        await pumpApp(tester, prefs: prefs, speech: speech);
        await openSpeakingHome(tester);

        await tester.tap(find.text('Start practice'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pumpAndSettle();
        expect(find.text('Microphone permission required'), findsOneWidget);

        speech.permissionGranted = true;
        speech.available = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pumpAndSettle();
        expect(find.text('Speech recognition unavailable'), findsOneWidget);
      },
    );

    testWidgets(
      'renders speaking screens cleanly on 360x640 at 1.3x text scale',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService();

        await pumpApp(
          tester,
          prefs: prefs,
          speech: speech,
          size: const Size(360, 640),
          textScale: 1.3,
        );
        await openSpeakingHome(tester);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Everyday conversation'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Everyday conversation'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Start 5-prompt session'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        speech.emitError(
          SpeechRecognitionErrorKind.noSpeech,
          'No speech recognized.',
        );
        await tester.pumpAndSettle();
        expect(find.text('Speech not recognized'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Progress Dashboard displays Speaking practice card cleanly', (
      tester,
    ) async {
      final prefs = FakePreferencesService(hasCompletedOnboarding: true);
      final speech = FakeSpeechRecognitionService();

      await pumpApp(tester, prefs: prefs, speech: speech);
      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Progress and history'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Progress and history'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Speaking practice'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Speaking practice'), findsOneWidget);
      expect(
        find.text('Transcript match rate is not pronunciation accuracy'),
        findsOneWidget,
      );
    });

    testWidgets(
      'handles Practice again disposal during vocabulary loading without errors',
      (tester) async {
        final wordsCompleter = Completer<List<VocabularyWord>>();
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService();

        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            speechRecognitionServiceProvider.overrideWithValue(speech),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            allPublishedWordsProvider.overrideWith(
              (ref) => wordsCompleter.future,
            ),
            clockProvider.overrideWithValue(
              () => DateTime(2026, 12, 28, 10, 0),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SpeakingSessionScreen()),
          ),
        );

        final controller = container.read(speakingSessionProvider.notifier);
        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_done',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );
        await controller.startListening();
        speech.emitFinal('clarify');
        await controller.saveAndContinue();
        await tester.pumpAndSettle();

        expect(find.text('Session complete'), findsOneWidget);
        await tester.tap(find.text('Practice again'));
        await tester.pump();

        // Dispose the screen while vocabulary loading is still pending.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        wordsCompleter.complete(kStarterVocabularyWords);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'surfaces error message when Practice again vocabulary loading fails',
      (tester) async {
        var shouldFail = true;
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService();

        final container = ProviderContainer(
          retry: (_, _) => null,
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            speechRecognitionServiceProvider.overrideWithValue(speech),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            allPublishedWordsProvider.overrideWith((ref) async {
              if (shouldFail) throw const StorageFailure('Load failed');
              return kStarterVocabularyWords;
            }),
            clockProvider.overrideWithValue(
              () => DateTime(2026, 12, 28, 10, 0),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SpeakingSessionScreen()),
          ),
        );

        final controller = container.read(speakingSessionProvider.notifier);
        await controller.startSingleExercise(
          const SpeakingExercise(
            id: 'w_err',
            type: SpeakingExerciseType.wordPronunciation,
            difficulty: LearningLevel.beginner,
            title: 'clarify',
            targetText: 'clarify',
            instruction: 'Say the word.',
            wordId: 'word_005',
          ),
        );
        await controller.startListening();
        speech.emitFinal('clarify');
        await controller.saveAndContinue();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Practice again'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Could not load vocabulary for a new session. Please try again.',
          ),
          findsOneWidget,
        );
        expect(find.text('Practice again'), findsOneWidget);
        shouldFail = false;
      },
    );

    testWidgets(
      'Word Pronunciation shows instruction, processing state, and primary retry on no speech',
      (tester) async {
        final prefs = FakePreferencesService(hasCompletedOnboarding: true);
        final speech = FakeSpeechRecognitionService();

        await pumpApp(tester, prefs: prefs, speech: speech);
        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Open speaking practice'),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open speaking practice'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Word pronunciation'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start 5-item session'));
        await tester.pumpAndSettle();

        // Ready state displays instruction and Speak action.
        expect(
          find.text('Listen to the word, then tap Speak and say it aloud.'),
          findsOneWidget,
        );
        expect(find.text('Exercise 1 of 5'), findsOneWidget);

        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pump();
        expect(find.text('Listening… speak now'), findsOneWidget);

        // Partial transcript stays visible live during processing.
        speech.emitPartial('ach');
        await tester.pump();
        expect(find.text('ach'), findsOneWidget);

        await tester.ensureVisible(find.text('Stop listening'));
        await tester.tap(find.text('Stop listening'));
        await tester.pump();
        expect(find.text('Processing transcript…'), findsOneWidget);
        expect(find.text('ach'), findsOneWidget);

        // No final result after done + grace window -> recovers partial "ach"
        // with honest fallback note while keeping Retry available.
        speech.emitStatus(SpeechRecognitionStatus.done);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('ach'), findsOneWidget);
        expect(
          find.text(
            'Recovered from live transcript because no final recognition '
            'result was returned.',
          ),
          findsOneWidget,
        );
        expect(find.text('Exercise 1 of 5'), findsOneWidget);
        expect(find.text('Retry speaking'), findsOneWidget);

        // Tapping Retry keeps the learner on Exercise 1 of 5 in Ready state.
        await tester.ensureVisible(find.text('Retry speaking'));
        await tester.tap(find.text('Retry speaking'));
        await tester.pumpAndSettle();
        expect(find.text('Exercise 1 of 5'), findsOneWidget);
        expect(find.text('Speak'), findsOneWidget);

        // Genuine empty result (no partial, no final) -> Speech not recognized.
        await tester.ensureVisible(find.text('Speak'));
        await tester.tap(find.text('Speak'));
        await tester.pump();
        speech.emitStatus(SpeechRecognitionStatus.done);
        await tester.pumpAndSettle();
        expect(find.text('Speech not recognized'), findsOneWidget);
        expect(find.text('Exercise 1 of 5'), findsOneWidget);
        expect(find.text('Retry speaking'), findsOneWidget);
      },
    );
  });
}
