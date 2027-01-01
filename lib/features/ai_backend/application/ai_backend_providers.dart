import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/errors/app_failure.dart';
import '../../../core/identity/identity_providers.dart';
import '../../../core/services/secure_key_store.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_models.dart';
import '../data/cloudflare_ai_backend_service.dart';
import '../data/groq_ai_backend_service.dart';
import '../data/routing_ai_backend_service.dart';
import '../domain/ai_backend_service.dart';
import '../domain/ai_models.dart';

/// Read-only AI backend configuration defaulting to the deployed Lexivora
/// Cloudflare Worker (`AI_ENABLED=true`, `LEXIVORA_AI_WORKER_URL=...`).
final aiBackendConfigProvider = Provider<AiBackendConfig>(
  (ref) => AiBackendConfig.fromEnvironment(),
);

/// Encrypted device-only secure storage for optional user-supplied API keys.
final secureKeyStoreProvider = Provider<SecureKeyStore>(
  (ref) => const PlatformSecureKeyStore(),
);

/// Shared HTTP client for optional AI calls (overridable with `MockClient` in
/// tests).
final aiHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Manages optional, identity-scoped Groq BYOK configuration without ever
/// exposing the raw API key inside UI state or logs.
class AiSettingsController extends Notifier<AiSettingsState> {
  static const String _keyPrefix = 'lexivora_groq_key_';
  static const String _modelPrefix = 'lexivora_groq_model_';

  int _generation = 0;

  String get _scopeSuffix {
    final identity = ref.read(activeIdentityProvider);
    final raw = identity?.key ?? 'device';
    return raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }

  String get _apiKeyStorageKey => '$_keyPrefix$_scopeSuffix';
  String get _modelStorageKey => '$_modelPrefix$_scopeSuffix';

  bool _isWorkerEligible() {
    final workerConfig = ref.read(aiBackendConfigProvider);
    final authStatus = ref.read(authControllerProvider).status;
    return workerConfig.isAvailable && authStatus != AuthStatus.unconfigured;
  }

  @override
  AiSettingsState build() {
    ref.onDispose(() => _generation++);
    final workerConfig = ref.watch(aiBackendConfigProvider);
    final authSlice = ref.watch(
      authControllerProvider.select(
        (s) => (status: s.status, isSignedIn: s.isSignedIn),
      ),
    );
    // Re-scope immediately whenever active identity changes (Task 12 isolation).
    ref.watch(activeIdentityProvider);

    if (workerConfig.isAvailable &&
        authSlice.status != AuthStatus.unconfigured) {
      return const AiSettingsState(
        mode: AiConnectionMode.workerBackend,
        isLoaded: true,
      );
    }

    final gen = ++_generation;
    Future<void>.microtask(() => _loadStoredSettings(gen));
    return const AiSettingsState(isLoaded: false);
  }

  Future<void> _loadStoredSettings(int gen) async {
    final store = ref.read(secureKeyStoreProvider);
    final storedKey = await store.read(_apiKeyStorageKey);
    final storedModel = await store.read(_modelStorageKey);
    if (!ref.mounted || gen != _generation) return;

    if (_isWorkerEligible()) {
      state = const AiSettingsState(
        mode: AiConnectionMode.workerBackend,
        isLoaded: true,
      );
      return;
    }

    final model = GroqModelOption.fromId(storedModel);
    final hasKey = storedKey != null && storedKey.trim().isNotEmpty;
    state = AiSettingsState(
      mode: hasKey ? AiConnectionMode.byokGroq : AiConnectionMode.disabled,
      selectedModel: model,
      maskedKeySuffix: hasKey ? maskKey(storedKey) : null,
      isLoaded: true,
    );
  }

  /// Reads the stored API key on demand for outbound requests only.
  /// Never expose the return value in widget trees, logs, or exceptions.
  Future<String?> readApiKeyForRequest() async {
    final key = await ref.read(secureKeyStoreProvider).read(_apiKeyStorageKey);
    final trimmed = key?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  Future<bool> saveApiKey(String rawKey) async {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Enter a valid Groq API key first.',
        clearInfo: true,
      );
      return false;
    }
    if (trimmed.length < 12 || trimmed.contains(RegExp(r'\s'))) {
      state = state.copyWith(
        errorMessage:
            'That does not look like a valid Groq API key. Remove any spaces '
            'and copy the full key from Groq Console.',
        clearInfo: true,
      );
      return false;
    }

