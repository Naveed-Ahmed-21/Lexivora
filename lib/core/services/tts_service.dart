import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../errors/app_failure.dart';
import 'english_accent.dart';
import 'tts_voice_option.dart';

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

  /// Returns up to 3 real English voices exposed by the device TTS engine,
  /// prioritizing voices that match [localeTag].
  Future<List<TtsVoiceOption>> getAvailableEnglishVoices({String? localeTag});

  /// Applies a specific device [voice] (or clears it when `null`).
  Future<void> setPreferredVoice(TtsVoiceOption? voice);

  /// Plays [TtsVoiceCurator.previewSentence] using [voice] without changing
  /// persisted preferences.
  Future<void> previewVoice(TtsVoiceOption voice);

  /// The last resolved locale applied to playback, or `null` if using the
  /// device default voice.
  String? get activeLocale;

  /// The last resolved voice applied to playback, or `null` if using the
  /// default voice for [activeLocale].
  TtsVoiceOption? get activeVoice;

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
  FlutterTtsService({
    FlutterTts? tts,
    String? initialPreferredLocale,
    String? initialPreferredVoiceName,
    String? initialPreferredVoiceLocale,
  }) : _tts = tts ?? FlutterTts(),
       _preferredLocale = initialPreferredLocale,
       _preferredVoiceName = initialPreferredVoiceName,
       _preferredVoiceLocale = initialPreferredVoiceLocale;

  final FlutterTts _tts;
  String? _preferredLocale;
  String? _preferredVoiceName;
  String? _preferredVoiceLocale;
  String? _activeLocale;
  TtsVoiceOption? _activeVoice;
  List<EnglishAccent>? _cachedAvailableAccents;
  List<Object?>? _cachedRawVoices;
  bool _configured = false;
  bool _localeDirty = true;
  bool _voiceDirty = true;
  int _speakGeneration = 0;
  int _voiceGeneration = 0;
  bool _activeSpeakCancelled = false;
  bool _isSpeaking = false;
  String? _lastSpeakError;
  Future<void>? _configureInFlight;
  Future<void> _pendingStop = Future<void>.value();

  @override
  String? get activeLocale => _activeLocale;

  @override
  TtsVoiceOption? get activeVoice => _activeVoice;

  /// Pre-initializes the device TTS engine, callbacks, and cached locale/voice
  /// settings so the first [speak] call starts without cold-start setup lag.
  ///
  /// Safe to call multiple times or concurrently with [speak]; swallows
  /// platform initialization errors so app startup is never disrupted.
  Future<void> warmUp() async {
    try {
      await _ensureConfigured();
    } on SpeechPlaybackFailure {
      // Errors will be surfaced honestly if the user later attempts playback.
    }
  }

  @override
  Future<List<EnglishAccent>> getAvailableEnglishAccents() async {
    final detectedTags = <String>{};
    var enumerationSucceeded = false;

    try {
      final rawLanguages = await _tts.getLanguages;
      if (rawLanguages is Iterable) {
        enumerationSucceeded = true;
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
        enumerationSucceeded = true;
        _cachedRawVoices = List<Object?>.unmodifiable(rawVoices);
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
      // Keep whatever tags getLanguages already reported.
    } on PlatformException {
      // Keep whatever tags getLanguages already reported.
    } catch (_) {
      // Keep whatever tags getLanguages already reported.
    }

    final available = EnglishAccent.detectAvailable(detectedTags);
    // Only cache when voice enumeration actually returned usable data; an empty
    // or failed lookup must not be treated as proof that TTS cannot speak.
    if (enumerationSucceeded && available.isNotEmpty) {
      _cachedAvailableAccents = available;
    }
    return available;
  }

  @override
  Future<List<TtsVoiceOption>> getAvailableEnglishVoices({
    String? localeTag,
  }) async {
    Iterable<Object?> rawVoices = const [];
    try {
      final fetched = await _tts.getVoices;
      if (fetched is Iterable) {
        final list = List<Object?>.unmodifiable(fetched);
        _cachedRawVoices = list;
        rawVoices = list;
      }
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      rawVoices = _cachedRawVoices ?? const [];
    } catch (_) {
      rawVoices = _cachedRawVoices ?? const [];
    }
    final curated = TtsVoiceCurator.selectOptions(
      rawVoices: rawVoices,
      targetLocaleTag: localeTag ?? _preferredLocale ?? _activeLocale,
    );
    if (kDebugMode) {
      final englishCount = rawVoices.where((raw) {
        if (raw is! Map) return false;
        final locale = raw['locale'];
        return locale is String && locale.trim().toLowerCase().startsWith('en');
      }).length;
      final selectedSummary = curated
          .map((v) => '${v.name}@${v.normalizedLocale}')
          .join(', ');
      debugPrint(
        '[LexivoraTTS] voices target=${localeTag ?? _preferredLocale ?? _activeLocale ?? "auto"} '
        'total=${rawVoices.length} english=$englishCount curated=[$selectedSummary]',
      );
    }
    return curated;
  }

  @override
  Future<void> setPreferredVoice(TtsVoiceOption? voice) async {
    _voiceGeneration++;
    final nextName = voice?.name.trim();
    final nextLocale = voice?.normalizedLocale;
    if (_preferredVoiceName == nextName &&
        _preferredVoiceLocale == nextLocale &&
        !_voiceDirty) {
      return;
    }
    _preferredVoiceName = (nextName == null || nextName.isEmpty)
        ? null
        : nextName;
    _preferredVoiceLocale = (nextLocale == null || nextLocale.isEmpty)
        ? null
        : nextLocale;
    _activeVoice = voice;
    _voiceDirty = true;
  }

  @override
  Future<void> previewVoice(TtsVoiceOption voice) async {
    final previewGen = ++_voiceGeneration;
    final prevActive = _activeVoice;
    await stop();
    if (previewGen != _voiceGeneration) return;
    await _ensureConfigured();
    if (previewGen != _voiceGeneration) return;
    try {
      await _tts.setVoice(voice.toPlatformVoiceMap());
      if (previewGen != _voiceGeneration) return;
      _activeVoice = voice;
      await speak(TtsVoiceCurator.previewSentence);
    } on SpeechPlaybackFailure {
      rethrow;
    } on MissingPluginException {
      throw const SpeechPlaybackFailure(
        'Text-to-speech is not supported on this device.',
      );
    } on PlatformException {
      throw const SpeechPlaybackFailure(
        'Unable to preview this voice right now.',
      );
    } finally {
      if (previewGen == _voiceGeneration) {
        _activeVoice = prevActive;
        _voiceDirty = true;
      }
    }
  }

  @override
  Future<void> setPreferredLocale(String? localeTag) async {
    final normalizedNew = localeTag == null
        ? null
        : EnglishAccent.tryFromLocaleTag(localeTag)?.localeTag;
    if (_preferredLocale == normalizedNew && !_localeDirty) return;
    _preferredLocale = normalizedNew;
    _localeDirty = true;
    _voiceDirty = true;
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

  Future<void> _applyResolvedVoice() async {
    _voiceDirty = false;
    final desiredName = _preferredVoiceName;
    if (desiredName == null || desiredName.isEmpty) {
      _activeVoice = null;
      return;
    }

    // Reuse cached raw voices populated during locale detection to avoid a
    // redundant native getVoices round-trip on first playback.
    final cached = _cachedRawVoices;
    final options = cached != null
        ? TtsVoiceCurator.selectOptions(
            rawVoices: cached,
            targetLocaleTag: _activeLocale ?? _preferredLocale,
          )
        : await getAvailableEnglishVoices(
            localeTag: _activeLocale ?? _preferredLocale,
          );
    final resolved = TtsVoiceCurator.resolveEffective(
      options: options,
      savedName: desiredName,
      savedLocale: _preferredVoiceLocale,
    );
    final effective = resolved.effective;
    if (effective == null) {
      _activeVoice = null;
      return;
    }

    try {
      final result = await _tts.setVoice(effective.toPlatformVoiceMap());
      // Android/iOS return 1 or true when accepted; ignore if engine rejects so
      // playback still succeeds using the active language fallback.
      if (result == null || isLanguageSetAccepted(result)) {
        _activeVoice = effective;
      } else {
        _activeVoice = null;
      }
    } on MissingPluginException {
      _activeVoice = null;
    } on PlatformException {
      _activeVoice = null;
    } catch (_) {
      _activeVoice = null;
    }
  }

  Future<void> _ensureConfigured() {
    if (_configured && !_localeDirty && !_voiceDirty) {
      return Future<void>.value();
    }
    final inFlight = _configureInFlight;
    if (inFlight != null) return inFlight;

    final future = _runConfigure().whenComplete(() {
      _configureInFlight = null;
    });
    _configureInFlight = future;
    return future;
  }

  Future<void> _runConfigure() async {
    try {
      if (!_configured) {
        _tts.setStartHandler(() {
          if (!_activeSpeakCancelled) {
            _isSpeaking = true;
          }
        });
        _tts.setCompletionHandler(() {
          _isSpeaking = false;
        });
        _tts.setCancelHandler(() {
          _isSpeaking = false;
        });
        _tts.setErrorHandler((dynamic message) {
          _isSpeaking = false;
          final text = message?.toString().trim();
          _lastSpeakError = (text == null || text.isEmpty)
              ? 'Unable to play pronunciation right now.'
              : text;
        });
        await _tts.setSpeechRate(0.45);
        await _tts.setPitch(1.0);
        await _tts.awaitSpeakCompletion(true);
        _configured = true;
      }

      if (_localeDirty) {
        await _applyResolvedLocale();
      }
      if (_voiceDirty) {
        await _applyResolvedVoice();
      }
    } on MissingPluginException {
      throw const SpeechPlaybackFailure(
        'Text-to-speech is not supported on this device.',
      );
    } on PlatformException {
      throw const SpeechPlaybackFailure(
        'Could not initialize the device text-to-speech engine.',
      );
    }
  }

  Future<void> _enqueueNativeStop() {
    final next = _pendingStop.then((_) async {
      try {
        await _tts.stop();
      } on MissingPluginException {
        // Ignore on unsupported platforms so UI state can recover cleanly.
      } on PlatformException {
        // Ignore stop failures cleanly so queue is never poisoned.
      }
    });
    _pendingStop = next;
    return next;
  }

  @override
  Future<void> speak(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const SpeechPlaybackFailure('There is no text to pronounce.');
    }

    final gen = ++_speakGeneration;
    _activeSpeakCancelled = false;
    _lastSpeakError = null;

    if (_isSpeaking) {
      await _enqueueNativeStop();
      if (gen != _speakGeneration || _activeSpeakCancelled) return;
    } else {
      // Wait for any previously dispatched stop so it cannot cut off this
      // newly started utterance.
      await _pendingStop;
      if (gen != _speakGeneration || _activeSpeakCancelled) return;
    }

    await _ensureConfigured();
    if (gen != _speakGeneration || _activeSpeakCancelled) return;

    _lastSpeakError = null;
    _isSpeaking = true;
    try {
      final result = await _tts.speak(trimmed);
      if (gen != _speakGeneration || _activeSpeakCancelled) {
        return;
      }
      if (_lastSpeakError != null) {
        throw const SpeechPlaybackFailure(
          'Unable to play pronunciation right now.',
        );
      }
      // On Android (flutter_tts QUEUE_FLUSH + awaitSpeakCompletion), result==0
      // is returned when an utterance is stopped or rejected while another is
      // speaking — it does NOT mean no compatible English voice is installed.
      if (result is int && result == 0) {
        throw const SpeechPlaybackFailure(
          'Speech playback was interrupted. Please try again.',
        );
      }
    } on SpeechPlaybackFailure {
      rethrow;
    } on MissingPluginException {
      throw const SpeechPlaybackFailure(
        'Text-to-speech is not supported on this device.',
      );
    } on PlatformException {
      throw const SpeechPlaybackFailure(
        'Unable to play pronunciation right now.',
      );
    } catch (_) {
      throw const SpeechPlaybackFailure(
        'Unable to play pronunciation right now.',
      );
    } finally {
      if (gen == _speakGeneration) {
        _isSpeaking = false;
      }
    }
  }

  @override
  Future<void> stop() async {
    _activeSpeakCancelled = true;
    _speakGeneration++;
    _isSpeaking = false;
    await _enqueueNativeStop();
  }

  @override
  Future<void> dispose() async {
    await stop();
  }
}
