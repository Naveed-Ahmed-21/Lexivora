import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Dart client for Lexivora's isolated Android `SpeechRecognizer` bridge
/// (`com.naveed.lexivora/speech_recognizer`).
///
/// Guarantees a fresh native `SpeechRecognizer` (`cancel` + `destroy` before
/// recreate) on every attempt and emits real Android errors *before* `done`.
class AndroidSpeechRecognizerClient {
  AndroidSpeechRecognizerClient({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.naveed.lexivora/speech_recognizer';

  final MethodChannel _channel;
  void Function(int sessionId, String status)? _onStatus;
  void Function(int sessionId, String words, bool isFinal)? _onResult;
  void Function(int sessionId, String errorMsg, bool permanent)? _onError;
  bool _handlerRegistered = false;

  void attachHandlers({
    required void Function(int sessionId, String status) onStatus,
    required void Function(int sessionId, String words, bool isFinal) onResult,
    required void Function(int sessionId, String errorMsg, bool permanent)
    onError,
  }) {
    _onStatus = onStatus;
    _onResult = onResult;
    _onError = onError;
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _channel.setMethodCallHandler(_handleMethodCall);
    }
  }

  void detachHandlers() {
    _onStatus = null;
    _onResult = null;
    _onError = null;
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    final args = call.arguments;
    if (args is! Map) return null;
    final sessionId = args['sessionId'];
    if (sessionId is! int) return null;

    switch (call.method) {
      case 'onStatus':
        final status = args['status'];
        if (status is String) {
          _onStatus?.call(sessionId, status);
        }
      case 'onResult':
        final words = args['recognizedWords'];
        final isFinal = args['isFinal'];
        if (words is String && isFinal is bool) {
          _onResult?.call(sessionId, words, isFinal);
        }
      case 'onError':
        final errorMsg = args['errorMsg'];
        final permanent = args['permanent'];
        if (errorMsg is String && permanent is bool) {
          _onError?.call(sessionId, errorMsg, permanent);
        }
    }
    return null;
  }

  Future<bool> hasPermission() async {
    final result = await _channel.invokeMethod<bool>('hasPermission');
    return result ?? false;
  }

  Future<bool> isAvailable() async {
    final result = await _channel.invokeMethod<bool>('isAvailable');
    return result ?? false;
  }

  Future<bool> requestPermission() async {
    final result = await _channel.invokeMethod<bool>('requestPermission', {
      'debugLogging': kDebugMode,
    });
    return result ?? false;
  }

  Future<bool> startListening({
    required int sessionId,
    required Duration listenFor,
    required Duration pauseFor,
    String? localeId,
    bool useDictationMode = false,
  }) async {
    final result = await _channel.invokeMethod<bool>('startListening', {
      'sessionId': sessionId,
      'listenForMs': listenFor.inMilliseconds,
      'pauseForMs': pauseFor.inMilliseconds,
      'localeId': localeId,
      'useDictationMode': useDictationMode,
      'debugLogging': kDebugMode,
    });
    return result ?? false;
  }

  Future<void> stopListening({int? sessionId}) async {
    await _channel.invokeMethod<bool>('stopListening', {
      'sessionId': sessionId,
    });
  }

  Future<void> cancelListening({int? sessionId}) async {
    await _channel.invokeMethod<bool>('cancelListening', {
      'sessionId': sessionId,
    });
  }
}
