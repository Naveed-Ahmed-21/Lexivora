import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../errors/app_failure.dart';
import 'android_speech_recognizer_client.dart';

/// Lifecycle status emitted by [SpeechRecognitionService].
enum SpeechRecognitionStatus { listening, notListening, done }

/// Appends a speech-recognition segment onto an already committed transcript
/// without duplicating cumulative prefixes or adding extra whitespace.
String appendTranscriptSegment(String committed, String nextSegment) {
  final base = committed.trim();
  final next = nextSegment.trim();
  if (next.isEmpty) return base;
  if (base.isEmpty) return next;
  final baseLower = base.toLowerCase();
  final nextLower = next.toLowerCase();
  if (baseLower == nextLower || baseLower.endsWith(nextLower)) return base;
  if (nextLower.startsWith(baseLower)) return next;
  return '$base $next';
}

/// Transcription update emitted while or after listening.
class SpeechRecognitionResultEvent {
  const SpeechRecognitionResultEvent({
    required this.recognizedWords,
    required this.isFinal,
  });

  final String recognizedWords;
  final bool isFinal;
}

/// Safe, typed error emitted by [SpeechRecognitionService].
class SpeechRecognitionErrorEvent {
  const SpeechRecognitionErrorEvent({
    required this.kind,
    required this.message,
    this.permanent = false,
  });

  final SpeechRecognitionErrorKind kind;
  final String message;
  final bool permanent;
}

/// Callback signatures used by [SpeechRecognitionService].
typedef SpeechResultCallback = void Function(
  SpeechRecognitionResultEvent event,
);
typedef SpeechErrorCallback = void Function(SpeechRecognitionErrorEvent event);
typedef SpeechStatusCallback = void Function(SpeechRecognitionStatus status);

/// Abstraction over device speech-to-text recognition.
///
/// Speech-to-text produces a transcript only; it does not evaluate phoneme
/// accuracy, accent quality, or pronunciation scores.
abstract interface class SpeechRecognitionService {
  bool get isAvailable;
  bool get isListening;

  /// Checks whether microphone/speech permissions are currently granted.
  Future<bool> hasPermission();

  /// Initializes the platform speech engine and requests permission if needed.
  ///
  /// Throws [SpeechRecognitionFailure] for unsupported platforms or denied
  /// permissions.
  Future<bool> initialize();

  /// Starts a single listening session. Implementations must prevent
  /// overlapping microphone sessions.
  Future<void> startListening({
    required SpeechResultCallback onResult,
    required SpeechErrorCallback onError,
    required SpeechStatusCallback onStatus,
    Duration listenFor = const Duration(seconds: 15),
    Duration pauseFor = const Duration(seconds: 3),
    String? localeId,
    bool useDictationMode = false,
  });

  /// Stops active listening and requests a final transcript.
  Future<void> stopListening();

  /// Cancels active listening without delivering further results.
  Future<void> cancelListening();

  /// Releases underlying listener state and stops any active microphone use.
  Future<void> dispose();
}

/// Production [SpeechRecognitionService] backed by `speech_to_text`.
///
/// Includes two Android 15 (`SpeechToTextPlugin` 7.5.0) reliability guards:
/// 1. Buffers `done` briefly ([doneErrorGraceWindow]) when no final result has
///    arrived because `SpeechToTextPlugin.onError()` queues `notifyError` via
///    `handler.post` *after* firing `notifyStatus("doneNoResult")` synchronously.
/// 2. Tracks native teardown ([restartCooldown]) and forces `cancel()` across
///    restarts/retries so Android's `RemoteSpeechRecognitionService` does not
///    reject consecutive calls with `"startListening called while listening is
///    in progress for this caller"`.
class DeviceSpeechRecognitionService implements SpeechRecognitionService {
  DeviceSpeechRecognitionService({
    SpeechToText? speech,
    AndroidSpeechRecognizerClient? androidClient,
    bool? useAndroidNativeBridge,
    this._restartCooldown = const Duration(milliseconds: 350),
    this._doneErrorGraceWindow = const Duration(milliseconds: 250),
    DateTime Function()? now,
  }) : _speech = speech ?? SpeechToText(),
       _androidClient = androidClient ?? AndroidSpeechRecognizerClient(),
       _useAndroidNative =
           useAndroidNativeBridge ??
           (speech == null &&
               !kIsWeb &&
               defaultTargetPlatform == TargetPlatform.android),
       _now = now ?? DateTime.now;

