import 'package:flutter/services.dart';

/// Encrypted device-only storage abstraction for optional user-supplied API
/// keys. Values stored here are never synced to cloud storage or logged.
abstract interface class SecureKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Platform implementation backed by Android Keystore (AES-256-GCM) and iOS
/// Keychain via `com.naveed.lexivora/secure_storage`.
class PlatformSecureKeyStore implements SecureKeyStore {
  const PlatformSecureKeyStore();

  static const MethodChannel _channel = MethodChannel(
    'com.naveed.lexivora/secure_storage',
  );

  @override
  Future<String?> read(String key) async {
    try {
      final result = await _channel.invokeMethod<String>('read', {'key': key});
      if (result == null || result.trim().isEmpty) return null;
      return result;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    await _channel.invokeMethod<void>('write', {'key': key, 'value': value});
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _channel.invokeMethod<void>('delete', {'key': key});
    } on MissingPluginException {
      // No secure storage available in unsupported/headless environments.
    }
  }
}

/// In-memory [SecureKeyStore] for tests.
class InMemorySecureKeyStore implements SecureKeyStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
