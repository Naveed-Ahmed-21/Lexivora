import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../errors/app_failure.dart';

/// Abstraction over device text-to-speech playback.
///
/// Speech generated here is synthesized by the device engine and must never be
/// presented as human-recorded dictionary audio.
abstract interface class TtsService {
  /// Speaks [text] aloud using the device voice for `en-US` / English.
  ///
  /// Throws [SpeechPlaybackFailure] when voices or platform support are missing.
  Future<void> speak(String text);

  /// Stops any active speech playback.
  Future<void> stop();

  /// Releases underlying platform resources.
  Future<void> dispose();
}

/// Production [TtsService] backed by `flutter_tts`.
class FlutterTtsService implements TtsService {
  FlutterTtsService({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _configured = false;

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.45);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
      _configured = true;
    } on MissingPluginException {
      throw const SpeechPlaybackFailure(
        'Speech playback is not supported on this device.',
      );
    } on PlatformException {
      throw const SpeechPlaybackFailure(
        'Could not initialize the device speech engine.',
      );
    }
  }

  @override
  Future<void> speak(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const SpeechPlaybackFailure('There is no text to pronounce.');
    }

    await _ensureConfigured();

    try {
      final result = await _tts.speak(trimmed);
      if (result is int && result == 0) {
        throw const SpeechPlaybackFailure(
          'No compatible English voice is available on this device.',
        );
      }
    } on SpeechPlaybackFailure {
      rethrow;
    } on MissingPluginException {
      throw const SpeechPlaybackFailure(
        'Speech playback is not supported on this device.',
      );
    } on PlatformException {
      throw const SpeechPlaybackFailure(
        'Unable to play pronunciation right now.',
      );
    } catch (_) {
      throw const SpeechPlaybackFailure(
        'Unable to play pronunciation right now.',
      );
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } on MissingPluginException {
      // Ignore on unsupported platforms so UI state can recover cleanly.
    } on PlatformException {
      // Ignore stop failures cleanly.
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
  }
}
