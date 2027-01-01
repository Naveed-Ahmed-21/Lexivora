import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_text_field.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../auth/application/auth_providers.dart';
import '../application/ai_backend_providers.dart';
import '../domain/ai_models.dart';

/// Optional AI configuration screen supporting a zero-budget user-supplied Groq
/// API key stored encrypted on-device (Android Keystore / iOS Keychain).
///
/// Raw API keys are never echoed back, logged, synced to cloud storage, or
/// bundled in the application.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  final _keyController = TextEditingController();
  bool _obscureKey = true;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    FocusScope.of(context).unfocus();
    final saved = await ref
        .read(aiSettingsProvider.notifier)
        .saveApiKey(_keyController.text);
    if (saved && mounted) {
      _keyController.clear();
      setState(() => _obscureKey = true);
    }
  }

  Future<void> _testConnection() async {
    FocusScope.of(context).unfocus();
    final candidate = _keyController.text.trim();
    await ref
        .read(aiSettingsProvider.notifier)
        .testConnection(candidateKey: candidate.isEmpty ? null : candidate);
  }

  Future<void> _removeKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove API key?'),
        content: const Text(
          'Your saved Groq API key will be deleted from this device. Offline '
          'speaking practice and scripted roleplays will continue working.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      _keyController.clear();
      await ref.read(aiSettingsProvider.notifier).clearApiKey();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(aiSettingsProvider);
    final isSignedIn = ref.watch(
      authControllerProvider.select((s) => s.isSignedIn),
    );
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('AI practice settings')),
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
          ),
          children: [
            LexivoraCard(
              backgroundColor: settings.isAvailable
                  ? AppColors.primaryTint
                  : AppColors.surface,
              borderColor: settings.isAvailable
                  ? AppColors.primary
                  : AppColors.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        settings.isAvailable
                            ? Icons.auto_awesome_rounded
                            : Icons.cloud_off_rounded,
                        color: settings.isAvailable
                            ? AppColors.primary
                            : AppColors.textMuted,
                        size: 22,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          settings.statusLabel,
                          style: textTheme.titleSmall?.copyWith(
                            color: settings.isAvailable
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    settings.mode == AiConnectionMode.workerBackend
                        ? (isSignedIn
                              ? 'Powered by Articulation AI. AI conversation '
                                    'practice and language feedback are '
                                    'available — no personal API key is needed.'
                              : 'Powered by Articulation AI. Sign in to start '
                                    'using AI conversation practice and '
                                    'feedback — no API key is needed.')
                        : settings.hasUserKey
                        ? 'Saved key ending in ${settings.maskedKeySuffix}. '
                              'Requests go directly from this device to Groq '
                              'using your own free-tier quota.'
                        : 'AI is completely optional. Without a key, '
                              'Articulation keeps all vocabulary, quizzes, '
                              'flashcards, streaks, and offline speaking '
                              'exercises active.',
                    style: textTheme.bodySmall,
                  ),
                  if (settings.infoMessage != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      settings.infoMessage!,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (settings.errorMessage != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      settings.errorMessage!,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (settings.mode != AiConnectionMode.workerBackend) ...[
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(
                title: 'Connect your free Groq API key',
                subtitle:
                    'Optional — no credit card required on Groq Free Plan',
              ),
              const SizedBox(height: AppSpacing.sm),
              LexivoraCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LexivoraTextField(
                      controller: _keyController,
                      label: settings.hasUserKey
                          ? 'Replace Groq API key'
                          : 'Groq API key',
                      hintText: 'gsk_...',
                      obscureText: _obscureKey,
                      textInputAction: TextInputAction.done,
                      suffixIcon: IconButton(
                        tooltip: _obscureKey ? 'Show API key' : 'Hide API key',
                        icon: Icon(
                          _obscureKey
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: AppColors.textMuted,
                        ),
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                      ),
                      onSubmitted: (_) => _saveKey(),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Create a free API key at console.groq.com. Do not share '
                      'your key with anyone.',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    LexivoraPrimaryButton(
                      label: settings.hasUserKey
                          ? 'Update API key'
                          : 'Save API key securely',
                      icon: Icons.lock_outline_rounded,
                      isLoading: settings.isBusy,
                      onPressed: settings.isBusy ? null : _saveKey,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    LexivoraSecondaryButton(
                      label: 'Test connection',
                      icon: Icons.wifi_tethering_rounded,
                      onPressed:
                          settings.isBusy ||
                              (!settings.hasUserKey &&
                                  _keyController.text.trim().isEmpty)
                          ? null
                          : _testConnection,
                    ),
                    if (settings.hasUserKey) ...[
                      const SizedBox(height: AppSpacing.xs),
                      TextButton.icon(
                        onPressed: settings.isBusy ? null : _removeKey,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.error,
                          size: 18,
                        ),
                        label: const Text(
                          'Remove saved key',
                          style: TextStyle(color: AppColors.error),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(
                title: 'AI model',
                subtitle: 'Choose a Groq free-tier compatible chat model',
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final model in GroqModelOption.values) ...[
                _ModelOptionCard(
                  model: model,
                  selected: settings.selectedModel == model,
                  onTap: settings.isBusy
                      ? null
                      : () => ref
                            .read(aiSettingsProvider.notifier)
                            .selectModel(model),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(title: 'Security & limitations'),
            const SizedBox(height: AppSpacing.sm),
            LexivoraCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _BulletLine(
                    text: settings.mode == AiConnectionMode.workerBackend
                        ? 'Requests are authenticated with your account token '
                              'and sent securely over HTTPS to Articulation AI. '
                              'No raw audio or API keys are stored on this '
                              'device.'
                        : 'Your key is encrypted on this device (Android '
                              'Keystore / iOS Keychain) and scoped to your '
                              'active account.',
                    textTheme: textTheme,
                  ),
                  _BulletLine(
                    text:
                        'Articulation never bundles a shared API key, never '
                        'logs your key, and never uploads personal keys to '
                        'cloud storage.',
                    textTheme: textTheme,
                  ),
                  _BulletLine(
                    text: settings.mode == AiConnectionMode.workerBackend
                        ? 'AI usage is rate-limited to protect the free '
                              'service. Offline scripted practice remains '
                              'available anytime.'
                        : 'Free-tier requests are rate-limited by Groq (RPM, '
                              'RPD, TPM, TPD). Check your exact live limits in '
                              'Groq Console → Settings → Limits.',
                    textTheme: textTheme,
                  ),
                  _BulletLine(
                    text: kAiSpeakingLimitationsNotice,
                    textTheme: textTheme,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelOptionCard extends StatelessWidget {
  const _ModelOptionCard({
    required this.model,
    required this.selected,
    required this.onTap,
  });

  final GroqModelOption model;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LexivoraCard(
      onTap: onTap,
      backgroundColor: selected ? AppColors.primaryTint : AppColors.surface,
      borderColor: selected ? AppColors.primary : AppColors.border,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Icon(
            selected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_off_rounded,
            color: selected ? AppColors.primary : AppColors.textMuted,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(model.label, style: textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(model.description, style: textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BulletLine extends StatelessWidget {
  const _BulletLine({required this.text, required this.textTheme});

  final String text;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 6, color: AppColors.primary),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: textTheme.bodySmall)),
        ],
      ),
    );
  }
}
