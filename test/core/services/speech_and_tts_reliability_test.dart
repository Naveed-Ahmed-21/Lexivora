import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:lexivora/core/errors/app_failure.dart';
import 'package:lexivora/core/services/speech_recognition_service.dart';
import 'package:lexivora/core/services/tts_service.dart';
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
    return true;
  }

  @override
  Future<void> cancel() async {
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
  });

  List<String> languages;
  Map<String, Object?> languageResponses;

  final List<String> setLanguageCalls = [];
  final List<String> speakCalls = [];

  @override
  Future<dynamic> get getLanguages async => languages;

  @override
  Future<dynamic> get getVoices async => const <Map<String, String>>[];

  @override
  Future<dynamic> setSpeechRate(double rate) async => 1;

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
    return 1;
  }

  @override
  Future<dynamic> stop() async => 1;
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
  });
}
