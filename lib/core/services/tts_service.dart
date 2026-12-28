import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../errors/app_failure.dart';
import 'english_accent.dart';

/// Abstraction over device text-to-speech playback.
///
/// Speech generated here is synthesized by the device engine and must never be
/// presented as human-recorded dictionary audio.
abstract interface class TtsService {
  /// Returns the subset of target English accents (`en-IN`, `en-GB`, `en-US`)
  /// actually reported as available by the current device speech engine.
  ///
  /// Returns an empty list if runtime voice detection is unavailable.
  Future<List<EnglishAccent>> getAvailableEnglishAccents();

  /// Sets the learner's preferred English accent locale (`en-IN`, `en-GB`,
  /// `en-US`, or `null` for automatic fallback). Takes effect on subsequent
  /// [speak] calls without restarting the app.
  Future<void> setPreferredLocale(String? localeTag);

  /// The last resolved locale applied to playback, or `null` if using the
  /// device default voice.
  String? get activeLocale;

  /// Speaks [text] aloud using the effective English device voice.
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
  FlutterTtsService({FlutterTts? tts, String? initialPreferredLocale})
    : _tts = tts ?? FlutterTts(),
      _preferredLocale = initialPreferredLocale;

  final FlutterTts _tts;
  String? _preferredLocale;
  String? _activeLocale;
  List<EnglishAccent>? _cachedAvailableAccents;
  bool _configured = false;
  bool _localeDirty = true;

  @override
  String? get activeLocale => _activeLocale;

  @override
  Future<List<EnglishAccent>> getAvailableEnglishAccents() async {
    final detectedTags = <String>{};

    try {
      final rawLanguages = await _tts.getLanguages;
      if (rawLanguages is Iterable) {
        for (final item in rawLanguages) {
          if (item is String && item.trim().isNotEmpty) {
            detectedTags.add(item);
          }
        }
      }
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      // Fall through to try getVoices.
    } catch (_) {
      // Fall through to try getVoices.
    }

    try {
      final rawVoices = await _tts.getVoices;
      if (rawVoices is Iterable) {
        for (final voice in rawVoices) {
          if (voice is Map) {
            final locale = voice['locale'];
            if (locale is String && locale.trim().isNotEmpty) {
              detectedTags.add(locale);
            }
          }
        }
      }
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      // Keep whatever tags getLanguages already reported.
    } catch (_) {
      // Keep whatever tags getLanguages already reported.
    }

    final available = EnglishAccent.detectAvailable(detectedTags);
    _cachedAvailableAccents = available;
    return available;
  }

  @override
  Future<void> setPreferredLocale(String? localeTag) async {
    final normalizedNew = localeTag == null
        ? null
        : EnglishAccent.tryFromLocaleTag(localeTag)?.localeTag;
    if (_preferredLocale == normalizedNew && !_localeDirty) return;
    _preferredLocale = normalizedNew;
    _localeDirty = true;
  }

  /// Interprets platform return values from `FlutterTts.setLanguage()`.
  ///
  /// Android and iOS return `1` when accepted and `0` when rejected; some
  /// platform implementations may return `true`/`false`. Any other value is
  /// treated conservatively as rejected so [activeLocale] is never overstated.
  static bool isLanguageSetAccepted(Object? result) {
    if (result is bool) return result;
    if (result is num) return result == 1;
    return false;
  }

  Future<void> _applyResolvedLocale() async {
    final available =
        _cachedAvailableAccents ?? await getAvailableEnglishAccents();
    final resolution = EnglishAccent.resolveEffective(
      preferred: EnglishAccent.tryFromLocaleTag(_preferredLocale),
      available: available,
    );

    final candidates = <String>[];
    final effective = resolution.effectiveAccent;
    if (effective != null) {
      candidates.add(effective.localeTag);
    }
    const fallbackOrder = [
      EnglishAccent.unitedStates,
      EnglishAccent.unitedKingdom,
      EnglishAccent.india,
    ];
    for (final fallback in fallbackOrder) {
      final tag = fallback.localeTag;
      if (available.contains(fallback) && !candidates.contains(tag)) {
        candidates.add(tag);
      }
    }
    if (available.isEmpty && candidates.isEmpty) {
      // Detection unavailable or reported no target accents; attempt standard
      // US English fallback once without claiming it unless accepted.
      candidates.add(EnglishAccent.unitedStates.localeTag);
    }

    String? appliedLocale;
    for (final candidate in candidates) {
      try {
        final result = await _tts.setLanguage(candidate);
        if (isLanguageSetAccepted(result)) {
          appliedLocale = candidate;
          break;
        }
      } on PlatformException {
        // Try the next fallback candidate.
      }
    }

    _activeLocale = appliedLocale;
    _localeDirty = false;
  }

  Future<void> _ensureConfigured() async {
    try {
      if (!_configured) {
        await _tts.setSpeechRate(0.45);
        await _tts.setPitch(1.0);
        await _tts.awaitSpeakCompletion(true);
        _configured = true;
      }

      if (_localeDirty) {
        await _applyResolvedLocale();
      }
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
