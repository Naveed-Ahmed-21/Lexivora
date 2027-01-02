import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/identity/identity_providers.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_card.dart';
import '../../../core/widgets/lexivora_text_field.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/section_header.dart';
import '../../ai_backend/application/ai_backend_providers.dart';
import '../../ai_backend/domain/ai_models.dart';
import '../../settings/domain/app_info.dart';
import '../../sync/application/account_hydration_controller.dart';
import '../../sync/application/auto_sync_controller.dart';
import '../../sync/application/sync_providers.dart';
import '../../sync/domain/sync_models.dart';
import '../application/auth_providers.dart';
import '../domain/auth_models.dart';

/// Optional cloud account, guest-to-cloud migration, and AI backend
/// availability screen. Guest mode always remains fully functional offline.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key, this.initialRegisterMode = false});

  final bool initialRegisterMode;

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  late final TapGestureRecognizer _termsRecognizer;
  late final TapGestureRecognizer _privacyRecognizer;

  late bool _isRegisterMode;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _acceptedTerms = false;
  bool _isMigratingGuest = false;
  bool _awaitingPostAuthNavigation = false;
  String? _guestMigrationMessage;
  bool _guestMigrationIsError = false;
  String? _termsError;
  String? _resetEmailError;

  @override
  void initState() {
    super.initState();
    _isRegisterMode = widget.initialRegisterMode;
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () => _openLegalRoute(AppRoutes.terms);
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () => _openLegalRoute(AppRoutes.privacyPolicy);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  void _openLegalRoute(String route) {
    if (GoRouter.maybeOf(context) != null) {
      context.push(route);
    }
  }

  void _resetFormFields({bool keepEmail = false}) {
    _nameController.clear();
    if (!keepEmail) _emailController.clear();
    _passwordController.clear();
    _confirmPasswordController.clear();
    _obscurePassword = true;
    _obscureConfirmPassword = true;
    _acceptedTerms = false;
    _termsError = null;
    _resetEmailError = null;
    _formKey.currentState?.reset();
  }

  void _switchMode() {
    ref.read(authControllerProvider.notifier).clearMessages();
    setState(() {
      _isRegisterMode = !_isRegisterMode;
      _resetFormFields(keepEmail: true);
    });
  }

  static bool _looksLikeEmail(String email) {
    final trimmed = email.trim();
    final atIndex = trimmed.indexOf('@');
    final dotIndex = trimmed.lastIndexOf('.');
    return atIndex > 0 &&
        dotIndex > atIndex + 1 &&
        dotIndex < trimmed.length - 1;
  }

  void _tryNavigateAfterAuth(
    AuthState authState,
    AccountHydrationState hydration,
  ) {
    if (!mounted || !_awaitingPostAuthNavigation) return;
    if (!authState.isSignedIn || authState.user == null) return;
    final targetUid = authState.user!.uid;

    if (hydration.status == HydrationStatus.failed &&
        hydration.uid == targetUid) {
      setState(() => _awaitingPostAuthNavigation = false);
      return;
    }

    if (hydration.status != HydrationStatus.ready ||
        hydration.uid != targetUid) {
      return;
    }

    final hasEligibleGuest = ref
        .read(accountHydrationProvider.notifier)
        .hasEligibleGuestToMigrate();
    if (hasEligibleGuest || GoRouter.maybeOf(context) == null) {
      _awaitingPostAuthNavigation = false;
      return;
    }

    _awaitingPostAuthNavigation = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentAuth = ref.read(authControllerProvider);
      final currentHydration = ref.read(accountHydrationProvider);
      if (!currentAuth.isSignedIn ||
          currentAuth.user?.uid != targetUid ||
          currentHydration.status != HydrationStatus.ready ||
          currentHydration.uid != targetUid) {
        return;
      }
      if (GoRouter.maybeOf(context) != null) {
        context.go(AppRoutes.today);
      }
    });
  }

  Future<void> _submitAuth() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _resetEmailError = null;
      _termsError = _isRegisterMode && !_acceptedTerms
          ? 'Please agree to the Terms and Conditions and Privacy Policy.'
          : null;
    });

    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid || (_isRegisterMode && !_acceptedTerms)) {
      return;
    }

    _awaitingPostAuthNavigation = true;
    final notifier = ref.read(authControllerProvider.notifier);
    final email = _emailController.text.trim();
    // Passwords are intentionally NOT trimmed or modified.
    final password = _passwordController.text;
    final success = _isRegisterMode
        ? await notifier.registerWithEmail(
            email: email,
            password: password,
            displayName: _nameController.text.trim(),
            acceptedTerms: _acceptedTerms,
            termsVersion: AppInfo.termsVersion,
          )
        : await notifier.signInWithEmail(email: email, password: password);
    if (!mounted) return;
    if (success) {
      // Clear the active-guest flag without touching unclaimed guest progress so
      // signing out or transient auth events never flash back into guest scope.
      await ref.read(guestSessionProvider.notifier).deactivateGuestMode();
      if (!mounted) return;
      setState(() {
        _isRegisterMode = false;
        _resetFormFields();
      });
      _tryNavigateAfterAuth(
        ref.read(authControllerProvider),
        ref.read(accountHydrationProvider),
      );
    } else {
      setState(() {
        _awaitingPostAuthNavigation = false;
      });
    }
  }

  Future<void> _requestPasswordReset() async {
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    if (!_looksLikeEmail(email)) {
      setState(() {
        _resetEmailError = 'Enter a valid email address first.';
      });
      return;
    }
    setState(() => _resetEmailError = null);
    await ref.read(authControllerProvider.notifier).sendPasswordReset(email);
  }

  Future<void> _handleSignOut() async {
    await ref.read(guestSessionProvider.notifier).deactivateGuestMode();
    ref.read(autoSyncProvider.notifier).resetForSignOut();
    ref.read(migrationControllerProvider.notifier).resetForSignOut();
    final signedOut = await ref.read(authControllerProvider.notifier).signOut();
    if (!mounted || !signedOut) return;
    setState(() {
      _isRegisterMode = false;
      _awaitingPostAuthNavigation = false;
      _guestMigrationMessage = null;
      _guestMigrationIsError = false;
      _resetFormFields();
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Signed out. Your cloud backup remains safe.'),
        ),
      );
    if (GoRouter.maybeOf(context) != null) {
      context.go(AppRoutes.authEntry);
    }
  }

  Future<void> _leaveGuestMode() async {
    await ref.read(guestSessionProvider.notifier).deactivateGuestMode();
    if (!mounted) return;
    if (GoRouter.maybeOf(context) != null) {
      context.go(AppRoutes.authEntry);
    }
  }

  Future<void> _confirmAndMigrateGuest() async {
    final user = ref.read(currentAuthUserProvider);
    final guestId = ref.read(identityStoreProvider)?.unclaimedGuestId;
    if (user == null || guestId == null || _isMigratingGuest) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Merge guest progress?'),
        content: Text(
          'Your unclaimed guest learning progress on this device will be '
          'merged into ${user.email}. Once verified, this guest session cannot '
          'be imported into another account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Merge progress'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isMigratingGuest = true;
      _guestMigrationMessage = null;
      _guestMigrationIsError = false;
    });
    final result = await ref
        .read(accountHydrationProvider.notifier)
        .migrateGuestToAccount(guestId: guestId, uid: user.uid);
    if (!mounted) return;
    setState(() {
      _isMigratingGuest = false;
      _guestMigrationMessage = result.message;
      _guestMigrationIsError = !result.success;
    });
  }

  Future<void> _runMigration({bool forceFullResync = false}) async {
    final user = ref.read(currentAuthUserProvider);
    if (user == null) return;
    await ref
        .read(migrationControllerProvider.notifier)
        .runMigration(uid: user.uid, forceFullResync: forceFullResync);
  }

  @override
  Widget build(BuildContext context) {
    // Ensure form state is wiped whenever auth transitions to signed-out or
    // another account, even if triggered outside this widget.
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (!mounted) return;
      final signedOutExternally =
          (previous?.isSignedIn ?? false) && !next.isSignedIn;
      final switchedUser =
          previous?.user?.uid != null &&
          next.user?.uid != null &&
          previous!.user!.uid != next.user!.uid;
      if (signedOutExternally || switchedUser) {
        setState(() {
          _isRegisterMode = false;
          _awaitingPostAuthNavigation = false;
          _resetFormFields();
        });
      }
    });
    // Transition straight to Today once sign-in/registration succeeds and the
    // authenticated account's hydration completes cleanly (unless an unclaimed
    // guest session requires an explicit merge decision first).
    ref.listen<AccountHydrationState>(accountHydrationProvider, (
      previous,
      next,
    ) {
      if (!mounted || !_awaitingPostAuthNavigation) return;
      _tryNavigateAfterAuth(ref.read(authControllerProvider), next);
    });

    final authState = ref.watch(authControllerProvider);
    final hydration = ref.watch(accountHydrationProvider);
    final migration = ref.watch(migrationControllerProvider);
    final aiSettings = ref.watch(aiSettingsProvider);
    final guestSession = ref.watch(guestSessionProvider);
    final hasEligibleGuest =
        authState.isSignedIn &&
        ref.read(accountHydrationProvider.notifier).hasEligibleGuestToMigrate();
    final textTheme = Theme.of(context).textTheme;
    final router = GoRouter.maybeOf(context);
    final stackHasAuthEntry =
        router != null &&
        router.routerDelegate.currentConfiguration.matches.any(
          (m) => m.matchedLocation == AppRoutes.authEntry,
        );
    final interceptBackToToday =
        authState.isSignedIn &&
        router != null &&
        (stackHasAuthEntry || !router.canPop());

    return PopScope(
      canPop: !interceptBackToToday,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !interceptBackToToday || !mounted) return;
        router.go(AppRoutes.today);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Account & cloud sync')),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authState.isSignedIn
                          ? 'Signed in'
                          : 'Guest mode (offline-first)',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      authState.isSignedIn
                          ? authState.user!.email
                          : 'All vocabulary, flashcards, quizzes, speaking history, '
                                'streaks, and achievements are stored safely on '
                                'this device. Signing in is optional.',
                      style: textTheme.bodyMedium,
                    ),
                    if (authState.isSignedIn &&
                        (authState.user!.displayName?.trim().isNotEmpty ??
                            false)) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        authState.user!.displayName!.trim(),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                    if (authState.infoMessage != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        authState.infoMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                    if (authState.errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        authState.errorMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (authState.status == AuthStatus.unconfigured) ...[
                const SectionHeader(title: 'Cloud account setup'),
                const SizedBox(height: AppSpacing.sm),
                LexivoraCard(
                  child: Text(
                    'Cloud configuration files (google-services.json / '
                    'GoogleService-Info.plist) have not been added to this build '
                    'yet. Guest learning continues working normally offline.',
                    style: textTheme.bodyMedium,
                  ),
                ),
              ] else if (authState.isSignedIn) ...[
                if (hydration.status == HydrationStatus.dataLoading) ...[
                  LexivoraCard(
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'Restoring your cloud progress...',
                            style: textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ] else if (hydration.status == HydrationStatus.failed) ...[
                  LexivoraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          hydration.errorMessage ?? 'Could not restore your cloud progress right now.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        LexivoraSecondaryButton(
                          label: 'Retry cloud restoration',
                          icon: Icons.refresh_rounded,
                          onPressed: () => ref
                              .read(accountHydrationProvider.notifier)
                              .retryHydration(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (hasEligibleGuest) ...[
                  const SectionHeader(title: 'Unclaimed guest progress found'),
                  const SizedBox(height: AppSpacing.sm),
                  LexivoraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'This device has an unclaimed guest learning session. '
                          'You can merge it into ${authState.user!.email} once. '
                          'It will never be merged automatically.',
                          style: textTheme.bodyMedium,
                        ),
                        if (_guestMigrationMessage != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            _guestMigrationMessage!,
                            style: textTheme.bodySmall?.copyWith(
                              color: _guestMigrationIsError
                                  ? AppColors.error
                                  : AppColors.primary,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        LexivoraPrimaryButton(
                          label: 'Merge guest progress into account',
                          icon: Icons.merge_type_rounded,
                          isLoading: _isMigratingGuest,
                          onPressed: _isMigratingGuest
                              ? null
                              : _confirmAndMigrateGuest,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ] else if (_guestMigrationMessage != null) ...[
                  LexivoraCard(
                    child: Text(
                      _guestMigrationMessage!,
                      style: textTheme.bodySmall?.copyWith(
                        color: _guestMigrationIsError
                            ? AppColors.error
                            : AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                const SectionHeader(title: 'Cloud backup & sync'),
                const SizedBox(height: AppSpacing.sm),
                _MigrationStatusCard(
                  checkpoint: migration,
                  currentUid: authState.user!.uid,
                  onSync: () => _runMigration(),
                  onFullResync: () => _runMigration(forceFullResync: true),
                ),
                const SizedBox(height: AppSpacing.md),
                LexivoraPrimaryButton(
                  label: 'Continue to Today',
                  icon: Icons.arrow_forward_rounded,
                  onPressed: hydration.isBlocking
                      ? null
                      : () {
                          if (GoRouter.maybeOf(context) != null) {
                            context.go(AppRoutes.today);
                          }
                        },
                ),
                const SizedBox(height: AppSpacing.sm),
                LexivoraSecondaryButton(
                  label: 'Sign out',
                  icon: Icons.logout_rounded,
                  onPressed: authState.isBusy ? null : _handleSignOut,
                ),
              ] else ...[
                if (guestSession.isActive) ...[
                  LexivoraSecondaryButton(
                    label: 'Leave guest mode',
                    icon: Icons.switch_account_outlined,
                    onPressed: authState.isBusy ? null : _leaveGuestMode,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                SectionHeader(
                  title: _isRegisterMode
                      ? 'Create optional account'
                      : 'Sign in',
                ),
                const SizedBox(height: AppSpacing.sm),
                LexivoraCard(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_isRegisterMode) ...[
                          LexivoraTextField(
                            controller: _nameController,
                            label: 'Name',
                            hintText: 'Your full name',
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            validator: (value) {
                              if ((value ?? '').trim().isEmpty) {
                                return 'Enter your name.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        LexivoraTextField(
                          controller: _emailController,
                          label: 'Email',
                          hintText: 'name@example.com',
                          errorText: _resetEmailError,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          onChanged: (_) {
                            if (_resetEmailError != null) {
                              setState(() => _resetEmailError = null);
                            }
                          },
                          validator: (value) {
                            if (!_looksLikeEmail(value ?? '')) {
                              return 'Enter a valid email address.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        LexivoraTextField(
                          controller: _passwordController,
                          label: 'Password',
                          obscureText: _obscurePassword,
                          textInputAction: _isRegisterMode
                              ? TextInputAction.next
                              : TextInputAction.done,
                          autofillHints: [
                            _isRegisterMode
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: AppColors.textMuted,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                          onSubmitted: (_) {
                            if (!_isRegisterMode) _submitAuth();
                          },
                          validator: (value) {
                            final raw = value ?? '';
                            if (raw.isEmpty) {
                              return 'Enter your password.';
                            }
                            if (_isRegisterMode && raw.length < 6) {
                              return 'Password must be at least 6 characters.';
                            }
                            return null;
                          },
                        ),
                        if (_isRegisterMode) ...[
                          const SizedBox(height: AppSpacing.sm),
                          LexivoraTextField(
                            controller: _confirmPasswordController,
                            label: 'Re-enter Password',
                            obscureText: _obscureConfirmPassword,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.newPassword],
                            suffixIcon: IconButton(
                              tooltip: _obscureConfirmPassword
                                  ? 'Show confirm password'
                                  : 'Hide confirm password',
                              icon: Icon(
                                _obscureConfirmPassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: AppColors.textMuted,
                              ),
                              onPressed: () => setState(
                                () => _obscureConfirmPassword =
                                    !_obscureConfirmPassword,
                              ),
                            ),
                            onSubmitted: (_) => _submitAuth(),
                            validator: (value) {
                              final confirm = value ?? '';
                              if (confirm.isEmpty) {
                                return 'Re-enter your password.';
                              }
                              if (confirm != _passwordController.text) {
                                return 'Passwords do not match.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                label:
                                    'I agree to the Terms and Conditions and '
                                    'Privacy Policy.',
                                checked: _acceptedTerms,
                                child: SizedBox(
                                  width: AppSpacing.minTouchTarget,
                                  height: AppSpacing.minTouchTarget,
                                  child: Checkbox(
                                    value: _acceptedTerms,
                                    activeColor: AppColors.primary,
                                    onChanged: authState.isBusy
                                        ? null
                                        : (checked) {
                                            setState(() {
                                              _acceptedTerms = checked ?? false;
                                              if (_acceptedTerms) {
                                                _termsError = null;
                                              }
                                            });
                                          },
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text.rich(
                                    TextSpan(
                                      style: textTheme.bodySmall?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                      children: [
                                        const TextSpan(text: 'I agree to the '),
                                        TextSpan(
                                          text: 'Terms and Conditions',
                                          recognizer: _termsRecognizer,
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                        ),
                                        const TextSpan(text: ' and '),
                                        TextSpan(
                                          text: 'Privacy Policy',
                                          recognizer: _privacyRecognizer,
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                        ),
                                        const TextSpan(text: '.'),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_termsError != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Padding(
                              padding: const EdgeInsets.only(
                                left: AppSpacing.xs,
                              ),
                              child: Text(
                                _termsError!,
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.error,
                                ),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: AppSpacing.md),
                        LexivoraPrimaryButton(
                          label: _isRegisterMode ? 'Create account' : 'Sign in',
                          isLoading: authState.isBusy,
                          onPressed:
                              authState.isBusy ||
                                  (_isRegisterMode && !_acceptedTerms)
                              ? null
                              : _submitAuth,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: authState.isBusy ? null : _switchMode,
                              child: Text(
                                _isRegisterMode
                                    ? 'Already have an account? Sign in'
                                    : 'New here? Create account',
                              ),
                            ),
                            if (!_isRegisterMode)
                              TextButton(
                                onPressed: authState.isBusy
                                    ? null
                                    : _requestPasswordReset,
                                child: const Text('Forgot password?'),
                              ),
                          ],
                        ),
                        if (!_isRegisterMode) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Center(
                            child: Text.rich(
                              textAlign: TextAlign.center,
                              TextSpan(
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textMuted,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'Terms and Conditions',
                                    recognizer: _termsRecognizer,
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                  const TextSpan(text: '  •  '),
                                  TextSpan(
                                    text: 'Privacy Policy',
                                    recognizer: _privacyRecognizer,
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'AI feedback status'),
              const SizedBox(height: AppSpacing.sm),
              LexivoraCard(
                onTap: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.push(AppRoutes.aiSettings);
                  }
                },
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            aiSettings.mode == AiConnectionMode.workerBackend
                                ? 'Articulation AI is ready'
                                : aiSettings.mode == AiConnectionMode.byokGroq
                                ? 'AI feedback connected (optional Groq key)'
                                : 'AI feedback unavailable',
                            style: textTheme.titleSmall,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            aiSettings.isAvailable
                                ? kAiSpeakingLimitationsNotice
                                : kAiDisabledUserMessage,
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MigrationStatusCard extends StatelessWidget {
  const _MigrationStatusCard({
    required this.checkpoint,
    required this.currentUid,
    required this.onSync,
    required this.onFullResync,
  });

  final MigrationCheckpoint checkpoint;
  final String currentUid;
  final VoidCallback onSync;
  final VoidCallback onFullResync;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final matchesUser = checkpoint.targetUid == currentUid;
    final effectiveStatus = matchesUser
        ? checkpoint.status
        : MigrationStatus.idle;
    final statusLabel = switch (effectiveStatus) {
      MigrationStatus.idle => 'Ready to back up local guest progress.',
      MigrationStatus.inProgress =>
        'Syncing progress (${checkpoint.completedGroups.length} of '
            '${MigrationEntityGroup.values.length} sections complete)...',
      MigrationStatus.completed =>
        'Last cloud backup completed. Local guest data remains on this device.',
      MigrationStatus.failed =>
        checkpoint.lastError ??
            'Backup paused. Your local progress is safe — retry anytime.',
    };

    return LexivoraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            statusLabel,
            style: textTheme.bodyMedium?.copyWith(
              color: effectiveStatus == MigrationStatus.failed
                  ? AppColors.error
                  : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          LexivoraPrimaryButton(
            label: effectiveStatus == MigrationStatus.failed
                ? 'Retry cloud sync'
                : 'Sync guest progress',
            icon: Icons.cloud_upload_outlined,
            isLoading: effectiveStatus == MigrationStatus.inProgress,
            onPressed: effectiveStatus == MigrationStatus.inProgress
                ? null
                : onSync,
          ),
          if (effectiveStatus == MigrationStatus.completed) ...[
            const SizedBox(height: AppSpacing.xs),
            TextButton(
              onPressed: onFullResync,
              child: const Text('Run full merge sync'),
            ),
          ],
        ],
      ),
    );
  }
}
