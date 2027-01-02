import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/identity/identity_providers.dart';
import '../../../core/widgets/lexivora_button.dart';
import '../../../core/widgets/lexivora_logo.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../onboarding/application/onboarding_controller.dart';
import '../application/auth_providers.dart';

/// Dedicated authentication entry screen shown on first launch (when no active
/// guest or authenticated session exists), after logout, or when leaving guest
/// mode.
class AuthEntryScreen extends ConsumerStatefulWidget {
  const AuthEntryScreen({super.key});

  @override
  ConsumerState<AuthEntryScreen> createState() => _AuthEntryScreenState();
}

class _AuthEntryScreenState extends ConsumerState<AuthEntryScreen> {
  late final TapGestureRecognizer _termsRecognizer;
  late final TapGestureRecognizer _privacyRecognizer;
  bool _startingGuest = false;
  bool _redirectingToToday = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () => _pushRoute(AppRoutes.terms);
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () => _pushRoute(AppRoutes.privacyPolicy);
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  void _pushRoute(String route) {
    if (GoRouter.maybeOf(context) != null) {
      context.push(route);
    }
  }

  Future<void> _continueAsGuest() async {
    if (_startingGuest) return;
    setState(() {
      _startingGuest = true;
      _errorMessage = null;
    });
    try {
      await ref.read(guestSessionProvider.notifier).continueAsGuest();
      if (!mounted) return;
      final completed = ref.read(hasCompletedOnboardingProvider);
      if (GoRouter.maybeOf(context) != null) {
        context.go(completed ? AppRoutes.today : AppRoutes.onboarding);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not start a guest session right now. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _startingGuest = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final busy = _startingGuest || authState.isBusy;

    // Never leave an authenticated learner stranded on the Auth Entry screen
    // (for example via back navigation or external session restoration).
    if (authState.isSignedIn && !_redirectingToToday) {
      final router = GoRouter.maybeOf(context);
      final currentPath = router == null
          ? null
          : (router.routerDelegate.currentConfiguration.matches.isNotEmpty
                ? router
                      .routerDelegate
                      .currentConfiguration
                      .last
                      .matchedLocation
                : router.routerDelegate.currentConfiguration.uri.path);
      if (router != null && currentPath == AppRoutes.authEntry) {
        _redirectingToToday = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (ref.read(authControllerProvider).isSignedIn) {
            router.go(AppRoutes.today);
          } else {
            _redirectingToToday = false;
          }
        });
      }
    } else if (!authState.isSignedIn && _redirectingToToday) {
      _redirectingToToday = false;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        padding: EdgeInsets.zero,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageHorizontal,
              vertical: AppSpacing.lg,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - AppSpacing.lg * 2).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const Spacer(flex: 2),
                    const LexivoraMark(size: 72),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'ARTICULATION',
                      style: textTheme.displaySmall?.copyWith(
                        color: AppColors.textPrimary,
                        letterSpacing: 1.8,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'English Vocabulary & Speaking Practice',
                      style: textTheme.bodyLarge?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        _errorMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (authState.infoMessage != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        authState.infoMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.primary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const Spacer(flex: 3),
                    const SizedBox(height: AppSpacing.lg),
                    LexivoraPrimaryButton(
                      label: 'Continue as Guest',
                      icon: Icons.person_outline_rounded,
                      isLoading: _startingGuest,
                      onPressed: busy ? null : _continueAsGuest,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    LexivoraSecondaryButton(
                      label: 'Log In',
                      icon: Icons.login_rounded,
                      onPressed: busy
                          ? null
                          : () => _pushRoute('${AppRoutes.account}?mode=login'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    LexivoraSecondaryButton(
                      label: 'Create Account',
                      icon: Icons.person_add_alt_1_outlined,
                      onPressed: busy
                          ? null
                          : () => _pushRoute(
                              '${AppRoutes.account}?mode=register',
                            ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text.rich(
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
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