    final gen = ++_generation;
    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      await ref.read(secureKeyStoreProvider).write(_apiKeyStorageKey, trimmed);
      await ref
          .read(secureKeyStoreProvider)
          .write(_modelStorageKey, state.selectedModel.id);
      if (!ref.mounted || gen != _generation) return false;
      state = state.copyWith(
        mode: AiConnectionMode.byokGroq,
        maskedKeySuffix: maskKey(trimmed),
        isLoaded: true,
        isBusy: false,
        infoMessage:
            'API key saved encrypted on this device. Tap "Test connection" to '
            'verify it with Groq.',
      );
      return true;
    } catch (_) {
      if (!ref.mounted || gen != _generation) return false;
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            'Could not save the API key securely on this device. Please try '
            'again.',
      );
      return false;
    }
  }

  Future<void> selectModel(GroqModelOption model) async {
    final gen = _generation;
    state = state.copyWith(
      selectedModel: model,
      clearError: true,
      clearInfo: true,
    );
    try {
      await ref.read(secureKeyStoreProvider).write(_modelStorageKey, model.id);
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(infoMessage: 'Model updated to ${model.label}.');
    } catch (_) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        errorMessage: 'Could not save the selected model right now.',
      );
    }
  }

  Future<bool> testConnection({String? candidateKey}) async {
    final gen = ++_generation;
    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final key = candidateKey?.trim().isNotEmpty == true
          ? candidateKey!.trim()
          : await readApiKeyForRequest();
      if (key == null || key.isEmpty) {
        if (!ref.mounted || gen != _generation) return false;
        state = state.copyWith(
          isBusy: false,
          errorMessage: 'Save or enter a Groq API key before testing.',
        );
        return false;
      }

      final service = GroqAiBackendService(
        readApiKey: () async => key,
        modelId: state.selectedModel.id,
        client: ref.read(aiHttpClientProvider),
      );
      await service.verifyApiKey(key);
      if (!ref.mounted || gen != _generation) return false;
      state = state.copyWith(
        isBusy: false,
        infoMessage:
            'Connection verified with ${state.selectedModel.label}. AI '
            'conversation practice and feedback are ready.',
      );
      return true;
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _generation) return false;
      state = state.copyWith(isBusy: false, errorMessage: failure.message);
      return false;
    } catch (_) {
      if (!ref.mounted || gen != _generation) return false;
      state = state.copyWith(
        isBusy: false,
        errorMessage:
            'Could not verify the connection right now. Check your internet '
            'connection and key.',
      );
      return false;
    }
  }

  Future<void> clearApiKey() async {
    final gen = ++_generation;
    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      await ref.read(secureKeyStoreProvider).delete(_apiKeyStorageKey);
      if (!ref.mounted || gen != _generation) return;
      final workerAvailable = ref.read(aiBackendConfigProvider).isAvailable;
      state = state.copyWith(
        mode: workerAvailable
            ? AiConnectionMode.workerBackend
            : AiConnectionMode.disabled,
        clearMaskedKey: true,
        isBusy: false,
        infoMessage:
            'API key removed from this device. Offline practice remains '
            'available.',
      );
    } catch (_) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Could not remove the saved key right now.',
      );
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearInfo: true);
  }

  static String maskKey(String key) {
    final trimmed = key.trim();
    if (trimmed.length <= 4) return '••••';
    return '••••${trimmed.substring(trimmed.length - 4)}';
  }
}

final aiSettingsProvider =
    NotifierProvider<AiSettingsController, AiSettingsState>(
      AiSettingsController.new,
    );

/// Provides the active [AiBackendService] routing strictly between:
/// 1. Cloudflare Worker backend (when `AI_ENABLED=true` and URL configured),
/// 2. User-supplied Groq free-tier API key (when saved in encrypted storage),
/// 3. Disabled mode throwing [AiUnavailableFailure] with zero network calls.
final aiBackendServiceProvider = Provider<AiBackendService>((ref) {
  final workerConfig = ref.watch(aiBackendConfigProvider);
  final aiSettings = ref.watch(aiSettingsProvider);
  final authRepo = ref.watch(authRepositoryProvider);
  final client = ref.watch(aiHttpClientProvider);

  final workerService = CloudflareAiBackendService(
    config: workerConfig,
    getIdToken: ({bool forceRefresh = false}) =>
        authRepo.getIdToken(forceRefresh: forceRefresh),
    client: client,
  );
  final groqService = GroqAiBackendService(
    readApiKey: () =>
        ref.read(aiSettingsProvider.notifier).readApiKeyForRequest(),
    modelId: aiSettings.selectedModel.id,
    client: client,
  );
  return RoutingAiBackendService(
    mode: aiSettings.mode,
    workerService: workerService,
    groqService: groqService,
  );
});