  final SpeechToText _speech;
  final AndroidSpeechRecognizerClient _androidClient;
  final bool _useAndroidNative;
  final Duration _restartCooldown;
  final Duration _doneErrorGraceWindow;
  final DateTime Function() _now;

  bool _initialized = false;
  bool _available = false;
  bool _nativeListening = false;
  bool _receivedFinalForSession = false;
  bool _pendingNativeTeardown = false;
  int _sessionToken = 0;
  DateTime? _lastSessionEndedAt;
  Timer? _pendingDoneTimer;

  SpeechResultCallback? _activeOnResult;
  SpeechErrorCallback? _activeOnError;
  SpeechStatusCallback? _activeOnStatus;

  void _log(String message) {
    if (kDebugMode) {
      debugPrint('[LexivoraSTT] $message');
    }
  }

  void _cancelPendingDoneTimer() {
    _pendingDoneTimer?.cancel();
    _pendingDoneTimer = null;
  }

  void _markSessionEnded() {
    _pendingNativeTeardown = true;
    _lastSessionEndedAt = _now();
  }

  @override
  bool get isAvailable =>
      _useAndroidNative ? _available : (_available && _speech.isAvailable);

  @override
  bool get isListening =>
      _useAndroidNative ? _nativeListening : _speech.isListening;

  @override
  Future<bool> hasPermission() async {
    try {
      return await _confirmPermissionGranted();
    } on SpeechRecognitionFailure {
      return false;
    }
  }

