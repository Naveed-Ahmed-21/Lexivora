import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/lexivora_logo.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../onboarding/application/onboarding_controller.dart';

/// Initial brand splash screen that transitions to Today for returning learners
/// or to onboarding on first launch.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.transitionDelay = AppMotion.splashDelay});

  final Duration transitionDelay;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final delay = disableAnimations
        ? const Duration(milliseconds: 200)
        : widget.transitionDelay;

    _timer = Timer(delay, () {
      if (!mounted) return;
      final hasCompleted = ref.read(hasCompletedOnboardingProvider);
      context.go(hasCompleted ? AppRoutes.today : AppRoutes.onboarding);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ResponsivePage(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LexivoraMark(size: 72),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Lexivora',
                style: textTheme.displayMedium?.copyWith(
                  color: AppColors.textPrimary,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Learn words. Find your voice.',
                style: textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
