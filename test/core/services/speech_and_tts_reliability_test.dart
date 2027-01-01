import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/core/services/tts_service.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class _StubSpeechToText extends Fake implements SpeechToText {
  _StubSpeechToText({
    this.initResult = true,
    this.permissionResult = true,
    this.permissionError,
  });

  bool initResult;
  bool permissionResult;
  Object? permissionError;
  bool listening = false;

  int initializeCalls = 0;
  int hasPermissionCalls = 0;
  int listenCalls = 0;
  int cancelCalls = 0;
  SpeechListenOptions? lastListenOptions;
  SpeechErrorListener? onErrorCallback;
  SpeechStatusListener? onStatusCallback;
  SpeechResultListener? onResultCallback;

  @override
  bool get isAvailable => initResult;

  @override
  bool get isListening => listening;

  @override
  Future<bool> get hasPermission async {
    hasPermissionCalls++;
    final error = permissionError;
    if (error != null) throw error;
    return permissionResult;
  }

  @override
  Future<bool> initialize({
    SpeechErrorListener? onError,
    SpeechStatusListener? onStatus,
    dynamic debugLogging = false,
    Duration finalTimeout = SpeechToText.defaultFinalTimeout,
    List<SpeechConfigOption>? options,
  }) async {
    initializeCalls++;
    onErrorCallback = onError;
    onStatusCallback = onStatus;
    return initResult;
  }

  @override
  Future<dynamic> listen({
    SpeechResultListener? onResult,
    Duration? listenFor,
    Duration? pauseFor,
    String? localeId,
    SpeechSoundLevelChange? onSoundLevelChange,
    dynamic cancelOnError = false,
    dynamic partialResults = true,
    dynamic onDevice = false,
    ListenMode listenMode = ListenMode.confirmation,
    dynamic sampleRate = 0,
    SpeechListenOptions? listenOptions,
  }) async {
    listenCalls++;
    listening = true;
    onResultCallback = onResult;
    lastListenOptions = listenOptions;
    return true;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    listening = false;
  }

  @override
  Future<void> stop() async {
    listening = false;
  }
}

class _StubFlutterTts extends Fake implements FlutterTts {
  _StubFlutterTts({
    this.languages = const ['en-IN', 'en-GB', 'en-US'],
    this.languageResponses = const {},
    this.languagesError,
    this.voicesError,
    this.initError,
    this.speakError,
    this.speakResult = 1,
  });

  List<String> languages;
  Map<String, Object?> languageResponses;
  Object? languagesError;
  Object? voicesError;
  Object? initError;
  Object? speakError;
  Object? speakResult;

  final List<String> setLanguageCalls = [];
  final List<String> speakCalls = [];
  final List<Map<String, String>> setVoiceCalls = [];
  List<Map<String, String>> rawVoices = const [];
  int stopCalls = 0;
  int getVoicesCalls = 0;
  int setSpeechRateCalls = 0;

  ErrorHandler? _errorHandler;
  VoidCallback? _startHandler;
  VoidCallback? _completionHandler;
  VoidCallback? _cancelHandler;
  Completer<dynamic>? _inFlightSpeak;
  bool useCompleterForNextSpeak = false;
  bool emitNativeErrorOnSpeak = false;

  @override
  void setStartHandler(VoidCallback callback) {
    _startHandler = callback;
  }

  @override
  void setCompletionHandler(VoidCallback callback) {
    _completionHandler = callback;
  }

  @override
  void setCancelHandler(VoidCallback callback) {
    _cancelHandler = callback;
  }

  @override
  void setErrorHandler(ErrorHandler handler) {
    _errorHandler = handler;
  }

  @override
  Future<dynamic> get getLanguages async {
    final error = languagesError;
    if (error != null) throw error;
    return languages;
  }

  @override
  Future<dynamic> get getVoices async {
    getVoicesCalls++;
    final error = voicesError;
    if (error != null) throw error;
    return rawVoices;
  }

  @override
  Future<dynamic> setVoice(Map<String, String> voice) async {
    setVoiceCalls.add(voice);
    return 1;
  }

  @override
  Future<dynamic> setSpeechRate(double rate) async {
    setSpeechRateCalls++;
    final error = initError;
    if (error != null) throw error;
    return 1;
  }