  /// Queries platform permission status while preserving the distinction
  /// between an actual `false` denial and a plugin/platform failure.
  Future<bool> _confirmPermissionGranted() async {
    try {
      if (_useAndroidNative) {
        return await _androidClient.hasPermission();
      }
      return await _speech.hasPermission;
    } on MissingPluginException {
      throw const SpeechRecognitionFailure(
        'Speech recognition is not supported on this platform.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    } on PlatformException {
      throw const SpeechRecognitionFailure(
        'Could not check microphone permission status on this device. '
        'Please try again.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    } catch (_) {
      throw const SpeechRecognitionFailure(
        'Could not verify microphone permission status right now. '
        'Please try again.',
        kind: SpeechRecognitionErrorKind.unexpected,
      );
    }
  }

  @override
  Future<bool> initialize() async {
    if (_initialized) {
      return _available;
    }

    if (_useAndroidNative) {
      try {
        final permitted = await _androidClient.hasPermission();
        if (!permitted) {
          final granted = await _androidClient.requestPermission();
          if (!granted) {
            _available = false;
            throw const SpeechRecognitionFailure(
              'Microphone or speech recognition permission was denied. '
              'Allow access in your device settings to practice speaking.',
              kind: SpeechRecognitionErrorKind.permissionDenied,
            );
          }
        }
        final available = await _androidClient.isAvailable();
        _available = available;
        _initialized = available;
        _log('android_native initialize -> available=$available');
        if (!available) {
          throw const SpeechRecognitionFailure(
            'Speech recognition is not available on this device.',
            kind: SpeechRecognitionErrorKind.unavailable,
          );
        }
        _androidClient.attachHandlers(
          onStatus: _handleNativeStatus,
          onResult: _handleNativeResult,
          onError: _handleNativeError,
        );
        return true;
      } on SpeechRecognitionFailure {
        rethrow;
      } on MissingPluginException {
        _available = false;
        throw const SpeechRecognitionFailure(
          'Speech recognition is not supported on this platform.',
          kind: SpeechRecognitionErrorKind.unavailable,
        );
      } on PlatformException catch (exc) {
        _available = false;
        if (exc.code == 'permission_denied') {
          throw const SpeechRecognitionFailure(
            'Microphone or speech recognition permission was denied. '
            'Allow access in your device settings to practice speaking.',
            kind: SpeechRecognitionErrorKind.permissionDenied,
          );
        }
        throw const SpeechRecognitionFailure(
          'Could not start speech recognition on this device.',
          kind: SpeechRecognitionErrorKind.unavailable,
        );
      } catch (_) {
        _available = false;
        throw const SpeechRecognitionFailure(
          'Speech recognition could not be initialized right now.',
          kind: SpeechRecognitionErrorKind.unexpected,
        );
      }
    }

    try {
      _available = await _speech.initialize(
        onError: _handlePluginError,
        onStatus: _handlePluginStatus,
        debugLogging: kDebugMode,
      );
      _initialized = _available;
      _log('initialize -> available=$_available');

      if (!_available) {
        final permitted = await _confirmPermissionGranted();
        if (!permitted) {
          throw const SpeechRecognitionFailure(
            'Microphone or speech recognition permission was denied. '
            'Allow access in your device settings to practice speaking.',
            kind: SpeechRecognitionErrorKind.permissionDenied,
          );
        }
        throw const SpeechRecognitionFailure(
          'Speech recognition is not available on this device.',
          kind: SpeechRecognitionErrorKind.unavailable,
        );
      }

      return true;
    } on SpeechRecognitionFailure {
      rethrow;
    } on MissingPluginException {
      _available = false;
      throw const SpeechRecognitionFailure(
        'Speech recognition is not supported on this platform.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    } on PlatformException {
      _available = false;
      throw const SpeechRecognitionFailure(
        'Could not start speech recognition on this device.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    } catch (_) {
      _available = false;
      throw const SpeechRecognitionFailure(
        'Speech recognition could not be initialized right now.',
        kind: SpeechRecognitionErrorKind.unexpected,
      );
    }
  }

  @override
  Future<void> startListening({
    required SpeechResultCallback onResult,
    required SpeechErrorCallback onError,
    required SpeechStatusCallback onStatus,
    Duration listenFor = const Duration(seconds: 15),
    Duration pauseFor = const Duration(seconds: 3),
    String? localeId,
    bool useDictationMode = false,
  }) async {
    final attemptToken = ++_sessionToken;
    _cancelPendingDoneTimer();

    if (!_initialized || !_available) {
      await initialize();
    } else {
      // Re-check permissions in case access was revoked in OS settings after
      // the plugin was initialized. Preserve typed unavailable/unexpected
      // failures when permission status cannot be determined.
      final permitted = await _confirmPermissionGranted();
      if (!permitted) {
        throw const SpeechRecognitionFailure(
          'Microphone or speech recognition permission was denied. '
          'Allow access in your device settings to practice speaking.',
          kind: SpeechRecognitionErrorKind.permissionDenied,
        );
      }
    }
    if (attemptToken != _sessionToken) return;

    if (_useAndroidNative) {
      _pendingNativeTeardown = false;
      _receivedFinalForSession = false;
      _activeOnResult = onResult;
      _activeOnError = onError;
      _activeOnStatus = onStatus;
      _androidClient.attachHandlers(
        onStatus: _handleNativeStatus,
        onResult: _handleNativeResult,
        onError: _handleNativeError,
      );
      try {
        _log(
          'android_native start sid=$attemptToken '
          'listenFor=${listenFor.inSeconds}s pauseFor=${pauseFor.inSeconds}s',
        );
        await _androidClient.startListening(
          sessionId: attemptToken,
          listenFor: listenFor,
          pauseFor: pauseFor,
          localeId: localeId,
          useDictationMode: useDictationMode,
        );
        return;
      } on PlatformException catch (exc) {
        _clearCallbacks();
        _nativeListening = false;
        _markSessionEnded();
        if (exc.code == 'permission_denied') {
          throw const SpeechRecognitionFailure(
            'Microphone or speech recognition permission was denied. '
            'Allow access in your device settings to practice speaking.',
            kind: SpeechRecognitionErrorKind.permissionDenied,
          );
        }
        if (exc.code == 'unavailable') {
          throw const SpeechRecognitionFailure(
            'Speech recognition is not available on this device.',
            kind: SpeechRecognitionErrorKind.unavailable,
          );
        }
        throw const SpeechRecognitionFailure(
          'Microphone listening was interrupted. Tap Retry to start a fresh attempt.',
          kind: SpeechRecognitionErrorKind.interrupted,
        );
      } catch (_) {
        _clearCallbacks();
        _nativeListening = false;
        _markSessionEnded();
        throw const SpeechRecognitionFailure(
          'Could not start speech recognition. Please try again.',
          kind: SpeechRecognitionErrorKind.unexpected,
        );
      }
    }

    // Prevent overlapping microphone sessions, even when SpeechToTextPlugin
    // already cleared its Kotlin `listening` flag before Android finished
    // tearing down RemoteSpeechRecognitionService.
    if (_speech.isListening || _pendingNativeTeardown) {
      _log(
        'startListening teardown guard: isListening=${_speech.isListening} '
        'pendingTeardown=$_pendingNativeTeardown',
      );
      try {
        await _speech.cancel();
      } on MissingPluginException {
        // Ignore on unsupported platforms.
      } on PlatformException {
        // Ignore cancel failures cleanly.
      } catch (_) {
        // Ignore cancel failures cleanly.
      }
      _lastSessionEndedAt ??= _now();
    }
    if (attemptToken != _sessionToken) return;

    // Brief cooldown gives Android's RemoteSpeechRecognitionService time to
    // release the prior caller session after stop/cancel/error.
    final lastEnded = _lastSessionEndedAt;
    if (lastEnded != null && _restartCooldown > Duration.zero) {
      final elapsed = _now().difference(lastEnded);
      final remaining = _restartCooldown - elapsed;
      if (remaining > Duration.zero) {
        _log('startListening cooldown wait: ${remaining.inMilliseconds}ms');
        await Future<void>.delayed(remaining);
      }
    }
    if (attemptToken != _sessionToken) return;

    _pendingNativeTeardown = false;
    _receivedFinalForSession = false;
    _activeOnResult = onResult;
    _activeOnError = onError;
    _activeOnStatus = onStatus;

    try {
      _log(
        'listen(listenFor=${listenFor.inSeconds}s, '
        'pauseFor=${pauseFor.inSeconds}s, dictation=$useDictationMode)',
      );
      await _speech.listen(
        onResult: _handlePluginResult,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          // Keep the session open so delayed Android results are not aborted
          // when SpeechRecognizer marks transient/end-of-speech errors permanent.
          // Real errors are handled and cancelled explicitly by the controller.
          cancelOnError: false,
          listenMode: useDictationMode
              ? ListenMode.dictation
              : ListenMode.confirmation,
          listenFor: listenFor,
          pauseFor: pauseFor,
          localeId: localeId,
        ),
      );
    } on ListenFailedException {
      _clearCallbacks();
      _markSessionEnded();
      throw const SpeechRecognitionFailure(
        'Could not start listening right now. Please try again.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    } on MissingPluginException {
      _clearCallbacks();
      _markSessionEnded();
      throw const SpeechRecognitionFailure(
        'Speech recognition is not supported on this platform.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    } on PlatformException {
      _clearCallbacks();
      _markSessionEnded();
      throw const SpeechRecognitionFailure(
        'Microphone listening was interrupted. Please try again.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    } catch (_) {
      _clearCallbacks();
      _markSessionEnded();
      throw const SpeechRecognitionFailure(
        'Could not start speech recognition. Please try again.',
        kind: SpeechRecognitionErrorKind.unexpected,
      );
    }
  }

  @override
  Future<void> stopListening() async {
    if (!_initialized) return;
    _log('stopListening sid=$_sessionToken native=$_useAndroidNative');
    _markSessionEnded();
    if (_useAndroidNative) {
      try {
        await _androidClient.stopListening(sessionId: _sessionToken);
      } catch (_) {
        // Ignore stop failures cleanly.
      }
      return;
    }
    try {
      await _speech.stop();
    } on MissingPluginException {
      // Ignore on unsupported platforms so UI state can recover cleanly.
    } on PlatformException {
      // Ignore stop failures cleanly.
    } catch (_) {
      // Ignore stop failures cleanly.
    }
  }

  @override
  Future<void> cancelListening() async {
    final prevSession = _sessionToken;
    _sessionToken++;
    _clearCallbacks();
    _nativeListening = false;
    if (!_initialized) return;
    _log('cancelListening prevSid=$prevSession native=$_useAndroidNative');
    _markSessionEnded();
    if (_useAndroidNative) {
      try {
        await _androidClient.cancelListening(sessionId: prevSession);
      } catch (_) {
        // Ignore cancel failures cleanly.
      }
      return;
    }
    try {
      await _speech.cancel();
    } on MissingPluginException {
      // Ignore on unsupported platforms so UI state can recover cleanly.
    } on PlatformException {
      // Ignore cancel failures cleanly.
    } catch (_) {
      // Ignore cancel failures cleanly.
    }
  }

  @override
  Future<void> dispose() async {
    await cancelListening();
    if (_useAndroidNative) {
      _androidClient.detachHandlers();
    }
  }

  void _handleNativeStatus(int sessionId, String status) {
    if (sessionId != _sessionToken) {
      _log(
        'android_native stale_status ignored sid=$sessionId active=$_sessionToken',
      );
      return;
    }
    final mapped = switch (status) {
      'listening' => SpeechRecognitionStatus.listening,
      'done' => SpeechRecognitionStatus.done,
      _ => SpeechRecognitionStatus.notListening,
    };
    _nativeListening = mapped == SpeechRecognitionStatus.listening;
    if (mapped == SpeechRecognitionStatus.done) {
      _markSessionEnded();
    }
    _log('android_native status sid=$sessionId status=${mapped.name}');
    _activeOnStatus?.call(mapped);
  }

  void _handleNativeResult(int sessionId, String words, bool isFinal) {
    if (sessionId != _sessionToken) {
      _log(
        'android_native stale_result ignored sid=$sessionId active=$_sessionToken',
      );
      return;
    }
    _log(
      'android_native result sid=$sessionId isFinal=$isFinal len=${words.trim().length}',
    );
    final callback = _activeOnResult;
    if (isFinal) {
      _receivedFinalForSession = true;
      _nativeListening = false;
      _markSessionEnded();
      _activeOnResult = null;
    }
    callback?.call(
      SpeechRecognitionResultEvent(recognizedWords: words, isFinal: isFinal),
    );
  }

  void _handleNativeError(int sessionId, String errorMsg, bool permanent) {
    if (sessionId != _sessionToken) {
      _log(
        'android_native stale_error ignored sid=$sessionId active=$_sessionToken',
      );
      return;
    }
    final mapped = mapPluginError(errorMsg);
    _log(
      'android_native error sid=$sessionId raw=$errorMsg '
      'mapped=${mapped.kind.name} permanent=$permanent',
    );
    _nativeListening = false;
    final callback = _activeOnError;
    if (permanent) {
      _markSessionEnded();
      _clearCallbacks();
    }
    callback?.call(
      SpeechRecognitionErrorEvent(
        kind: mapped.kind,
        message: mapped.message,
        permanent: permanent,
      ),
    );
  }

  void _clearCallbacks() {
    _cancelPendingDoneTimer();
    _activeOnResult = null;
    _activeOnError = null;
    _activeOnStatus = null;
  }

  void _handlePluginResult(SpeechRecognitionResult result) {
    final callback = _activeOnResult;
    final wordsLen = result.recognizedWords.trim().length;
    _log('result isFinal=${result.finalResult} len=$wordsLen');
    if (result.finalResult) {
      _receivedFinalForSession = true;
      _markSessionEnded();
      // Clear callbacks before delivering final result so duplicate native
      // onResults/onPartialResults cannot leak into the next exercise.
      _clearCallbacks();
    }
    callback?.call(
      SpeechRecognitionResultEvent(
        recognizedWords: result.recognizedWords,
        isFinal: result.finalResult,
      ),
    );
  }

  void _handlePluginError(SpeechRecognitionError error) {
    final mapped = mapPluginError(error.errorMsg);
    _log(
      'error raw=${error.errorMsg} mapped=${mapped.kind.name} '
      'permanent=${error.permanent}',
    );
    _cancelPendingDoneTimer();
    final callback = _activeOnError;
    if (error.permanent) {
      _markSessionEnded();
      _clearCallbacks();
    }
    callback?.call(
      SpeechRecognitionErrorEvent(
        kind: mapped.kind,
        message: mapped.message,
        permanent: error.permanent,
      ),
    );
  }

  void _handlePluginStatus(String status) {
    final mapped = switch (status) {
      SpeechToText.listeningStatus => SpeechRecognitionStatus.listening,
      SpeechToText.doneStatus => SpeechRecognitionStatus.done,
      _ => SpeechRecognitionStatus.notListening,
    };
    _log('status raw=$status mapped=${mapped.name}');

    if (mapped == SpeechRecognitionStatus.done) {
      _markSessionEnded();
      // SpeechToTextPlugin.onError() posts `notifyError` asynchronously via
      // Handler while invoking `notifyStatus("doneNoResult")` synchronously.
      // Delay `done` briefly when no final result arrived so a queued real
      // error (busy/client/audio/network/server/language/timeout) is surfaced
      // accurately instead of being silently turned into "Speech not recognized".
      if (!_receivedFinalForSession &&
          _doneErrorGraceWindow > Duration.zero &&
          _activeOnStatus != null) {
        final callback = _activeOnStatus;
        final token = _sessionToken;
        _cancelPendingDoneTimer();
        _pendingDoneTimer = Timer(_doneErrorGraceWindow, () {
          _pendingDoneTimer = null;
          if (token != _sessionToken) return;
          callback?.call(SpeechRecognitionStatus.done);
        });
        return;
      }
    }

    _activeOnStatus?.call(mapped);
  }

  /// Maps platform-specific `speech_to_text` error codes to safe user copy.
  static SpeechRecognitionFailure mapPluginError(String rawCode) {
    final code = rawCode.trim().toLowerCase();
    if (code.contains('permission')) {
      return const SpeechRecognitionFailure(
        'Microphone or speech recognition permission was denied. '
        'Allow access in your device settings to practice speaking.',
        kind: SpeechRecognitionErrorKind.permissionDenied,
      );
    }
    if (code.contains('no_match') || code.contains('nomatch')) {
      return const SpeechRecognitionFailure(
        'No speech was recognized. Try speaking a bit closer to the microphone.',
        kind: SpeechRecognitionErrorKind.noSpeech,
      );
    }
    if (code.contains('timeout')) {
      return const SpeechRecognitionFailure(
        'Listening timed out before speech finished. Please tap Retry to try again.',
        kind: SpeechRecognitionErrorKind.timeout,
      );
    }
    if (code.contains('network')) {
      return const SpeechRecognitionFailure(
        'Speech recognition requires a stable network connection on this device.',
        kind: SpeechRecognitionErrorKind.network,
      );
    }
    if (code.contains('server_disconnected') || code.contains('server')) {
      return const SpeechRecognitionFailure(
        'The speech recognition service disconnected unexpectedly. Please try again.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    }
    if (code.contains('language') ||
        code.contains('not_available') ||
        code.contains('unavailable')) {
      return const SpeechRecognitionFailure(
        'Speech recognition is unavailable for English on this device.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    }
    if (code.contains('busy')) {
      return const SpeechRecognitionFailure(
        'The speech recognizer is still finishing the previous attempt. '
        'Wait a moment and tap Retry.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    }
    if (code.contains('too_many_requests')) {
      return const SpeechRecognitionFailure(
        'Too many recognition requests were sent quickly. Wait a moment and retry.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    }
    if (code.contains('audio')) {
      return const SpeechRecognitionFailure(
        'Microphone audio could not be captured. Close other apps using the '
        'microphone and try again.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    }
    if (code.contains('client')) {
      return const SpeechRecognitionFailure(
        'The speech recognition session was interrupted on this device. '
        'Tap Retry to start a fresh attempt.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    }
    return const SpeechRecognitionFailure(
      'Speech recognition encountered an unexpected error. Please try again.',
      kind: SpeechRecognitionErrorKind.unexpected,
    );
  }
}
