import 'dart:async';

import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../errors/app_failure.dart';

/// Lifecycle status emitted by [SpeechRecognitionService].
enum SpeechRecognitionStatus { listening, notListening, done }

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
  });

  /// Stops active listening and requests a final transcript.
  Future<void> stopListening();

  /// Cancels active listening without delivering further results.
  Future<void> cancelListening();

  /// Releases underlying listener state and stops any active microphone use.
  Future<void> dispose();
}

/// Production [SpeechRecognitionService] backed by `speech_to_text`.
class DeviceSpeechRecognitionService implements SpeechRecognitionService {
  DeviceSpeechRecognitionService({SpeechToText? speech})
    : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialized = false;
  bool _available = false;

  SpeechResultCallback? _activeOnResult;
  SpeechErrorCallback? _activeOnError;
  SpeechStatusCallback? _activeOnStatus;

  @override
  bool get isAvailable => _available && _speech.isAvailable;

  @override
  bool get isListening => _speech.isListening;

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

    try {
      _available = await _speech.initialize(
        onError: _handlePluginError,
        onStatus: _handlePluginStatus,
      );
      _initialized = _available;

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
  }) async {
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

    // Prevent overlapping microphone sessions.
    if (_speech.isListening) {
      await cancelListening();
    }

    _activeOnResult = onResult;
    _activeOnError = onError;
    _activeOnStatus = onStatus;

    try {
      await _speech.listen(
        onResult: _handlePluginResult,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.confirmation,
          listenFor: listenFor,
          pauseFor: pauseFor,
          localeId: localeId,
        ),
      );
    } on ListenFailedException {
      _clearCallbacks();
      throw const SpeechRecognitionFailure(
        'Could not start listening right now. Please try again.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    } on MissingPluginException {
      _clearCallbacks();
      throw const SpeechRecognitionFailure(
        'Speech recognition is not supported on this platform.',
        kind: SpeechRecognitionErrorKind.unavailable,
      );
    } on PlatformException {
      _clearCallbacks();
      throw const SpeechRecognitionFailure(
        'Microphone listening was interrupted. Please try again.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    } catch (_) {
      _clearCallbacks();
      throw const SpeechRecognitionFailure(
        'Could not start speech recognition. Please try again.',
        kind: SpeechRecognitionErrorKind.unexpected,
      );
    }
  }

  @override
  Future<void> stopListening() async {
    if (!_initialized) return;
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
    _clearCallbacks();
    if (!_initialized) return;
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
  }

  void _clearCallbacks() {
    _activeOnResult = null;
    _activeOnError = null;
    _activeOnStatus = null;
  }

  void _handlePluginResult(SpeechRecognitionResult result) {
    _activeOnResult?.call(
      SpeechRecognitionResultEvent(
        recognizedWords: result.recognizedWords,
        isFinal: result.finalResult,
      ),
    );
  }

  void _handlePluginError(SpeechRecognitionError error) {
    final mapped = mapPluginError(error.errorMsg);
    final callback = _activeOnError;
    if (error.permanent) {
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
        'Listening timed out before speech finished. Please try again.',
        kind: SpeechRecognitionErrorKind.timeout,
      );
    }
    if (code.contains('network')) {
      return const SpeechRecognitionFailure(
        'Speech recognition requires a network connection on this device.',
        kind: SpeechRecognitionErrorKind.network,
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
    if (code.contains('busy') ||
        code.contains('audio') ||
        code.contains('client')) {
      return const SpeechRecognitionFailure(
        'The microphone session was interrupted. Please try again.',
        kind: SpeechRecognitionErrorKind.interrupted,
      );
    }
    return const SpeechRecognitionFailure(
      'Speech recognition encountered an unexpected error. Please try again.',
      kind: SpeechRecognitionErrorKind.unexpected,
    );
  }
}