  @override
  Future<dynamic> setPitch(double pitch) async => 1;

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  @override
  Future<dynamic> setLanguage(String language) async {
    setLanguageCalls.add(language);
    if (languageResponses.containsKey(language)) {
      final response = languageResponses[language];
      if (response is Exception) throw response;
      return response;
    }
    return 1;
  }

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    speakCalls.add(text);
    final error = speakError;
    if (error != null) throw error;
    if (emitNativeErrorOnSpeak) {
      _errorHandler?.call('ERROR_SYNTHESIS');
      return 1;
    }
    if (useCompleterForNextSpeak) {
      useCompleterForNextSpeak = false;
      final completer = Completer<dynamic>();
      _inFlightSpeak = completer;
      return completer.future;
    }
    return speakResult;
  }

  @override
  Future<dynamic> stop() async {
    stopCalls++;
    final pending = _inFlightSpeak;
    _inFlightSpeak = null;
    if (pending != null && !pending.isCompleted) {
      // Mirrors Android FlutterTtsPlugin.kt resolving interrupted speak() with 0.
      pending.complete(0);
    }
    return 1;
  }
}

void main() {
  group('DeviceSpeechRecognitionService permission classification', () {
    test('reports permissionDenied when initialize fails and hasPermission is false', () async {
      final stub = _StubSpeechToText(
        initResult: false,
        permissionResult: false,
      );
      final service = DeviceSpeechRecognitionService(speech: stub);

      await expectLater(
        service.initialize(),
        throwsA(
          isA<SpeechRecognitionFailure>().having(
            (e) => e.kind,
            'kind',
            SpeechRecognitionErrorKind.permissionDenied,
          ),
        ),
      );
      expect(stub.hasPermissionCalls, 1);
    });

    test('reports unavailable (not permissionDenied) when permission check throws PlatformException', () async {
      final stub = _StubSpeechToText(
        initResult: false,
        permissionError: PlatformException(code: 'error'),
      );
      final service = DeviceSpeechRecognitionService(speech: stub);

      await expectLater(
        service.initialize(),
        throwsA(
          isA<SpeechRecognitionFailure>().having(
            (e) => e.kind,
            'kind',
            SpeechRecognitionErrorKind.unavailable,
          ),
        ),
      );
    });

    test('reports unavailable (not permissionDenied) when permission check throws MissingPluginException', () async {
      final stub = _StubSpeechToText(
        initResult: false,
        permissionError: MissingPluginException(),
      );
      final service = DeviceSpeechRecognitionService(speech: stub);

      await expectLater(
        service.initialize(),
        throwsA(
          isA<SpeechRecognitionFailure>().having(
            (e) => e.kind,
            'kind',
            SpeechRecognitionErrorKind.unavailable,
          ),
        ),
      );
    });

    test('reports unexpected (not permissionDenied) when permission check throws arbitrary error', () async {
      final stub = _StubSpeechToText(
        initResult: false,
        permissionError: StateError('bridge error'),
      );
      final service = DeviceSpeechRecognitionService(speech: stub);

      await expectLater(
        service.initialize(),
        throwsA(
          isA<SpeechRecognitionFailure>().having(
            (e) => e.kind,
            'kind',
            SpeechRecognitionErrorKind.unexpected,
          ),
        ),
      );
    });

    test('reports unavailable when engine fails to initialize despite granted permission', () async {
      final stub = _StubSpeechToText(initResult: false, permissionResult: true);
      final service = DeviceSpeechRecognitionService(speech: stub);

      await expectLater(
        service.initialize(),
        throwsA(
          isA<SpeechRecognitionFailure>().having(
            (e) => e.kind,
            'kind',
            SpeechRecognitionErrorKind.unavailable,
          ),
        ),
      );
    });

    test('re-checks permission before listening and handles granted, revoked, and plugin error', () async {
      final stub = _StubSpeechToText(initResult: true, permissionResult: true);
      final service = DeviceSpeechRecognitionService(speech: stub);
      await service.initialize();

      // Successful re-check -> starts listening.
      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: (_) {},
      );
      expect(stub.hasPermissionCalls, 1);
      expect(stub.listenCalls, 1);
      expect(stub.lastListenOptions?.partialResults, isTrue);
      expect(stub.lastListenOptions?.cancelOnError, isFalse);

      // Revoked permission -> permissionDenied.
      await service.cancelListening();
      stub.permissionResult = false;
      await expectLater(
        service.startListening(
          onResult: (_) {},
          onError: (_) {},
          onStatus: (_) {},
        ),
        throwsA(
          isA<SpeechRecognitionFailure>().having(
            (e) => e.kind,
            'kind',
            SpeechRecognitionErrorKind.permissionDenied,
          ),
        ),
      );

      // Plugin failure during re-check -> unavailable (never permissionDenied).
      stub.permissionResult = true;
      stub.permissionError = PlatformException(code: 'unavailable');
      await expectLater(
        service.startListening(
          onResult: (_) {},
          onError: (_) {},
          onStatus: (_) {},
        ),
        throwsA(
          isA<SpeechRecognitionFailure>().having(
            (e) => e.kind,
            'kind',
            SpeechRecognitionErrorKind.unavailable,
          ),
        ),
      );
    });
  });

  group('FlutterTtsService setLanguage return verification & fallback', () {
    test('interprets Android/iOS numeric and bool return values strictly', () {
      expect(FlutterTtsService.isLanguageSetAccepted(1), isTrue);
      expect(FlutterTtsService.isLanguageSetAccepted(true), isTrue);
      expect(FlutterTtsService.isLanguageSetAccepted(0), isFalse);
      expect(FlutterTtsService.isLanguageSetAccepted(false), isFalse);
      expect(FlutterTtsService.isLanguageSetAccepted(null), isFalse);
      expect(FlutterTtsService.isLanguageSetAccepted(-1), isFalse);
    });

    test('sets activeLocale when platform accepts requested locale', () async {
      final stub = _StubFlutterTts(languageResponses: {'en-IN': 1});
      final service = FlutterTtsService(
        tts: stub,
        initialPreferredLocale: 'en-IN',
      );

      await service.speak('articulate');
      expect(stub.setLanguageCalls, ['en-IN']);
      expect(service.activeLocale, 'en-IN');
      expect(stub.speakCalls, ['articulate']);
    });

    test('falls back and reports actual accepted locale when preferred is rejected', () async {
      final stub = _StubFlutterTts(
        languages: ['en-IN', 'en-US', 'en-GB'],
        languageResponses: {
          'en-IN': 0, // rejected
          'en-US': PlatformException(code: 'not_installed'), // fails
          'en-GB': 1, // accepted fallback
        },
      );
      final service = FlutterTtsService(
        tts: stub,
        initialPreferredLocale: 'en-IN',
      );

      await service.speak('concise');
      expect(stub.setLanguageCalls, ['en-IN', 'en-US', 'en-GB']);
      expect(service.activeLocale, 'en-GB');
      expect(stub.speakCalls, ['concise']);
    });

    test(
      'sets activeLocale to null when all candidate locales are rejected',
      () async {
        final stub = _StubFlutterTts(
          languages: ['en-IN', 'en-US', 'en-GB'],
          languageResponses: {'en-IN': 0, 'en-US': false, 'en-GB': null},
        );
        final service = FlutterTtsService(
          tts: stub,
          initialPreferredLocale: 'en-IN',
        );

        await service.speak('pragmatic');
        expect(stub.setLanguageCalls, ['en-IN', 'en-US', 'en-GB']);
        expect(service.activeLocale, isNull);
      },
    );

    test('allows fallback playback when voice enumeration fails', () async {
      final stub = _StubFlutterTts(
        languagesError: PlatformException(code: 'enum_failed'),
        voicesError: PlatformException(code: 'voices_failed'),
        languageResponses: {'en-US': 1},
      );
      final service = FlutterTtsService(
        tts: stub,
        initialPreferredLocale: 'en-IN',
      );

      await service.speak('achieve');
      expect(stub.speakCalls, ['achieve']);
      expect(service.activeLocale, 'en-US');
    });

    test(
      'does not report unavailable voice when stop interrupts Android speak',
      () async {
        final stub = _StubFlutterTts()..useCompleterForNextSpeak = true;
        final service = FlutterTtsService(tts: stub);

        final firstSpeak = service.speak('first');
        await Future<void>.delayed(Duration.zero);
        await service.stop();
        await firstSpeak; // Must complete cleanly with no error.

        expect(stub.stopCalls, 1);
        await service.speak('second');
        expect(stub.speakCalls, ['first', 'second']);
      },
    );

    test(
      'handles repeated speak calls without throwing false missing-voice error',
      () async {
        final stub = _StubFlutterTts()..useCompleterForNextSpeak = true;
        final service = FlutterTtsService(tts: stub);

        final firstSpeak = service.speak('first');
        await Future<void>.delayed(Duration.zero);
        final secondSpeak = service.speak('second');
        await Future.wait([firstSpeak, secondSpeak]);

        expect(stub.stopCalls, 1);
        expect(stub.speakCalls, ['first', 'second']);
      },
    );

    test('throws SpeechPlaybackFailure on initialization failure', () async {
      final stub = _StubFlutterTts(
        initError: PlatformException(code: 'init_failed'),
      );
      final service = FlutterTtsService(tts: stub);

      await expectLater(
        service.speak('method'),
        throwsA(isA<SpeechPlaybackFailure>()),
      );
    });

    test(
      'throws SpeechPlaybackFailure when native error handler fires',
      () async {
        final stub = _StubFlutterTts()..emitNativeErrorOnSpeak = true;
        final service = FlutterTtsService(tts: stub);

        await expectLater(
          service.speak('method'),
          throwsA(
            isA<SpeechPlaybackFailure>().having(
              (e) => e.message,
              'message',
              'Unable to play pronunciation right now.',
            ),
          ),
        );
      },
    );

    test('throws SpeechPlaybackFailure on speak PlatformException', () async {
      final stub = _StubFlutterTts(
        speakError: PlatformException(code: 'synth_failed'),
      );
      final service = FlutterTtsService(tts: stub);

      await expectLater(
        service.speak('method'),
        throwsA(
          isA<SpeechPlaybackFailure>().having(
            (e) => e.message,
            'message',
            'Unable to play pronunciation right now.',
          ),
        ),
      );
    });

    test(
      'never reports missing English voice on generic result == 0',
      () async {
        final stub = _StubFlutterTts(speakResult: 0);
        final service = FlutterTtsService(tts: stub);

        await expectLater(
          service.speak('method'),
          throwsA(
            isA<SpeechPlaybackFailure>().having(
              (e) => e.message,
              'message',
              isNot(contains('No compatible English voice')),
            ),
          ),
        );
      },
    );
  });

  group('Task 06N Android SpeechToTextPlugin 7.5.0 lifecycle guards', () {
    test(
      'buffers doneNoResult briefly so queued notifyError surfaces real error',
      () async {
        final stub = _StubSpeechToText();
        final service = DeviceSpeechRecognitionService(
          speech: stub,
          restartCooldown: Duration.zero,
          doneErrorGraceWindow: const Duration(milliseconds: 60),
        );

        final statuses = <SpeechRecognitionStatus>[];
        final errors = <SpeechRecognitionErrorEvent>[];

        await service.startListening(
          onResult: (_) {},
          onError: errors.add,
          onStatus: statuses.add,
        );

        // Mirrors SpeechToTextPlugin.kt:778-781: `done` emitted synchronously
        // BEFORE `notifyError` arrives from Handler.post.
        stub.onStatusCallback?.call(SpeechToText.doneStatus);
        expect(statuses, isEmpty);

        stub.onErrorCallback?.call(SpeechRecognitionError('error_busy', true));
        await Future<void>.delayed(const Duration(milliseconds: 90));

        expect(errors.length, 1);
        expect(errors.first.kind, SpeechRecognitionErrorKind.interrupted);
        expect(errors.first.message, contains('previous attempt'));
        expect(statuses, isEmpty);
      },
    );

    test('delivers done cleanly when no error or final arrives within grace window', () async {
      final stub = _StubSpeechToText();
      final service = DeviceSpeechRecognitionService(
        speech: stub,
        restartCooldown: Duration.zero,
        doneErrorGraceWindow: const Duration(milliseconds: 30),
      );

      final statuses = <SpeechRecognitionStatus>[];
      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: statuses.add,
      );

      stub.onStatusCallback?.call(SpeechToText.doneStatus);
      expect(statuses, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(statuses, [SpeechRecognitionStatus.done]);
    });

    test('forces native cancel teardown on restart even when isListening is false', () async {
      final stub = _StubSpeechToText();
      final service = DeviceSpeechRecognitionService(
        speech: stub,
        restartCooldown: Duration.zero,
        doneErrorGraceWindow: Duration.zero,
      );

      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: (_) {},
      );
      expect(stub.listenCalls, 1);
      expect(stub.cancelCalls, 0);

      // Plugin clears isListening=false prematurely on done/stop while Android
      // RemoteSpeechRecognitionService may still be active.
      stub.listening = false;
      stub.onStatusCallback?.call(SpeechToText.doneStatus);

      // Next retry must still call cancel() before starting a fresh listen().
      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: (_) {},
      );
      expect(stub.cancelCalls, 1);
      expect(stub.listenCalls, 2);
    });

    test(
      'delivers final result immediately and cancels pending done timer',
      () async {
        final stub = _StubSpeechToText();
        final service = DeviceSpeechRecognitionService(
          speech: stub,
          restartCooldown: Duration.zero,
          doneErrorGraceWindow: const Duration(milliseconds: 200),
        );

        final results = <SpeechRecognitionResultEvent>[];
        final statuses = <SpeechRecognitionStatus>[];
        await service.startListening(
          onResult: results.add,
          onError: (_) {},
          onStatus: statuses.add,
        );

        stub.onStatusCallback?.call(SpeechToText.doneStatus);
        stub.onResultCallback?.call(
          SpeechRecognitionResult([
            SpeechRecognitionWords('articulate', null, 0.9),
          ], ResultType.finalResult.value),
        );

        expect(results.length, 1);
        expect(results.first.recognizedWords, 'articulate');
        expect(results.first.isFinal, isTrue);
        // Wait past grace window — stale buffered done must not fire again.
        await Future<void>.delayed(const Duration(milliseconds: 240));
        expect(statuses, isEmpty);
      },
    );

    test('uses ListenMode.dictation for long-form modes and maps Android error codes', () async {
      final stub = _StubSpeechToText();
      final service = DeviceSpeechRecognitionService(
        speech: stub,
        restartCooldown: Duration.zero,
        doneErrorGraceWindow: Duration.zero,
      );

      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: (_) {},
        useDictationMode: true,
      );
      expect(stub.lastListenOptions?.listenMode, ListenMode.dictation);

      await service.startListening(
        onResult: (_) {},
        onError: (_) {},
        onStatus: (_) {},
        useDictationMode: false,
      );
      expect(stub.lastListenOptions?.listenMode, ListenMode.confirmation);

      expect(
        DeviceSpeechRecognitionService.mapPluginError(
          'error_server_disconnected',
        ).kind,
        SpeechRecognitionErrorKind.unavailable,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_server').kind,
        SpeechRecognitionErrorKind.unavailable,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_too_many_requests')
            .kind,
        SpeechRecognitionErrorKind.interrupted,
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_busy').message,
        contains('previous attempt'),
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_audio_error')
            .message,
        contains('microphone'),
      );
      expect(
        DeviceSpeechRecognitionService.mapPluginError('error_client').message,
        contains('interrupted'),
      );
    });
  });

  group('Task 11 FlutterTtsService warm-up, caching, and callback sync', () {
    test('warmUp configures engine once, caches raw voices, and avoids redundant init on first speak', () async {
      final stub = _StubFlutterTts(languages: ['en-IN', 'en-US']);
      stub.rawVoices = const [
        {'name': 'en-in-x-enc-local', 'locale': 'en-IN'},
        {'name': 'en-us-x-sfg-local', 'locale': 'en-US'},
      ];
      final service = FlutterTtsService(
        tts: stub,
        initialPreferredLocale: 'en-IN',
        initialPreferredVoiceName: 'en-in-x-enc-local',
        initialPreferredVoiceLocale: 'en-IN',
      );

      // Concurrent warmUp + speak must share one configuration pass and fetch
      // voices only once (not twice).
      await Future.wait([service.warmUp(), service.warmUp()]);
      expect(stub.setSpeechRateCalls, 1);
      expect(stub.getVoicesCalls, 1);
      expect(stub.setLanguageCalls, ['en-IN']);
      expect(stub.setVoiceCalls.length, 1);
      expect(stub._startHandler, isNotNull);
      expect(stub._completionHandler, isNotNull);
      expect(stub._cancelHandler, isNotNull);

      // First and second speak reuse the warmed configuration immediately.
      await service.speak('hello');
      await service.speak('world');
      expect(stub.setSpeechRateCalls, 1);
      expect(stub.getVoicesCalls, 1);
      expect(stub.speakCalls, ['hello', 'world']);
    });

    test('warmUp swallows initialization failures gracefully', () async {
      final stub = _StubFlutterTts(
        initError: PlatformException(code: 'tts_down'),
      );
      final service = FlutterTtsService(tts: stub);

      await expectLater(service.warmUp(), completes);
    });
  });
}
